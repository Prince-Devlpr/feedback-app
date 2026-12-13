import 'package:uuid/uuid.dart';

import '../../core/errors/failures.dart';
import '../../core/helpers/validators.dart';
import '../../core/utils/result.dart';
import '../entities/device_snapshot.dart';
import '../entities/media_attachment.dart';
import '../entities/submission_outcome.dart';
import '../entities/submitter_details.dart';
import '../repositories/feedback_repository.dart';

/// Validates a complete draft and stores it.
///
/// Validation is repeated here even though each screen validates its own
/// fields: the screens guard the user experience, this guards the database. A
/// draft assembled by any other path still cannot produce a malformed report.
class SubmitFeedback {
  const SubmitFeedback({required FeedbackRepository repository, Uuid? uuid})
    : _repository = repository,
      _uuid = uuid ?? const Uuid();

  final FeedbackRepository _repository;
  final Uuid _uuid;

  Future<Result<SubmissionOutcome>> call({
    required SubmitterDetails submitter,
    required String description,
    required DeviceSnapshot device,
    required List<MediaAttachment> attachments,
    String? reportId,
  }) async {
    final problem =
        Validators.name(submitter.name) ??
        Validators.email(submitter.email) ??
        Validators.contactNumber(submitter.contact) ??
        Validators.description(description);
    if (problem != null) {
      return Result.failure(ValidationFailure(problem));
    }

    return _repository.submit(
      reportId: reportId ?? _uuid.v4(),
      submitter: submitter,
      description: description,
      device: device,
      attachments: attachments,
    );
  }
}
