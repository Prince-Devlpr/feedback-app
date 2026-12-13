import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/errors/failures.dart';
import '../../../core/services/biometric_auth_service.dart';
import '../../../data/services/csv_export_service.dart';
import '../../../domain/usecases/export_feedback.dart';
import '../../../domain/usecases/manage_feedback_history.dart';

// ---------------------------------------------------------------------------
// Events
// ---------------------------------------------------------------------------

sealed class ExportEvent extends Equatable {
  const ExportEvent();

  @override
  List<Object?> get props => const [];
}

/// Reads the report count and what kind of verification this device offers.
class ExportStarted extends ExportEvent {
  const ExportStarted();
}

class ExportRequested extends ExportEvent {
  const ExportRequested();
}

class ExportShareRequested extends ExportEvent {
  const ExportShareRequested();
}

class ExportDismissed extends ExportEvent {
  const ExportDismissed();
}

// ---------------------------------------------------------------------------
// State
// ---------------------------------------------------------------------------

enum ExportStatus {
  idle,

  /// The system verification prompt is on screen.
  verifying,

  /// Verified; the CSV is being generated and written.
  exporting,

  done,
  failure,
}

class ExportState extends Equatable {
  const ExportState({
    this.status = ExportStatus.idle,
    this.recordCount,
    this.availability,
    this.outcome,
    this.failure,
    this.isSharing = false,
  });

  final ExportStatus status;

  /// Null until counted; shown so the owner knows what they are exporting.
  final int? recordCount;

  final BiometricAvailability? availability;
  final ExportOutcome? outcome;
  final Failure? failure;
  final bool isSharing;

  bool get isBusy =>
      status == ExportStatus.verifying || status == ExportStatus.exporting;

  bool get canExport => !isBusy && (availability?.canAuthenticate ?? false);

  /// True when the export succeeded but the public copy did not.
  bool get hasPublicWarning => outcome?.publicWarning != null;

  ExportState copyWith({
    ExportStatus? status,
    int? recordCount,
    BiometricAvailability? availability,
    ExportOutcome? outcome,
    Failure? failure,
    bool clearFailure = false,
    bool clearOutcome = false,
    bool? isSharing,
  }) {
    return ExportState(
      status: status ?? this.status,
      recordCount: recordCount ?? this.recordCount,
      availability: availability ?? this.availability,
      outcome: clearOutcome ? null : (outcome ?? this.outcome),
      failure: clearFailure ? null : (failure ?? this.failure),
      isSharing: isSharing ?? this.isSharing,
    );
  }

  @override
  List<Object?> get props => [
    status,
    recordCount,
    availability,
    outcome,
    failure,
    isSharing,
  ];
}

// ---------------------------------------------------------------------------
// Bloc
// ---------------------------------------------------------------------------

/// Drives the export sheet.
///
/// The BLoC never performs the verification itself: it calls
/// [ExportFeedback], which revalidates the session, invokes the platform
/// prompt and only then reads any feedback. That ordering is what makes the
/// gate real rather than cosmetic — nothing is generated unless the platform
/// says the right person is holding the device.
class ExportBloc extends Bloc<ExportEvent, ExportState> {
  ExportBloc({
    required ExportFeedback exportFeedback,
    required CountFeedbackEntries countEntries,
  }) : _exportFeedback = exportFeedback,
       _countEntries = countEntries,
       super(const ExportState()) {
    on<ExportStarted>(_onStarted);
    on<ExportRequested>(_onRequested);
    on<ExportShareRequested>(_onShareRequested);
    on<ExportDismissed>(
      (event, emit) => emit(
        state.copyWith(
          status: ExportStatus.idle,
          clearFailure: true,
          clearOutcome: true,
        ),
      ),
    );
  }

  final ExportFeedback _exportFeedback;
  final CountFeedbackEntries _countEntries;

  Future<void> _onStarted(
    ExportStarted event,
    Emitter<ExportState> emit,
  ) async {
    final authProblem = _exportFeedback.authorizationProblem();
    if (authProblem != null) {
      emit(state.copyWith(status: ExportStatus.failure, failure: authProblem));
      return;
    }

    final availability = await _exportFeedback.verificationAvailability();
    final count = await _countEntries();
    emit(
      state.copyWith(
        availability: availability,
        recordCount: count.valueOrNull,
        failure: count.failureOrNull,
        status: ExportStatus.idle,
      ),
    );
  }

  Future<void> _onRequested(
    ExportRequested event,
    Emitter<ExportState> emit,
  ) async {
    if (state.isBusy) return;

    emit(
      state.copyWith(
        status: ExportStatus.verifying,
        clearFailure: true,
        clearOutcome: true,
      ),
    );

    final result = await _exportFeedback();
    result.fold(
      (outcome) => emit(
        state.copyWith(
          status: ExportStatus.done,
          outcome: outcome,
          recordCount: outcome.recordCount,
          clearFailure: true,
        ),
      ),
      (failure) =>
          emit(state.copyWith(status: ExportStatus.failure, failure: failure)),
    );
  }

  Future<void> _onShareRequested(
    ExportShareRequested event,
    Emitter<ExportState> emit,
  ) async {
    final outcome = state.outcome;
    if (outcome == null || state.isSharing) return;

    emit(state.copyWith(isSharing: true, clearFailure: true));
    final result = await _exportFeedback.share(outcome);
    emit(state.copyWith(isSharing: false, failure: result.failureOrNull));
  }
}
