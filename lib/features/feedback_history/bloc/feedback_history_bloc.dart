import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:stream_transform/stream_transform.dart';

import '../../../core/errors/failures.dart';
import '../../../data/models/feedback_record.dart';
import '../../../domain/entities/feedback_entry.dart';
import '../../../domain/usecases/manage_feedback_history.dart';

// ---------------------------------------------------------------------------
// Events
// ---------------------------------------------------------------------------

sealed class FeedbackHistoryEvent extends Equatable {
  const FeedbackHistoryEvent();

  @override
  List<Object?> get props => const [];
}

class FeedbackHistoryRequested extends FeedbackHistoryEvent {
  const FeedbackHistoryRequested();
}

class FeedbackHistorySearchChanged extends FeedbackHistoryEvent {
  const FeedbackHistorySearchChanged(this.query);

  final String query;

  @override
  List<Object?> get props => [query];
}

class FeedbackHistorySortChanged extends FeedbackHistoryEvent {
  const FeedbackHistorySortChanged(this.sort);

  final FeedbackSort sort;

  @override
  List<Object?> get props => [sort];
}

class FeedbackHistoryFilterChanged extends FeedbackHistoryEvent {
  const FeedbackHistoryFilterChanged(this.filter);

  final FeedbackFilter filter;

  @override
  List<Object?> get props => [filter];
}

class FeedbackHistoryEntryDeleted extends FeedbackHistoryEvent {
  const FeedbackHistoryEntryDeleted(this.reportId);

  final String reportId;

  @override
  List<Object?> get props => [reportId];
}

class FeedbackHistoryNoticeCleared extends FeedbackHistoryEvent {
  const FeedbackHistoryNoticeCleared();
}

// ---------------------------------------------------------------------------
// State
// ---------------------------------------------------------------------------

enum FeedbackHistoryStatus { initial, loading, ready, failure }

class FeedbackHistoryState extends Equatable {
  const FeedbackHistoryState({
    this.status = FeedbackHistoryStatus.initial,
    this.entries = const [],
    this.search = '',
    this.sort = FeedbackSort.newestFirst,
    this.filter = FeedbackFilter.all,
    this.failure,
    this.deletedReportId,
    this.deletingReportId,
  });

  final FeedbackHistoryStatus status;
  final List<FeedbackEntry> entries;
  final String search;
  final FeedbackSort sort;
  final FeedbackFilter filter;
  final Failure? failure;

  /// Set for one emission after a successful delete, so the page can confirm.
  final String? deletedReportId;

  /// The row currently being deleted, used to disable its controls.
  final String? deletingReportId;

  bool get isLoading => status == FeedbackHistoryStatus.loading;

  bool get isEmpty => status == FeedbackHistoryStatus.ready && entries.isEmpty;

  /// Distinguishes "nothing collected yet" from "nothing matches the filters",
  /// which need different empty states.
  bool get hasActiveQuery =>
      search.trim().isNotEmpty || filter != FeedbackFilter.all;

  FeedbackHistoryState copyWith({
    FeedbackHistoryStatus? status,
    List<FeedbackEntry>? entries,
    String? search,
    FeedbackSort? sort,
    FeedbackFilter? filter,
    Failure? failure,
    bool clearFailure = false,
    String? deletedReportId,
    String? deletingReportId,
    bool clearDeleting = false,
  }) {
    return FeedbackHistoryState(
      status: status ?? this.status,
      entries: entries ?? this.entries,
      search: search ?? this.search,
      sort: sort ?? this.sort,
      filter: filter ?? this.filter,
      failure: clearFailure ? null : (failure ?? this.failure),
      deletedReportId: deletedReportId,
      deletingReportId: clearDeleting
          ? null
          : (deletingReportId ?? this.deletingReportId),
    );
  }

  @override
  List<Object?> get props => [
    status,
    entries,
    search,
    sort,
    filter,
    failure,
    deletedReportId,
    deletingReportId,
  ];
}

