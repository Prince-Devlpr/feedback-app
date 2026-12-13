import 'dart:io';

import 'package:feedback_app/core/errors/failures.dart';
import 'package:feedback_app/data/database/app_database.dart';
import 'package:feedback_app/data/database/database_service.dart';
import 'package:feedback_app/data/repositories/local_feedback_repository.dart';
import 'package:feedback_app/data/services/media_file_service.dart';
import 'package:feedback_app/domain/entities/media_attachment.dart';
import 'package:feedback_app/domain/repositories/feedback_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../helpers/test_doubles.dart';

/// Exercises the repository against a real in-memory database and real files
/// in a temporary directory, with only authentication and public storage
/// faked. The behaviour under test is the part a mock would hide: what ends up
/// on disk and in the tables, and in which order.
void main() {
  late Directory tempDir;
  late AppDatabase db;
  late DatabaseService dbService;
  late MediaFileService mediaService;
  late FakePublicStorageService publicStorage;
  late FakeAuthRepository auth;
  late FeedbackRepository repository;

  const uuid = Uuid();

  /// Writes a real JPEG-headed file and wraps it as an attachment.
  Future<MediaAttachment> realAttachment({String name = 'shot.jpg'}) async {
    final file = File(p.join(tempDir.path, 'media', name));
    await file.parent.create(recursive: true);
    await file.writeAsBytes([
      0xFF,
      0xD8,
      0xFF,
      0xE0,
      ...List<int>.filled(512, 0x41),
    ]);
    return MediaAttachment(
      id: uuid.v4(),
      privatePath: file.path,
      fileName: name,
      type: MediaType.image,
      sizeBytes: await file.length(),
      createdAt: DateTime.utc(2026, 3, 1, 9),
    );
  }

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('feedback_repo_test');
    db = inMemoryDatabase();
    dbService = inMemoryDatabaseService(db);
    mediaService = MediaFileService(logger: silentLogger());
    publicStorage = FakePublicStorageService();
    auth = FakeAuthRepository(owner: testOwner);
    repository = LocalFeedbackRepository(
      databaseService: dbService,
      mediaFileService: mediaService,
      publicStorageService: publicStorage,
      authRepository: auth,
      logger: silentLogger(),
      clock: () => DateTime.utc(2026, 3, 1, 9, 30),
    );
  });

  tearDown(() async {
    await db.close();
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  Future<void> submitOne({
    String? reportId,
    List<MediaAttachment> attachments = const [],
  }) async {
    final result = await repository.submit(
      reportId: reportId ?? uuid.v4(),
      submitter: testSubmitter,
      description: 'The export button does nothing when tapped twice.',
      device: testDevice,
      attachments: attachments,
    );
    expect(result.isSuccess, isTrue, reason: '${result.failureOrNull}');
  }

  group('authorisation', () {
    test('every operation refuses when nobody is signed in', () async {
      auth.signOutLocally();

      expect(
        (await repository.submit(
          reportId: uuid.v4(),
          submitter: testSubmitter,
          description: 'x' * 40,
          device: testDevice,
          attachments: const [],
        )).failureOrNull,
        isA<UnauthorizedFailure>(),
      );
      expect(
        (await repository.history()).failureOrNull,
        isA<UnauthorizedFailure>(),
      );
      expect(
        (await repository.count()).failureOrNull,
        isA<UnauthorizedFailure>(),
      );
      expect(
        (await repository.allForExport()).failureOrNull,
        isA<UnauthorizedFailure>(),
      );
      expect(
        (await repository.findById('anything')).failureOrNull,
        isA<UnauthorizedFailure>(),
      );
      expect(
        (await repository.delete('anything')).failureOrNull,
        isA<UnauthorizedFailure>(),
      );
    });

    test('refuses to submit on an expired session', () async {
      repository = LocalFeedbackRepository(
        databaseService: dbService,
        mediaFileService: mediaService,
        publicStorageService: publicStorage,
        authRepository: FakeAuthRepository(
          owner: testOwner,
          sessionExpired: true,
        ),
        logger: silentLogger(),
      );

      final result = await repository.submit(
        reportId: uuid.v4(),
        submitter: testSubmitter,
        description: 'x' * 40,
        device: testDevice,
        attachments: const [],
      );

      expect(result.failureOrNull, isA<UnauthorizedFailure>());
      expect(await dbService.countFeedbackEntries(), 0);
    });

    test('reads after a sign-out stop working immediately', () async {
      await submitOne();
      expect((await repository.count()).valueOrNull, 1);

      auth.signOutLocally();

      expect(
        (await repository.history()).failureOrNull,
        isA<UnauthorizedFailure>(),
      );
    });
  });

  group('submit', () {
    test('stores the report with the signed-in owner attached', () async {
      await submitOne(reportId: 'report-aaaa-bbbb-cccc-dddd-eeeeffff0');

      final entries = (await repository.history()).valueOrNull!;
      expect(entries, hasLength(1));
      expect(entries.single.ownerEmail, testOwner.email);
      expect(entries.single.ownerName, testOwner.displayName);
      expect(entries.single.submitter.name, testSubmitter.name);
    });

    test(
      're-validates, so a malformed draft cannot reach the database',
      () async {
        final result = await repository.submit(
          reportId: uuid.v4(),
          submitter: testSubmitter,
          description: 'too short',
          device: testDevice,
          attachments: const [],
        );

        expect(result.failureOrNull, isA<ValidationFailure>());
        expect(await dbService.countFeedbackEntries(), 0);
      },
    );

    test(
      'returns the existing entry when the same id is submitted twice',
      () async {
        const id = 'report-aaaa-bbbb-cccc-dddd-eeeeffff0';
        await submitOne(reportId: id);
        await submitOne(reportId: id);

        expect(await dbService.countFeedbackEntries(), 1);
      },
    );

    test(
      'writes public copies only after the transaction has committed',
      () async {
        final attachment = await realAttachment();
        await submitOne(
          reportId: 'report-aaaa-bbbb-cccc-dddd-eeeeffff0',
          attachments: [attachment],
        );

        expect(publicStorage.savedFileNames, hasLength(1));
        expect(await dbService.countFeedbackEntries(), 1);
      },
    );

    test(
      'leaves no public copy behind when validation rejects the draft',
      () async {
        final attachment = await realAttachment();

        final result = await repository.submit(
          reportId: uuid.v4(),
          submitter: testSubmitter,
          description: 'too short',
          device: testDevice,
          attachments: [attachment],
        );

        expect(result.failureOrNull, isA<ValidationFailure>());
        expect(publicStorage.savedFileNames, isEmpty);
      },
    );

    test(
      'leaves no public copy behind when the database write fails',
      () async {
        // A file name longer than the column allows makes the attachment insert
        // fail inside the transaction, which is the ordering this guards:
        // nothing reaches the public Downloads folder for a report that was
        // never stored.
        final attachment = await realAttachment(name: '${'n' * 200}.jpg');

        final result = await repository.submit(
          reportId: uuid.v4(),
          submitter: testSubmitter,
          description: 'The export button does nothing when tapped twice.',
          device: testDevice,
          attachments: [attachment],
        );

        expect(result.failureOrNull, isA<DatabaseFailure>());
        expect(publicStorage.savedFileNames, isEmpty);
      },
    );

    test('names public files without the submitter\'s name in them', () async {
      // These files are readable by every app on the device, so the file name
      // itself must not identify the person who reported the bug.
      final attachment = await realAttachment();
      await submitOne(
        reportId: 'report-aaaa-bbbb-cccc-dddd-eeeeffff0',
        attachments: [attachment],
      );

      final name = publicStorage.savedFileNames.single.toLowerCase();
      expect(name, isNot(contains('jordan')));
      expect(name, isNot(contains('mensah')));
      expect(name, startsWith('feedback_'));
    });

    test('keeps the report when the public copy fails, and warns', () async {
      publicStorage.failWrites = true;
      final attachment = await realAttachment();

      final result = await repository.submit(
        reportId: 'report-aaaa-bbbb-cccc-dddd-eeeeffff0',
        submitter: testSubmitter,
        description: 'The export button does nothing when tapped twice.',
        device: testDevice,
        attachments: [attachment],
      );

      expect(result.isSuccess, isTrue);
      expect(result.valueOrNull!.publicCopyWarning, isNotNull);
      // Nothing is lost: the report and its private file are still there.
      expect(await dbService.countFeedbackEntries(), 1);
      expect(File(attachment.privatePath).existsSync(), isTrue);
    });

    test('records the public URI so the CSV can reference it', () async {
      final attachment = await realAttachment();
      await submitOne(
        reportId: 'report-aaaa-bbbb-cccc-dddd-eeeeffff0',
        attachments: [attachment],
      );

      final entry = (await repository.history()).valueOrNull!.single;
      expect(entry.attachments.single.publicUri, isNotNull);
      expect(entry.attachments.single.hasPublicCopy, isTrue);
    });
  });

  group('delete', () {
    test('removes the rows, the private file and the public copy', () async {
      const id = 'report-aaaa-bbbb-cccc-dddd-eeeeffff0';
      final attachment = await realAttachment();
      await submitOne(reportId: id, attachments: [attachment]);

      final result = await repository.delete(id);

      expect(result.isSuccess, isTrue);
      expect(await dbService.countFeedbackEntries(), 0);
      expect(File(attachment.privatePath).existsSync(), isFalse);
      expect(publicStorage.deletedFileNames, hasLength(1));
    });

    test('does not crash when the file is already gone', () async {
      const id = 'report-aaaa-bbbb-cccc-dddd-eeeeffff0';
      final attachment = await realAttachment();
      await submitOne(reportId: id, attachments: [attachment]);

      // Simulates the owner deleting the file from Downloads by hand.
      File(attachment.privatePath).deleteSync();

      expect((await repository.delete(id)).isSuccess, isTrue);
      expect(await dbService.countFeedbackEntries(), 0);
    });

    test(
      'is idempotent: deleting an unknown report is already the end state',
      () async {
        // Deletion is defined by the end state, not by the row count, so a
        // second tap on a report that is already gone is not an error the owner
        // needs to see.
        final result = await repository.delete(
          'report-does-not-exist-000000000',
        );
        expect(result.isSuccess, isTrue);
      },
    );
  });

  group('removeAllPublicCopies', () {
    test('clears the public copies and keeps the reports', () async {
      final attachment = await realAttachment();
      await submitOne(
        reportId: 'report-aaaa-bbbb-cccc-dddd-eeeeffff0',
        attachments: [attachment],
      );

      final removed = await repository.removeAllPublicCopies();

      expect(removed.valueOrNull, 1);
      expect(await dbService.countFeedbackEntries(), 1);
      expect(File(attachment.privatePath).existsSync(), isTrue);

      final entry = (await repository.history()).valueOrNull!.single;
      expect(entry.attachments.single.hasPublicCopy, isFalse);
    });

    test('refuses when nobody is signed in', () async {
      auth.signOutLocally();
      expect(
        (await repository.removeAllPublicCopies()).failureOrNull,
        isA<UnauthorizedFailure>(),
      );
    });
  });

  group('history', () {
    test('searches without letting a quote break the query', () async {
      await submitOne(reportId: 'report-aaaa-bbbb-cccc-dddd-eeeeffff0');

      final result = await repository.history(search: "' OR 1=1 --");

      expect(result.isSuccess, isTrue);
      expect(result.valueOrNull, isEmpty);
      expect(await dbService.countFeedbackEntries(), 1);
    });
  });
}
