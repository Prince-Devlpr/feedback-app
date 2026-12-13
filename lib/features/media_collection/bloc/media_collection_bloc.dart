import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../app/configuration/app_config.dart';
import '../../../core/errors/failures.dart';
import '../../../data/services/media_picker_service.dart';
import '../../../domain/entities/media_attachment.dart';
import '../../../domain/usecases/attach_media.dart';

// ---------------------------------------------------------------------------
// Events
// ---------------------------------------------------------------------------

sealed class MediaCollectionEvent extends Equatable {
  const MediaCollectionEvent();

  @override
  List<Object?> get props => const [];
}

/// Restores attachments already on the draft when the screen reopens.
class MediaCollectionStarted extends MediaCollectionEvent {
  const MediaCollectionStarted(this.attachments);

  final List<MediaAttachment> attachments;

  @override
  List<Object?> get props => [attachments];
}

class MediaRequested extends MediaCollectionEvent {
  const MediaRequested({required this.type, required this.source});

  final MediaType type;
  final MediaPickSource source;

  @override
  List<Object?> get props => [type, source];
}

class MediaRemoved extends MediaCollectionEvent {
  const MediaRemoved(this.attachment);

  final MediaAttachment attachment;

  @override
  List<Object?> get props => [attachment];
}

class MediaNoticeCleared extends MediaCollectionEvent {
  const MediaNoticeCleared();
}

// ---------------------------------------------------------------------------
// State
// ---------------------------------------------------------------------------

class MediaCollectionState extends Equatable {
  const MediaCollectionState({
    this.attachments = const [],
    this.isPicking = false,
    this.failure,
    this.notices = const [],
    this.lastAddedId,
  });

  final List<MediaAttachment> attachments;

  /// True while the system picker is open or a file is being copied.
  final bool isPicking;

  final Failure? failure;

  /// Per-file messages for items that were picked but not accepted.
  final List<String> notices;

  /// Id of the most recently added attachment, used to animate its card in.
  final String? lastAddedId;

  bool get isEmpty => attachments.isEmpty;

  int get remainingSlots =>
      AppConfig.maxAttachmentsPerReport - attachments.length;

  bool get canAddMore => remainingSlots > 0;

  int get imageCount =>
      attachments.where((a) => a.type == MediaType.image).length;

  int get videoCount =>
      attachments.where((a) => a.type == MediaType.video).length;

  int get totalBytes =>
      attachments.fold(0, (sum, attachment) => sum + attachment.sizeBytes);

  MediaCollectionState copyWith({
    List<MediaAttachment>? attachments,
    bool? isPicking,
    Failure? failure,
    bool clearFailure = false,
    List<String>? notices,
    String? lastAddedId,
    bool clearLastAdded = false,
  }) {
    return MediaCollectionState(
      attachments: attachments ?? this.attachments,
      isPicking: isPicking ?? this.isPicking,
      failure: clearFailure ? null : (failure ?? this.failure),
      notices: notices ?? this.notices,
      lastAddedId: clearLastAdded ? null : (lastAddedId ?? this.lastAddedId),
    );
  }

  @override
  List<Object?> get props => [
    attachments,
    isPicking,
    failure,
    notices,
    lastAddedId,
  ];
}

// ---------------------------------------------------------------------------
// Bloc
// ---------------------------------------------------------------------------

/// Holds the attachment list for the current draft.
///
/// Attachments are copied into private storage as soon as they are picked, so
/// the list here always points at files the app controls rather than at picker
/// cache paths the system may delete. Removing an attachment deletes its file
/// immediately, which is what keeps an abandoned draft from leaving media
/// behind.
class MediaCollectionBloc
    extends Bloc<MediaCollectionEvent, MediaCollectionState> {
  MediaCollectionBloc({required AttachMedia attachMedia})
    : _attachMedia = attachMedia,
      super(const MediaCollectionState()) {
    on<MediaCollectionStarted>(
      (event, emit) =>
          emit(MediaCollectionState(attachments: List.of(event.attachments))),
    );
    on<MediaRequested>(_onRequested);
    on<MediaRemoved>(_onRemoved);
    on<MediaNoticeCleared>(
      (event, emit) =>
          emit(state.copyWith(notices: const [], clearFailure: true)),
    );
  }

  final AttachMedia _attachMedia;

  Future<void> _onRequested(
    MediaRequested event,
    Emitter<MediaCollectionState> emit,
  ) async {
    if (state.isPicking) return;
    if (!state.canAddMore) {
      emit(
        state.copyWith(
          failure: ValidationFailure(
            'You can attach up to ${AppConfig.maxAttachmentsPerReport} files '
            'per report.',
          ),
        ),
      );
      return;
    }

    emit(
      state.copyWith(
        isPicking: true,
        clearFailure: true,
        notices: const [],
        clearLastAdded: true,
      ),
    );

    final result = await _attachMedia(
      type: event.type,
      source: event.source,
      existing: state.attachments,
    );

    result.fold((outcome) {
      if (outcome.cancelled) {
        // Backing out of the picker is a normal action, not an error.
        emit(state.copyWith(isPicking: false));
        return;
      }
      emit(
        state.copyWith(
          attachments: [...state.attachments, ...outcome.attached],
          isPicking: false,
          notices: outcome.rejected,
          lastAddedId: outcome.attached.isEmpty
              ? null
              : outcome.attached.last.id,
        ),
      );
    }, (failure) => emit(state.copyWith(isPicking: false, failure: failure)));
  }

  Future<void> _onRemoved(
    MediaRemoved event,
    Emitter<MediaCollectionState> emit,
  ) async {
    final remaining = state.attachments
        .where((attachment) => attachment.id != event.attachment.id)
        .toList();
    emit(
      state.copyWith(
        attachments: remaining,
        clearFailure: true,
        notices: const [],
        clearLastAdded: true,
      ),
    );
    await _attachMedia.discard(event.attachment);
  }
}
