import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';

import '../../app/configuration/app_config.dart';
import '../../domain/entities/media_attachment.dart';
import 'tables/bug_reports.dart';
import 'tables/feedback_users.dart';
import 'tables/media_attachments.dart';

part 'app_database.g.dart';

/// The Drift database.
///
/// Nothing outside `DatabaseService` is expected to talk to this class: it is
/// the low level schema holder, while `DatabaseService` is the single typed
/// entry point used by repositories.
@DriftDatabase(tables: [FeedbackUsers, BugReports, MediaAttachments])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  /// Used by tests to run against an in-memory database.
  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
    },
    onUpgrade: (m, from, to) async {
      // Schema version 1 is the first published version, so there is no
      // upgrade path yet. Future versions add their steps here; the guard
      // makes an unexpected downgrade loud instead of silently corrupting
      // data.
      if (from > to) {
        throw StateError(
          'Cannot downgrade the feedback database from $from to $to.',
        );
      }
    },
    beforeOpen: (details) async {
      // Must be enabled per connection: SQLite defaults to foreign keys off,
      // which would silently skip the cascade deletes the schema relies on.
      await customStatement('PRAGMA foreign_keys = ON');
      if (details.wasCreated) {
        await customStatement('PRAGMA journal_mode = WAL');
      }
    },
  );

  static QueryExecutor _openConnection() {
    return driftDatabase(
      name: AppConfig.databaseName,
      native: DriftNativeOptions(
        // Application support, not documents: the database is app state and
        // should not be offered to the user or picked up by file browsers.
        databaseDirectory: getApplicationSupportDirectory,
      ),
    );
  }
}
