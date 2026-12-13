import 'package:drift/drift.dart';

import '../models/feedback_record.dart';
import 'app_database.dart';

/// The dedicated database service layer.
///
/// Every database operation in the app goes through this class; repositories
/// depend on it and nothing else touches [AppDatabase]. Keeping the SQL in one
/// place means the transaction boundaries, the ordering rules and the filter
/// semantics are defined once, and that the rest of the app never sees a Drift
/// type it did not ask for.
///
/// All values reach SQLite as bound variables (Drift builds parameterised
/// statements), so user input cannot alter a query.
class DatabaseService {
  DatabaseService(this._db);

  final AppDatabase _db;

  /// Exposed so tests can close the underlying database.
  Future<void> close() => _db.close();

  /// Writes a submitter, their report and all attachment metadata as one
  /// atomic unit. If any insert fails nothing is persisted, so a report can
  /// never end up without its submitter or with half of its attachments.
  Future<void> createFeedbackEntry({
    required FeedbackUserRow user,
    required BugReportRow report,
    required List<MediaAttachmentRow> attachments,
  }) {
    return _db.transaction(() async {
      await _db.into(_db.feedbackUsers).insert(user);
      await _db.into(_db.bugReports).insert(report);
      if (attachments.isNotEmpty) {
        await _db.batch((batch) {
          batch.insertAll(_db.mediaAttachments, attachments);
        });
      }
    });
  }

  /// True when a report with [id] already exists. Used to make submission
  /// idempotent so a double tap cannot store the same report twice.
  Future<bool> reportExists(String id) async {
    final query = _db.selectOnly(_db.bugReports)
      ..addColumns([_db.bugReports.id])
      ..where(_db.bugReports.id.equals(id))
      ..limit(1);
    final row = await query.getSingleOrNull();
    return row != null;
  }

  Future<int> countFeedbackEntries() async {
    final count = _db.bugReports.id.count();
    final query = _db.selectOnly(_db.bugReports)..addColumns([count]);
    final row = await query.getSingle();
    return row.read(count) ?? 0;
  }

  /// Reports with their submitter and attachments.
  ///
  /// [search] matches the submitter name, the submitter email and the report
  /// description, case-insensitively. Attachments are loaded with a single
  /// extra query and grouped in memory rather than one query per report.
  Future<List<FeedbackRecord>> queryFeedbackEntries({
    String? search,
    FeedbackSort sort = FeedbackSort.newestFirst,
    FeedbackFilter filter = FeedbackFilter.all,
    int? limit,
  }) async {
    final query = _db.select(_db.bugReports).join([
      innerJoin(
        _db.feedbackUsers,
        _db.feedbackUsers.id.equalsExp(_db.bugReports.userId),
      ),
    ]);

    final term = search?.trim();
    if (term != null && term.isNotEmpty) {
      final pattern = '%${stripLikeWildcards(term)}%';
      query.where(
        _db.bugReports.description.like(pattern) |
            _db.feedbackUsers.name.like(pattern) |
            _db.feedbackUsers.email.like(pattern),
      );
    }

    query.orderBy(switch (sort) {
      FeedbackSort.newestFirst => [OrderingTerm.desc(_db.bugReports.createdAt)],
      FeedbackSort.oldestFirst => [OrderingTerm.asc(_db.bugReports.createdAt)],
      FeedbackSort.submitterName => [
        OrderingTerm.asc(_db.feedbackUsers.name),
        OrderingTerm.desc(_db.bugReports.createdAt),
      ],
    });

    if (limit != null) query.limit(limit);

    final rows = await query.get();
    final reports = rows
        .map(
          (row) =>
              (row.readTable(_db.bugReports), row.readTable(_db.feedbackUsers)),
        )
        .toList();

    final attachmentsByReport = await _attachmentsFor(
      reports.map((r) => r.$1.id).toList(),
    );

    final records = <FeedbackRecord>[];
    for (final (report, user) in reports) {
      final attachments = attachmentsByReport[report.id] ?? const [];
      final keep = switch (filter) {
        FeedbackFilter.all => true,
        FeedbackFilter.withAttachments => attachments.isNotEmpty,
        FeedbackFilter.withoutAttachments => attachments.isEmpty,
      };
      if (keep) {
        records.add(
          FeedbackRecord(user: user, report: report, attachments: attachments),
        );
      }
    }
    return records;
  }