// ---------------------------------------------------------------------------
// Bloc
// ---------------------------------------------------------------------------

/// Search, filter, sort and delete over the collected reports.
class FeedbackHistoryBloc
    extends Bloc<FeedbackHistoryEvent, FeedbackHistoryState> {
  FeedbackHistoryBloc({
    required LoadFeedbackHistory loadHistory,
    required DeleteFeedbackEntry deleteEntry,
  }) : _loadHistory = loadHistory,
       _deleteEntry = deleteEntry,
       super(const FeedbackHistoryState()) {
    on<FeedbackHistoryRequested>(_onLoad);

    // Typing issues one query per pause rather than one per keystroke, and
    // `restartable` drops the result of a query the user has already moved
    // past so a slow earlier response cannot overwrite a newer list.
    on<FeedbackHistorySearchChanged>(
      _onSearchChanged,
      transformer: (events, mapper) =>
          events.debounce(const Duration(milliseconds: 280)).switchMap(mapper),
    );

    on<FeedbackHistorySortChanged>(_onSortChanged);
    on<FeedbackHistoryFilterChanged>(_onFilterChanged);
    on<FeedbackHistoryEntryDeleted>(_onDeleted);
    on<FeedbackHistoryNoticeCleared>(
      (event, emit) =>
          emit(state.copyWith(clearFailure: true, deletedReportId: null)),
    );
  }

  final LoadFeedbackHistory _loadHistory;
  final DeleteFeedbackEntry _deleteEntry;

  Future<void> _onLoad(
    FeedbackHistoryEvent event,
    Emitter<FeedbackHistoryState> emit,
  ) async {
    emit(
      state.copyWith(status: FeedbackHistoryStatus.loading, clearFailure: true),
    );
    await _reload(emit);
  }

  Future<void> _onSearchChanged(
    FeedbackHistorySearchChanged event,
    Emitter<FeedbackHistoryState> emit,
  ) async {
    emit(
      state.copyWith(
        search: event.query,
        status: FeedbackHistoryStatus.loading,
        clearFailure: true,
      ),
    );
    await _reload(emit);
  }

  Future<void> _onSortChanged(
    FeedbackHistorySortChanged event,
    Emitter<FeedbackHistoryState> emit,
  ) async {
    emit(state.copyWith(sort: event.sort, clearFailure: true));
    await _reload(emit);
  }

  Future<void> _onFilterChanged(
    FeedbackHistoryFilterChanged event,
    Emitter<FeedbackHistoryState> emit,
  ) async {
    emit(state.copyWith(filter: event.filter, clearFailure: true));
    await _reload(emit);
  }

  Future<void> _onDeleted(
    FeedbackHistoryEntryDeleted event,
    Emitter<FeedbackHistoryState> emit,
  ) async {
    emit(state.copyWith(deletingReportId: event.reportId, clearFailure: true));
    final result = await _deleteEntry(event.reportId);

    await result.fold(
      (_) async {
        emit(
          state.copyWith(
            entries: state.entries
                .where((entry) => entry.id != event.reportId)
                .toList(),
            deletedReportId: event.reportId,
            clearDeleting: true,
          ),
        );
        // Re-read so the list reflects what is actually stored rather than a
        // locally patched copy.
        await _reload(emit);
      },
      (failure) async =>
          emit(state.copyWith(failure: failure, clearDeleting: true)),
    );
  }

  Future<void> _reload(Emitter<FeedbackHistoryState> emit) async {
    final result = await _loadHistory(
      search: state.search,
      sort: state.sort,
      filter: state.filter,
    );
    result.fold(
      (entries) => emit(
        state.copyWith(
          status: FeedbackHistoryStatus.ready,
          entries: entries,
          clearFailure: true,
        ),
      ),
      (failure) => emit(
        state.copyWith(status: FeedbackHistoryStatus.failure, failure: failure),
      ),
    );
  }
}
