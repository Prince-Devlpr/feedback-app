import 'package:drift/drift.dart';

import 'feedback_users.dart';

/// The reported issue plus the device context it was observed on.
@DataClassName('BugReportRow')
@TableIndex(name: 'idx_bug_reports_created_at', columns: {#createdAt})
@TableIndex(name: 'idx_bug_reports_user_id', columns: {#userId})
class BugReports extends Table {
  TextColumn get id => text().withLength(min: 36, max: 36)();

  /// Cascades, so deleting a submitter removes their reports.
  TextColumn get userId =>
      text().references(FeedbackUsers, #id, onDelete: KeyAction.cascade)();

  TextColumn get description => text()();

  TextColumn get deviceManufacturer => text().withLength(max: 120)();

  TextColumn get deviceModel => text().withLength(max: 120)();

  TextColumn get operatingSystem => text().withLength(max: 60)();

  TextColumn get osVersion => text().withLength(max: 60)();

  TextColumn get appVersion => text().withLength(max: 60)();

  /// The device owner signed in when the report was saved. Captured so the
  /// CSV `Device Owner` column stays correct after an account switch, and so
  /// reports remain attributable.
  TextColumn get ownerEmail => text().withLength(max: 254)();

  TextColumn get ownerName => text().withLength(max: 120).nullable()();

  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}
