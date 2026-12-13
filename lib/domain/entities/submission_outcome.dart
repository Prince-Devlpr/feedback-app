import 'feedback_entry.dart';

/// Result of saving a report.
///
/// The report itself is either stored or not — that part is atomic. The public
/// copies of its attachments are best effort, so a partial failure there is
/// reported as a warning alongside a successful submission rather than as an
/// error.
class SubmissionOutcome {
  const SubmissionOutcome({
    required this.entry,
    this.publicCopyWarning,
    this.publicDisplayPath,
  });

  final FeedbackEntry entry;

  /// Non-null when at least one attachment could not be copied to the public
  /// `Download` folder.
  final String? publicCopyWarning;

  /// Where the public copies were written, when any succeeded.
  final String? publicDisplayPath;

  bool get hasPublicCopyWarning => publicCopyWarning != null;
}
