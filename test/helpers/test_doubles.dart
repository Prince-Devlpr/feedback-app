import 'package:drift/native.dart';
import 'package:feedback_app/core/errors/failures.dart';
import 'package:feedback_app/core/services/app_logger.dart';
import 'package:feedback_app/core/services/biometric_auth_service.dart';
import 'package:feedback_app/core/utils/result.dart';
import 'package:feedback_app/data/database/app_database.dart';
import 'package:feedback_app/data/database/database_service.dart';
import 'package:feedback_app/data/services/public_storage_service.dart';
import 'package:feedback_app/domain/entities/device_owner.dart';
import 'package:feedback_app/domain/entities/device_snapshot.dart';
import 'package:feedback_app/domain/entities/feedback_entry.dart';
import 'package:feedback_app/domain/entities/media_attachment.dart';
import 'package:feedback_app/domain/entities/submitter_details.dart';
import 'package:feedback_app/domain/repositories/auth_repository.dart';
import 'package:logger/logger.dart';
import 'package:mocktail/mocktail.dart';

/// A logger that swallows everything, so test output stays readable.
AppLogger silentLogger() => AppLogger(logger: Logger(level: Level.off));

/// A Drift database backed by memory, with the real schema and the real
/// migration strategy (so `PRAGMA foreign_keys = ON` is exercised too).
AppDatabase inMemoryDatabase() =>
    AppDatabase.forTesting(NativeDatabase.memory());

DatabaseService inMemoryDatabaseService(AppDatabase db) => DatabaseService(db);

// ---------------------------------------------------------------------------
// Fixtures
// ---------------------------------------------------------------------------

const testOwner = DeviceOwner(
  uid: 'owner-uid-1',
  email: 'owner@example.com',
  displayName: 'Ada Owner',
);

const testSubmitter = SubmitterDetails(
  name: 'Jordan Mensah',
  email: 'jordan@example.com',
  contact: '+91 98765 43210',
);

const testDevice = DeviceSnapshot(
  manufacturer: 'Google',
  model: 'Pixel 8',
  operatingSystem: 'Android',
  osVersion: '15 (API 35)',
  appVersion: '1.0.0 (1)',
);

MediaAttachment testAttachment({
  String id = 'attachment-1',
  MediaType type = MediaType.image,
  int sizeBytes = 2048,
  String? publicUri,
  String? publicFileName,
  String? fingerprint,
}) {
  return MediaAttachment(
    id: id,
    privatePath: '/private/media/$id.jpg',
    fileName: '$id.jpg',
    type: type,
    sizeBytes: sizeBytes,
    createdAt: DateTime.utc(2026, 3, 1, 10),
    publicUri: publicUri,
    publicFileName: publicFileName,
    contentFingerprint: fingerprint,
  );
}

FeedbackEntry testEntry({
  String id = 'report-1',
  String description = 'The export button does nothing when tapped twice.',
  List<MediaAttachment> attachments = const [],
  DateTime? createdAt,
}) {
  return FeedbackEntry(
    id: id,
    submitter: testSubmitter,
    description: description,
    device: testDevice,
    ownerEmail: testOwner.email,
    ownerName: testOwner.displayName,
    createdAt: createdAt ?? DateTime.utc(2026, 3, 1, 9, 30),
    attachments: attachments,
  );
}

// ---------------------------------------------------------------------------
// Mocks
// ---------------------------------------------------------------------------

class MockAuthRepository extends Mock implements AuthRepository {}

class MockBiometricAuthService extends Mock implements BiometricAuthService {}

class MockPublicStorageService extends Mock implements PublicStorageService {}

/// An [AuthRepository] that is simply signed in or out, for the cases where a
/// mock's verification features are not needed.
class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({DeviceOwner? owner, this.sessionExpired = false})
    : _owner = owner;

  DeviceOwner? _owner;

  /// When true, [requireFreshOwner] reports an expired session even though
  /// [currentOwner] is set — the "token revoked while backgrounded" case.
  final bool sessionExpired;

  int requireFreshOwnerCalls = 0;

  void signOutLocally() => _owner = null;

  @override
  DeviceOwner? get currentOwner => _owner;

  @override
  Stream<DeviceOwner?> authStateChanges() => Stream.value(_owner);

  @override
  Future<Result<void>> initialize() async => const Result.success(null);

  @override
  Future<Result<DeviceOwner>> signInWithGoogle() async {
    final owner = _owner;
    if (owner == null) {
      return const Result.failure(AuthFailure('not configured'));
    }
    return Result.success(owner);
  }

  @override
  Future<Result<void>> signOut() async {
    _owner = null;
    return const Result.success(null);
  }

  @override
  Future<Result<DeviceOwner>> requireFreshOwner() async {
    requireFreshOwnerCalls++;
    final owner = _owner;
    if (owner == null || sessionExpired) {
      return const Result.failure(UnauthorizedFailure());
    }
    return Result.success(owner);
  }
}

/// Records what was asked of public storage, and can be told to fail.
class FakePublicStorageService implements PublicStorageService {
  FakePublicStorageService({this.failWrites = false});

  bool failWrites;

  final List<String> savedFileNames = [];
  final List<String> deletedFileNames = [];
  int initializeCalls = 0;

  @override
  Future<void> initialize() async => initializeCalls++;

  @override
  bool get isSupported => true;

  @override
  Future<Result<PublicFileLocation>> savePublicCopy({
    required String sourcePath,
    required String fileName,
    required PublicFolder folder,
  }) async {
    if (failWrites) {
      return const Result.failure(
        PublicStorageFailure('Could not save a copy to Downloads.'),
      );
    }
    savedFileNames.add(fileName);
    return Result.success(
      PublicFileLocation(
        uri: 'content://downloads/$fileName',
        fileName: fileName,
        displayPath: folder.displayPath,
      ),
    );
  }

  @override
  Future<bool> deletePublicCopy({
    required String fileName,
    required PublicFolder folder,
  }) async {
    deletedFileNames.add(fileName);
    return true;
  }
}
