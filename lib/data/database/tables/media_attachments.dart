import 'package:drift/drift.dart';

import '../../../domain/entities/media_attachment.dart';
import 'bug_reports.dart';

/// Metadata for an attached image or video.
///
/// Binary data is never stored in SQLite: only paths, the public MediaStore
/// reference and the metadata needed to show, verify and delete the file.
@DataClassName('MediaAttachmentRow')
@TableIndex(name: 'idx_media_attachments_report', columns: {#bugReportId})
class MediaAttachments extends Table {
  TextColumn get id => text().withLength(min: 36, max: 36)();

  TextColumn get bugReportId =>
      text().references(BugReports, #id, onDelete: KeyAction.cascade)();

  /// Absolute path of the app-private copy (the source of truth).
  TextColumn get filePath => text()();

  TextColumn get fileName => text().withLength(max: 160)();

  TextColumn get mediaType => textEnum<MediaType>()();

  IntColumn get fileSize => integer()();

  /// `content://` URI of the copy in the public `Download` folder, or null
  /// when that copy could not be created.
  TextColumn get publicUri => text().nullable()();

  /// File name used in the public folder. MediaStore may append a suffix on a
  /// name clash, so the effective name is stored to make deletion reliable.
  TextColumn get publicFileName => text().withLength(max: 160).nullable()();

  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}
