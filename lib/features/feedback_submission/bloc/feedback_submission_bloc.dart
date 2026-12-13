import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

import '../../../core/errors/failures.dart';
import '../../../domain/entities/device_snapshot.dart';
import '../../../domain/entities/media_attachment.dart';
import '../../../domain/entities/submission_outcome.dart';
import '../../../domain/entities/submitter_details.dart';
import '../../../domain/usecases/attach_media.dart';
import '../../../domain/usecases/submit_feedback.dart';

// ---------------------------------------------------------------------------
// Draft
// ---------------------------------------------------------------------------

/// The report being assembled across the three collection screens.
class FeedbackDraft extends Equatable {
  const FeedbackDraft({
    this.submitter,
    this.description = '',
    this.device,
    this.attachments = const [],
  });

  final SubmitterDetails? submitter;
  final String description;
  final DeviceSnapshot? device;
  final List<MediaAttachment> attachments;

  bool get hasSubmitter => submitter != null;
  bool get hasDescription => description.trim().isNotEmpty;
  bool get isComplete => hasSubmitter && hasDescription && device != null;
  bool get isEmpty =>
      submitter == null && description.isEmpty && attachments.isEmpty;

  FeedbackDraft copyWith({
    SubmitterDetails? submitter,
    String? description,
    DeviceSnapshot? device,
    List<MediaAttachment>? attachments,
  }) {
    return FeedbackDraft(
      submitter: submitter ?? this.submitter,
      description: description ?? this.description,
      device: device ?? this.device,
      attachments: attachments ?? this.attachments,
    );
  }

  @override
  List<Object?> get props => [submitter, description, device, attachments];
}

// ---------------------------------------------------------------------------
// Events
// ---------------------------------------------------------------------------

sealed class FeedbackSubmissionEvent extends Equatable {
  const FeedbackSubmissionEvent();

  @override
  List<Object?> get props => const [];
}

class SubmitterDetailsProvided extends FeedbackSubmissionEvent {
  const SubmitterDetailsProvided(this.submitter);

  final SubmitterDetails submitter;

  @override
  List<Object?> get props => [submitter];
}

class BugDescriptionProvided extends FeedbackSubmissionEvent {
  const BugDescriptionProvided({
    required this.description,
    required this.device,
  });

  final String description;
  final DeviceSnapshot device;

  @override
  List<Object?> get props => [description, device];
}

class AttachmentsProvided extends FeedbackSubmissionEvent {
  const AttachmentsProvided(this.attachments);

  final List<MediaAttachment> attachments;

  @override
  List<Object?> get props => [attachments];
}

class FeedbackSubmitted extends FeedbackSubmissionEvent {
  const FeedbackSubmitted();
}

/// Clears the draft and deletes any private files it still owns. Dispatched
/// when the flow restarts from the User Details screen.
class FeedbackDraftDiscarded extends FeedbackSubmissionEvent {
  const FeedbackDraftDiscarded();
}

/// Resets to `editing` after a failure has been shown, so the owner can retry.
class FeedbackSubmissionReset extends FeedbackSubmissionEvent {
  const FeedbackSubmissionReset();
}

// ---------------------------------------------------------------------------
// State
// ---------------------------------------------------------------------------

enum FeedbackSubmissionStatus { editing, submitting, success, failure }

class FeedbackSubmissionState extends Equatable {
  const FeedbackSubmissionState({
    this.status = FeedbackSubmissionStatus.editing,
    this.draft = const FeedbackDraft(),
    this.outcome,
    this.failure,
  });

  final FeedbackSubmissionStatus status;
  final FeedbackDraft draft;
  final SubmissionOutcome? outcome;
  final Failure? failure;

  bool get isSubmitting => status == FeedbackSubmissionStatus.submitting;
  bool get isSuccess => status == FeedbackSubmissionStatus.success;

  FeedbackSubmissionState copyWith({
    FeedbackSubmissionStatus? status,
    FeedbackDraft? draft,
    SubmissionOutcome? outcome,
    Failure? failure,
    bool clearFailure = false,
    bool clearOutcome = false,
  }) {
    return FeedbackSubmissionState(
      status: status ?? this.status,
      draft: draft ?? this.draft,
      outcome: clearOutcome ? null : (outcome ?? this.outcome),
      failure: clearFailure ? null : (failure ?? this.failure),
    );
  }

