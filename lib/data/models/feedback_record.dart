import '../database/app_database.dart';

/// A report with its submitter and attachments, as read from the database.
///
/// This is a data-layer shape: repositories map it onto the domain
/// `FeedbackEntry` before it reaches a BLoC.
class FeedbackRecord {
  const FeedbackRecord({
    required this.user,
    required this.report,
    required this.attachments,
  });

  final FeedbackUserRow user;
  final BugReportRow report;
  final List<MediaAttachmentRow> attachments;
}

/// Sort order offered by the history screen.
enum FeedbackSort {
  newestFirst,
  oldestFirst,
  submitterName;

  String get label => switch (this) {
    FeedbackSort.newestFirst => 'Newest first',
    FeedbackSort.oldestFirst => 'Oldest first',
    FeedbackSort.submitterName => 'Submitter A–Z',
  };
}

/// Attachment filter offered by the history screen.
enum FeedbackFilter {
  all,
  withAttachments,
  withoutAttachments;

  String get label => switch (this) {
    FeedbackFilter.all => 'All reports',
    FeedbackFilter.withAttachments => 'With attachments',
    FeedbackFilter.withoutAttachments => 'Without attachments',
  };
}
