import 'dart:io';

import 'package:drift/native.dart';
import 'package:feedback_app/data/database/app_database.dart';
import 'package:feedback_app/data/database/database_service.dart';
import 'package:feedback_app/data/repositories/local_feedback_repository.dart';
import 'package:feedback_app/data/services/csv_builder.dart';
import 'package:feedback_app/data/services/media_file_service.dart';
import 'package:feedback_app/data/services/public_storage_service.dart';
import 'package:feedback_app/domain/entities/device_owner.dart';
import 'package:feedback_app/domain/entities/media_attachment.dart';
import 'package:feedback_app/domain/entities/submitter_details.dart';
import 'package:feedback_app/domain/repositories/auth_repository.dart';
import 'package:feedback_app/core/services/app_logger.dart';
import 'package:feedback_app/core/services/device_info_service.dart';
import 'package:feedback_app/core/services/permission_service.dart';
import 'package:feedback_app/core/utils/result.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:logger/logger.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

/// End-to-end check of the data path, on a device.
///
/// Runs with `flutter test integration_test/feedback_flow_test.dart -d <id>`.
///
/// This exercises the whole chain that the assignment is graded on — collect,
/// persist, survive a restart, read back, export — against the real SQLite
/// engine, the real file system and, on Android, the real MediaStore. The two
/// things it deliberately does not drive are Google Sign-In and the biometric
/// prompt: both need a human at the device, so authentication is supplied by a
/// stub here and those flows are verified by hand (see README.md).
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const owner = DeviceOwner(
    uid: 'integration-owner',
    email: 'owner@example.com',
    displayName: 'Ada Owner',
  );

  const submitter = SubmitterDetails(
    name: 'Jordan Mensah',
    email: 'jordan@example.com',
    contact: '+91 98765 43210',
  );

  const description =
      'Tapping Export twice in a row produces two files instead of one.';

  late Directory workDir;
  late AppLogger logger;
  late PublicStorageService publicStorage;

  setUpAll(() async {
    logger = AppLogger(logger: Logger(level: Level.off));
    publicStorage = PublicStorageService(
      logger: logger,
      permissionService: PermissionService(logger: logger),
    );
    await publicStorage.initialize();
  });

  setUp(() async {
    workDir = await Directory.systemTemp.createTemp('feedback_integration');
  });

  tearDown(() {
    if (workDir.existsSync()) workDir.deleteSync(recursive: true);
  });

  /// Builds the stack the way dependency injection does, but against a
  /// database file inside [workDir] so the test never touches real data.
  ({
    AppDatabase db,
    DatabaseService dbService,
    LocalFeedbackRepository repository,
    MediaFileService media,
  })
  buildStack(File databaseFile) {
    final db = AppDatabase.forTesting(NativeDatabase(databaseFile));
    final dbService = DatabaseService(db);
    final media = MediaFileService(
      logger: logger,
      supportDirectory: () async => workDir,
    );
    return (
      db: db,
      dbService: dbService,
      media: media,
      repository: LocalFeedbackRepository(
        databaseService: dbService,
        mediaFileService: media,
        publicStorageService: publicStorage,
        authRepository: _StubAuthRepository(owner),
        logger: logger,
      ),
    );
  }

  /// A real JPEG the picker could have returned.
  Future<String> writeIncomingImage(String name) async {
    final file = File(p.join(workDir.path, 'incoming', name));
    await file.parent.create(recursive: true);
    await file.writeAsBytes([
      0xFF, 0xD8, 0xFF, 0xE0,
      ...List<int>.filled(4096, 0x41),
      0xFF, 0xD9,
    ]);
    return file.path;
  }

  testWidgets('a report survives a restart and reaches the CSV', (
    tester,
  ) async {
    final databaseFile = File(p.join(workDir.path, 'integration.sqlite'));
    final reportId = const Uuid().v4();

    // ---------------------------------------------------------------- collect
    var stack = buildStack(databaseFile);

    final persisted = await stack.media.persistPickedFile(
      sourcePath: await writeIncomingImage('screenshot.jpg'),
      expectedType: MediaType.image,
      now: DateTime.now(),
    );
    expect(
      persisted.isSuccess,
      isTrue,
      reason: 'the picked file should be copied into private storage',
    );
    final attachment = persisted.valueOrNull!;
    expect(File(attachment.privatePath).existsSync(), isTrue);

    final submission = await stack.repository.submit(
      reportId: reportId,
      submitter: submitter,
      description: description,
      device: await DeviceInfoService(logger: logger).currentSnapshot(),
      attachments: [attachment],
    );
    expect(
      submission.isSuccess,
      isTrue,
      reason: 'submitting a complete report should succeed: '
          '${submission.failureOrNull?.message}',
    );

    // On Android the copy should have reached the public Download folder. If
    // the platform refused, the report is still stored and a warning is
    // reported rather than the attachment being lost.
    final outcome = submission.valueOrNull!;
    if (Platform.isAndroid && outcome.publicCopyWarning == null) {
      expect(outcome.publicDisplayPath, isNotNull);
      expect(outcome.entry.attachments.single.publicUri, isNotNull);
    }

    // ---------------------------------------------------------------- restart
    await stack.db.close();
    stack = buildStack(databaseFile);

    final afterRestart = await stack.repository.findById(reportId);
    expect(
      afterRestart.isSuccess,
      isTrue,
      reason: 'the report should be readable after reopening the database',
    );
    final reloaded = afterRestart.valueOrNull;
    expect(reloaded, isNotNull);
    expect(reloaded!.submitter.name, submitter.name);
    expect(reloaded.submitter.email, submitter.email);
    expect(reloaded.description, description);
    expect(reloaded.ownerEmail, owner.email);
    expect(reloaded.attachments, hasLength(1));
    expect(File(reloaded.attachments.single.privatePath).existsSync(), isTrue);

    // ---------------------------------------------------------------- history
    final history = await stack.repository.history();
    expect(history.valueOrNull!.map((e) => e.id), contains(reportId));

    final searched = await stack.repository.history(search: 'Jordan');
    expect(searched.valueOrNull, hasLength(1));

    final noMatch = await stack.repository.history(search: 'zzzznothing');
    expect(noMatch.valueOrNull, isEmpty);

    // ----------------------------------------------------------------- export
    // The CSV content is built from the stored rows. The biometric gate that
    // guards this in the app is verified by hand; here the point is that what
    // was collected comes back out correctly.
    final forExport = await stack.repository.allForExport();
    final csv = CsvBuilder.build(forExport.valueOrNull!);

    expect(csv.codeUnitAt(0), 0xFEFF, reason: 'UTF-8 BOM for Excel');
    expect(
      csv,
      contains(
        'Device Owner,User Details,Bug/Issue,User Device,'
        'Description and Media Links',
      ),
    );
    expect(csv, contains('Ada Owner <owner@example.com>'));
    expect(csv, contains('Jordan Mensah'));
    expect(csv, contains('Tapping Export twice'));

    // ----------------------------------------------------------------- delete
    final deleted = await stack.repository.delete(reportId);
    expect(deleted.isSuccess, isTrue);
    expect(await stack.dbService.countFeedbackEntries(), 0);
    expect(
      File(reloaded.attachments.single.privatePath).existsSync(),
      isFalse,
      reason: 'deleting a report should remove its private file too',
    );

    await stack.db.close();
  });

  testWidgets('an empty database exports a header-only file', (tester) async {
    final databaseFile = File(p.join(workDir.path, 'empty.sqlite'));
    final stack = buildStack(databaseFile);

    final entries = await stack.repository.allForExport();
    expect(entries.valueOrNull, isEmpty);

    final csv = CsvBuilder.build(entries.valueOrNull!);
    final lines = csv.split('\r\n').where((l) => l.isNotEmpty).toList();
    expect(lines, hasLength(1));

    await stack.db.close();
  });

  testWidgets('a file that is not an image is refused', (tester) async {
    final stack = buildStack(File(p.join(workDir.path, 'refuse.sqlite')));

    final script = File(p.join(workDir.path, 'incoming', 'payload.jpg'));
    await script.parent.create(recursive: true);
    await script.writeAsString('#!/bin/sh\nrm -rf /\n');

    final result = await stack.media.persistPickedFile(
      sourcePath: script.path,
      expectedType: MediaType.image,
      now: DateTime.now(),
    );

    expect(result.isFailure, isTrue);
    await stack.db.close();
  });
}

class _StubAuthRepository implements AuthRepository {
  _StubAuthRepository(this._owner);

  final DeviceOwner _owner;

  @override
  DeviceOwner? get currentOwner => _owner;

  @override
  Stream<DeviceOwner?> authStateChanges() => Stream.value(_owner);

  @override
  Future<Result<void>> initialize() async => const Result.success(null);

  @override
  Future<Result<DeviceOwner>> signInWithGoogle() async =>
      Result.success(_owner);

  @override
  Future<Result<void>> signOut() async => const Result.success(null);

  @override
  Future<Result<DeviceOwner>> requireFreshOwner() async =>
      Result.success(_owner);
}