  @override
  List<Object?> get props => [status, draft, outcome, failure];
}

// ---------------------------------------------------------------------------
// Bloc
// ---------------------------------------------------------------------------

/// Carries the draft across the collection screens and performs the save.
///
/// Provided above the five-screen flow rather than per screen, so the step
/// BLoCs stay small and single-purpose: each one validates its own screen and
/// hands the finished values here.
///
/// Draft state lives in memory only. Killing the app mid-report therefore
/// loses that unfinished draft — a deliberate choice, because a half-written
/// report containing someone else's contact details is not something to
/// persist without their knowledge. Any media files already copied for that
/// draft are removed by the orphan sweep on the next launch.
class FeedbackSubmissionBloc
    extends Bloc<FeedbackSubmissionEvent, FeedbackSubmissionState> {
  FeedbackSubmissionBloc({
    required SubmitFeedback submitFeedback,
    required AttachMedia attachMedia,
    Uuid? uuid,
  }) : _submitFeedback = submitFeedback,
       _attachMedia = attachMedia,
       _uuid = uuid ?? const Uuid(),
       super(const FeedbackSubmissionState()) {
    on<SubmitterDetailsProvided>((event, emit) {
      emit(
        state.copyWith(
          draft: state.draft.copyWith(submitter: event.submitter.trimmed()),
          clearFailure: true,
        ),
      );
    });

    on<BugDescriptionProvided>((event, emit) {
      emit(
        state.copyWith(
          draft: state.draft.copyWith(
            description: event.description.trim(),
            device: event.device,
          ),
          clearFailure: true,
        ),
      );
    });

    on<AttachmentsProvided>((event, emit) {
      emit(
        state.copyWith(
          draft: state.draft.copyWith(attachments: event.attachments),
          clearFailure: true,
        ),
      );
    });

    on<FeedbackSubmitted>(_onSubmitted);
    on<FeedbackDraftDiscarded>(_onDiscarded);
    on<FeedbackSubmissionReset>((event, emit) {
      emit(
        state.copyWith(
          status: FeedbackSubmissionStatus.editing,
          clearFailure: true,
        ),
      );
    });
  }

  final SubmitFeedback _submitFeedback;
  final AttachMedia _attachMedia;
  final Uuid _uuid;

  /// Allocated once per draft. A retry after a failure reuses it, so the
  /// repository recognises the second attempt and cannot store the report
  /// twice.
  String? _pendingReportId;

  Future<void> _onSubmitted(
    FeedbackSubmitted event,
    Emitter<FeedbackSubmissionState> emit,
  ) async {
    if (state.isSubmitting || state.isSuccess) return;

    final draft = state.draft;
    final submitter = draft.submitter;
    final device = draft.device;
    if (submitter == null || device == null || !draft.hasDescription) {
      emit(
        state.copyWith(
          status: FeedbackSubmissionStatus.failure,
          failure: const ValidationFailure(
            'Some details are still missing. Go back and complete the form.',
          ),
        ),
      );
      return;
    }

    emit(
      state.copyWith(
        status: FeedbackSubmissionStatus.submitting,
        clearFailure: true,
      ),
    );

    final reportId = _pendingReportId ??= _uuid.v4();
    final result = await _submitFeedback(
      submitter: submitter,
      description: draft.description,
      device: device,
      attachments: draft.attachments,
      reportId: reportId,
    );

    result.fold(
      (outcome) => emit(
        state.copyWith(
          status: FeedbackSubmissionStatus.success,
          outcome: outcome,
          clearFailure: true,
        ),
      ),
      (failure) => emit(
        state.copyWith(
          status: FeedbackSubmissionStatus.failure,
          failure: failure,
        ),
      ),
    );
  }

  Future<void> _onDiscarded(
    FeedbackDraftDiscarded event,
    Emitter<FeedbackSubmissionState> emit,
  ) async {
    final wasSaved = state.isSuccess;
    final attachments = state.draft.attachments;

    // Files belonging to a saved report are owned by the database now. Only
    // an abandoned draft's files are deleted here.
    if (!wasSaved && attachments.isNotEmpty) {
      await _attachMedia.discardAll(attachments);
    }

    _pendingReportId = null;
    emit(const FeedbackSubmissionState());
  }
}
