import 'package:sqlite3/sqlite3.dart' show SqliteException;
import 'package:feedback_app/data/database/app_database.dart';
import 'package:feedback_app/data/database/database_service.dart';
import 'package:feedback_app/data/models/feedback_record.dart';
import 'package:feedback_app/domain/entities/media_attachment.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_doubles.dart';

/// The schema requires ids to be UUID-length (36 characters), which keeps
/// generated identifiers honest. These short labels are padded to match so the
/// tests stay readable.
String rid(String label) => label.padRight(36, '0');

/// Mirrors the repository's own rule for deriving a submitter id from a report
/// id, which must also land on exactly 36 characters.
String uidFor(String reportId) => '${reportId.substring(0, 34)}-u';

/// A distinct, correctly sized attachment id.
String aid(String reportId, int index) =>
    '${reportId.substring(0, 33)}a${index.toString().padLeft(2, '0')}';

void main() {
  late AppDatabase db;
  late DatabaseService service;

  setUp(() {
    db = inMemoryDatabase();
    service = inMemoryDatabaseService(db);
  });

  tearDown(() => db.close());

  /// Inserts one report through the real service API.
  Future<void> seed({
    required String reportId,
    String name = 'Jordan Mensah',
    String email = 'jordan@example.com',
    String description = 'The export button does nothing when tapped twice.',
    int attachments = 0,
    DateTime? createdAt,
  }) async {
    final created = createdAt ?? DateTime.utc(2026, 3, 1, 9);
    await service.createFeedbackEntry(
      user: FeedbackUserRow(
        id: uidFor(reportId),
        name: name,
        email: email,
        contact: '+233 20 123 4567',
        createdAt: created,
      ),
      report: BugReportRow(
        id: reportId,
        userId: uidFor(reportId),
        description: description,
        deviceManufacturer: 'Google',
        deviceModel: 'Pixel 8',
        operatingSystem: 'Android',
        osVersion: '15',
        appVersion: '1.0.0',
        ownerEmail: 'owner@example.com',
        ownerName: 'Ada Owner',
        createdAt: created,
      ),
      attachments: [
        for (var i = 0; i < attachments; i++)
          MediaAttachmentRow(
            id: aid(reportId, i),
            bugReportId: reportId,
            filePath: '/private/media/${aid(reportId, i)}.jpg',
            fileName: '${aid(reportId, i)}.jpg',
            mediaType: MediaType.image,
            fileSize: 1024 * (i + 1),
            createdAt: created,
          ),
      ],
    );
  }

  Future<List<String>> idsOf(Future<List<FeedbackRecord>> query) async =>
      (await query).map((r) => r.report.id).toList();

  group('foreign keys', () {
    test(
      'are enforced, so an attachment cannot be orphaned on insert',
      () async {
        // Proves `PRAGMA foreign_keys = ON` in the migration strategy actually
        // took effect: SQLite silently ignores foreign keys without it.
        await expectLater(
          db
              .into(db.mediaAttachments)
              .insert(
                MediaAttachmentsCompanion.insert(
                  id: rid('stray'),
                  bugReportId: rid('no-such-report'),
                  filePath: '/x.jpg',
                  fileName: 'x.jpg',
                  mediaType: MediaType.image,
                  fileSize: 10,
                  createdAt: DateTime.utc(2026),
                ),
              ),
          throwsA(isA<SqliteException>()),
        );
      },
    );

    test('cascade, so deleting a report removes its attachments', () async {
      await seed(reportId: rid('r1'), attachments: 3);
      expect(await db.select(db.mediaAttachments).get(), hasLength(3));

      final deleted = await service.deleteFeedbackEntry(rid('r1'));
      expect(deleted, isA<FeedbackRecord>());
      expect(await db.select(db.mediaAttachments).get(), isEmpty);
      expect(await db.select(db.bugReports).get(), isEmpty);
    });
  });

  group('createFeedbackEntry', () {
    test('writes user, report and attachments together', () async {
      await seed(reportId: rid('r1'), attachments: 2);

      final record = (await service.findFeedbackEntry(rid('r1')))!;
      expect(record.report.id, rid('r1'));
      expect(record.user.name, 'Jordan Mensah');
      expect(record.attachments, hasLength(2));
      expect(record.attachments.first.fileSize, 1024);
    });

    test(
      'reports an existing id, so a retried tap cannot store twice',
      () async {
        await seed(reportId: rid('r1'));
        expect(await service.reportExists(rid('r1')), isTrue);
        expect(await service.reportExists(rid('r2')), isFalse);
      },
    );

    test('rolls back entirely when an attachment insert fails', () async {
      // Two attachments with the same primary key: the batch fails, and the
      // transaction must leave no half-written report behind.
      final created = DateTime.utc(2026, 3, 1, 9);
      await expectLater(
        service.createFeedbackEntry(
          user: FeedbackUserRow(
            id: rid('u1'),
            name: 'A',
            email: 'a@example.com',
            contact: '123456789',
            createdAt: created,
          ),
          report: BugReportRow(
            id: rid('r1'),
            userId: rid('u1'),
            description: 'x' * 30,
            deviceManufacturer: 'Google',
            deviceModel: 'Pixel',
            operatingSystem: 'Android',
            osVersion: '15',
            appVersion: '1.0.0',
            ownerEmail: 'owner@example.com',
            createdAt: created,
          ),
          attachments: [
            MediaAttachmentRow(
              id: rid('dup'),
              bugReportId: rid('r1'),
              filePath: '/a.jpg',
              fileName: 'a.jpg',
              mediaType: MediaType.image,
              fileSize: 1,
              createdAt: created,
            ),
            MediaAttachmentRow(
              id: rid('dup'),
              bugReportId: rid('r1'),
              filePath: '/b.jpg',
              fileName: 'b.jpg',
              mediaType: MediaType.image,
              fileSize: 1,
              createdAt: created,
            ),
          ],
        ),
        throwsA(isA<SqliteException>()),
      );

      expect(await db.select(db.bugReports).get(), isEmpty);
      expect(await db.select(db.feedbackUsers).get(), isEmpty);
    });
  });

  group('queryFeedbackEntries', () {
    setUp(() async {
      await seed(
        reportId: rid('r1'),
        name: 'Abena Osei',
        email: 'abena@example.com',
        description: 'Login screen spins forever on a slow connection.',
        createdAt: DateTime.utc(2026, 3, 1),
      );
      await seed(
        reportId: rid('r2'),
        name: 'Kwame Boateng',
        email: 'kwame@example.com',
        description: 'The CSV export is missing the final row.',
        attachments: 2,
        createdAt: DateTime.utc(2026, 3, 5),
      );
      await seed(
        reportId: rid('r3'),
        name: 'Zuri Anan',
        email: 'zuri@example.com',
        description: 'Attachment thumbnails are blurry.',
        attachments: 1,
        createdAt: DateTime.utc(2026, 3, 3),
      );
    });

    test('counts every entry', () async {
      expect(await service.countFeedbackEntries(), 3);
    });

    test('sorts newest first by default', () async {
      expect(await idsOf(service.queryFeedbackEntries()), [
        rid('r2'),
        rid('r3'),
        rid('r1'),
      ]);
    });

    test('sorts oldest first', () async {
      expect(
        await idsOf(
          service.queryFeedbackEntries(sort: FeedbackSort.oldestFirst),
        ),
        [rid('r1'), rid('r3'), rid('r2')],
      );
    });

    test('sorts by submitter name', () async {
      final records = await service.queryFeedbackEntries(
        sort: FeedbackSort.submitterName,
      );
      expect(records.first.user.name, 'Abena Osei');
      expect(records.last.user.name, 'Zuri Anan');
    });

    test('searches the description', () async {
      expect(await idsOf(service.queryFeedbackEntries(search: 'CSV')), [
        rid('r2'),
      ]);
    });

    test('searches name and email', () async {
      expect(await idsOf(service.queryFeedbackEntries(search: 'Abena')), [
        rid('r1'),
      ]);
      expect(
        await idsOf(service.queryFeedbackEntries(search: 'kwame@example')),
        [rid('r2')],
      );
    });

    test(
      'is parameterised, so a quote in the search term is just text',
      () async {
        // A classic injection payload must come back as "no matches", not as a
        // syntax error and not by dropping the table.
        final records = await service.queryFeedbackEntries(
          search: "'; DROP TABLE bug_reports; --",
        );
        expect(records, isEmpty);
        expect(await service.countFeedbackEntries(), 3);
      },
    );

    test('treats a wildcard-only term as no search at all', () async {
      // '%' is stripped, leaving an empty term, which is the same as clearing
      // the search box. The point is that it never reaches LIKE as a pattern.
      expect(await service.queryFeedbackEntries(search: '%'), hasLength(3));
    });

    test(
      'treats "%" inside a term as a literal character, not a wildcard',
      () async {
        // A real LIKE wildcard would make this match "The CSV export is
        // missing the final row."
        expect(
          await service.queryFeedbackEntries(search: 'CSV%export'),
          isEmpty,
        );
      },
    );

    test('filters by attachment presence', () async {
      expect(
        await idsOf(
          service.queryFeedbackEntries(filter: FeedbackFilter.withAttachments),
        ),
        [rid('r2'), rid('r3')],
      );
      expect(
        await idsOf(
          service.queryFeedbackEntries(
            filter: FeedbackFilter.withoutAttachments,
          ),
        ),
        [rid('r1')],
      );
    });

    test('groups attachments onto the right report', () async {
      final records = await service.queryFeedbackEntries();
      final byId = {for (final r in records) r.report.id: r};
      expect(byId[rid('r1')]!.attachments, isEmpty);
      expect(byId[rid('r2')]!.attachments, hasLength(2));
      expect(byId[rid('r3')]!.attachments, hasLength(1));
    });

    test('exports oldest first, so the CSV reads chronologically', () async {
      expect(await idsOf(service.allFeedbackEntriesForExport()), [
        rid('r1'),
        rid('r3'),
        rid('r2'),
      ]);
    });
  });

  group('deleteFeedbackEntry', () {
    test('returns the record so its files can be cleaned up', () async {
      await seed(reportId: rid('r1'), attachments: 2);
      final deleted = (await service.deleteFeedbackEntry(rid('r1')))!;
      expect(deleted.attachments.map((a) => a.filePath), [
        '/private/media/${aid(rid('r1'), 0)}.jpg',
        '/private/media/${aid(rid('r1'), 1)}.jpg',
      ]);
    });

    test('removes the submitter row once no report references it', () async {
      await seed(reportId: rid('r1'));
      await service.deleteFeedbackEntry(rid('r1'));
      expect(await db.select(db.feedbackUsers).get(), isEmpty);
    });

    test(
      'returns null for a missing id instead of pretending to delete',
      () async {
        expect(await service.deleteFeedbackEntry(rid('nope')), isNull);
      },
    );
  });

  group('public copies', () {
    test('are recorded and can be listed back for cleanup', () async {
      await seed(reportId: rid('r1'), attachments: 1);
      await service.setAttachmentPublicLocation(
        attachmentId: aid(rid('r1'), 0),
        publicUri: 'content://downloads/feedback_r1_1.jpg',
        publicFileName: 'feedback_r1_1.jpg',
      );

      final withCopies = await service.attachmentsWithPublicCopies();
      expect(withCopies, hasLength(1));
      expect(withCopies.single.publicFileName, 'feedback_r1_1.jpg');
    });

    test('are absent by default', () async {
      await seed(reportId: rid('r1'), attachments: 1);
      expect(await service.attachmentsWithPublicCopies(), isEmpty);
    });
  });

  group('stripLikeWildcards', () {
    test('removes the characters LIKE treats as patterns', () {
      expect(DatabaseService.stripLikeWildcards('100%_off\\'), '100off');
      expect(DatabaseService.stripLikeWildcards('plain text'), 'plain text');
    });
  });
}