  Future<FeedbackRecord?> findFeedbackEntry(String reportId) async {
    final query = _db.select(_db.bugReports).join([
      innerJoin(
        _db.feedbackUsers,
        _db.feedbackUsers.id.equalsExp(_db.bugReports.userId),
      ),
    ])..where(_db.bugReports.id.equals(reportId));
    final row = await query.getSingleOrNull();
    if (row == null) return null;
    final attachments = await _attachmentsFor([reportId]);
    return FeedbackRecord(
      user: row.readTable(_db.feedbackUsers),
      report: row.readTable(_db.bugReports),
      attachments: attachments[reportId] ?? const [],
    );
  }

  /// Every report, oldest first, for the CSV export.
  Future<List<FeedbackRecord>> allFeedbackEntriesForExport() {
    return queryFeedbackEntries(sort: FeedbackSort.oldestFirst);
  }

  /// Deletes a report and returns what was deleted, so the caller can remove
  /// the matching files. The submitter row is removed too when no other report
  /// references it, which is what keeps the table from filling up with
  /// unreachable submitters.
  ///
  /// Returns null when the report was already gone.
  Future<FeedbackRecord?> deleteFeedbackEntry(String reportId) async {
    return _db.transaction(() async {
      final record = await findFeedbackEntry(reportId);
      if (record == null) return null;

      // Attachments go with the report through ON DELETE CASCADE.
      await (_db.delete(
        _db.bugReports,
      )..where((t) => t.id.equals(reportId))).go();

      final remaining = _db.bugReports.id.count();
      final others =
          await (_db.selectOnly(_db.bugReports)
                ..addColumns([remaining])
                ..where(_db.bugReports.userId.equals(record.user.id)))
              .getSingle();
      if ((others.read(remaining) ?? 0) == 0) {
        await (_db.delete(
          _db.feedbackUsers,
        )..where((t) => t.id.equals(record.user.id))).go();
      }
      return record;
    });
  }

  /// Records where the public copy of an attachment ended up.
  Future<void> setAttachmentPublicLocation({
    required String attachmentId,
    required String? publicUri,
    required String? publicFileName,
  }) {
    return (_db.update(
      _db.mediaAttachments,
    )..where((t) => t.id.equals(attachmentId))).write(
      MediaAttachmentsCompanion(
        publicUri: Value(publicUri),
        publicFileName: Value(publicFileName),
      ),
    );
  }

  /// Every attachment that currently has a copy in the public folder.
  Future<List<MediaAttachmentRow>> attachmentsWithPublicCopies() {
    return (_db.select(
      _db.mediaAttachments,
    )..where((t) => t.publicUri.isNotNull())).get();
  }

  Future<Map<String, List<MediaAttachmentRow>>> _attachmentsFor(
    List<String> reportIds,
  ) async {
    if (reportIds.isEmpty) return const {};
    final rows =
        await (_db.select(_db.mediaAttachments)
              ..where((t) => t.bugReportId.isIn(reportIds))
              ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
            .get();
    final grouped = <String, List<MediaAttachmentRow>>{};
    for (final row in rows) {
      grouped.putIfAbsent(row.bugReportId, () => []).add(row);
    }
    return grouped;
  }

  /// `LIKE` treats `%` and `_` as wildcards. Drift emits `LIKE` without an
  /// `ESCAPE` clause, so the characters are dropped from the search term
  /// instead of escaped: a search for "100%" matches rows containing "100"
  /// rather than matching every row. The term is still bound as a parameter,
  /// so this is about search quality, not injection.
  static String stripLikeWildcards(String input) =>
      input.replaceAll(RegExp(r'[%_\\]'), '');
}
