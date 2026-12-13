import 'package:feedback_app/core/errors/failures.dart';
import 'package:feedback_app/core/utils/result.dart';
import 'package:feedback_app/data/services/csv_export_service.dart';
import 'package:feedback_app/domain/entities/feedback_entry.dart';
import 'package:feedback_app/domain/repositories/feedback_repository.dart';
import 'package:feedback_app/domain/usecases/export_feedback.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/test_doubles.dart';

class _MockFeedbackRepository extends Mock implements FeedbackRepository {}

class _MockCsvExportService extends Mock implements CsvExportService {}

/// The export is the one place where collected personal data leaves the app,
/// so the order of its gates is the thing under test: the session must be
/// revalidated, then the owner verified by the OS, and only then may the
/// database be read and a file written.
void main() {
  late FakeAuthRepository auth;
  late MockBiometricAuthService biometrics;
  late _MockFeedbackRepository repository;
  late _MockCsvExportService csv;
  late ExportFeedback useCase;

  final outcome = ExportOutcome(
    fileName: 'feedback_export_20260301_093000.csv',
    privatePath: '/private/exports/feedback_export_20260301_093000.csv',
    recordCount: 1,
    publicDisplayPath: 'Download/FeedbackCollector/Exports',
    publicUri: 'content://downloads/feedback_export_20260301_093000.csv',
  );

  setUpAll(() {
    registerFallbackValue(<FeedbackEntry>[]);
    registerFallbackValue(outcome);
  });

  setUp(() {
    auth = FakeAuthRepository(owner: testOwner);
    biometrics = MockBiometricAuthService();
    repository = _MockFeedbackRepository();
    csv = _MockCsvExportService();
    useCase = ExportFeedback(
      authRepository: auth,
      feedbackRepository: repository,
      biometricAuthService: biometrics,
      csvExportService: csv,
      logger: silentLogger(),
    );

    when(
      () => biometrics.authenticate(reason: any(named: 'reason')),
    ).thenAnswer((_) async => const Result.success(null));
    when(
      () => repository.allForExport(),
    ).thenAnswer((_) async => Result.success([testEntry()]));
    when(
      () => csv.export(
        entries: any(named: 'entries'),
        now: any(named: 'now'),
      ),
    ).thenAnswer((_) async => Result.success(outcome));
    when(() => csv.pruneLocalExports()).thenAnswer((_) async {});
  });

  group('the happy path', () {
    test('revalidates the session, verifies the owner, then writes', () async {
      final result = await useCase();

      expect(result.isSuccess, isTrue);
      expect(result.valueOrNull!.fileName, outcome.fileName);
      expect(auth.requireFreshOwnerCalls, 1);
      verify(
        () => biometrics.authenticate(reason: any(named: 'reason')),
      ).called(1);
      verify(() => repository.allForExport()).called(1);
    });

    test('prunes older local exports once the file is written', () async {
      await useCase();
      verify(() => csv.pruneLocalExports()).called(1);
    });
  });

  group('authentication gate', () {
    test('refuses when nobody is signed in', () async {
      auth.signOutLocally();

      final result = await useCase();

      expect(result.failureOrNull, isA<UnauthorizedFailure>());
      verifyNever(() => biometrics.authenticate(reason: any(named: 'reason')));
      verifyNever(() => repository.allForExport());
    });

    test(
      'refuses when the session has expired, even with a cached user',
      () async {
        // A locally stored login flag must not be enough: the token is checked.
        useCase = ExportFeedback(
          authRepository: FakeAuthRepository(
            owner: testOwner,
            sessionExpired: true,
          ),
          feedbackRepository: repository,
          biometricAuthService: biometrics,
          csvExportService: csv,
          logger: silentLogger(),
        );

        final result = await useCase();

        expect(result.failureOrNull, isA<UnauthorizedFailure>());
        verifyNever(() => repository.allForExport());
      },
    );
  });

  group('biometric gate', () {
    test('writes nothing when the owner cancels the prompt', () async {
      when(
        () => biometrics.authenticate(reason: any(named: 'reason')),
      ).thenAnswer(
        (_) async => const Result.failure(
          BiometricFailure(
            'Verification was cancelled.',
            reason: BiometricFailureReason.cancelled,
          ),
        ),
      );

      final result = await useCase();

      expect(result.failureOrNull, isA<BiometricFailure>());
      // The database is not even read, so no personal data is assembled in
      // memory for an export that was refused.
      verifyNever(() => repository.allForExport());
      verifyNever(
        () => csv.export(
          entries: any(named: 'entries'),
          now: any(named: 'now'),
        ),
      );
    });

    test('writes nothing when verification fails outright', () async {
      when(
        () => biometrics.authenticate(reason: any(named: 'reason')),
      ).thenAnswer(
        (_) async => const Result.failure(
          BiometricFailure(
            'Verification failed.',
            reason: BiometricFailureReason.failed,
          ),
        ),
      );

      expect((await useCase()).isFailure, isTrue);
      verifyNever(
        () => csv.export(
          entries: any(named: 'entries'),
          now: any(named: 'now'),
        ),
      );
    });

    test('writes nothing when the device has no lock set up', () async {
      when(
        () => biometrics.authenticate(reason: any(named: 'reason')),
      ).thenAnswer(
        (_) async => const Result.failure(
          BiometricFailure(
            'Set a screen lock to export.',
            reason: BiometricFailureReason.notEnrolled,
          ),
        ),
      );

      final result = await useCase();
      final failure = result.failureOrNull! as BiometricFailure;
      expect(failure.reason, BiometricFailureReason.notEnrolled);
      verifyNever(
        () => csv.export(
          entries: any(named: 'entries'),
          now: any(named: 'now'),
        ),
      );
    });

    test('asks for verification with a reason the owner can read', () async {
      await useCase();
      final captured =
          verify(
                () => biometrics.authenticate(
                  reason: captureAny(named: 'reason'),
                ),
              ).captured.single
              as String;
      expect(captured, isNotEmpty);
      expect(captured.toLowerCase(), contains('export'));
    });
  });

  group('empty database', () {
    test('still exports, producing a header-only file', () async {
      when(
        () => repository.allForExport(),
      ).thenAnswer((_) async => const Result.success(<FeedbackEntry>[]));
      when(
        () => csv.export(
          entries: any(named: 'entries'),
          now: any(named: 'now'),
        ),
      ).thenAnswer(
        (_) async => Result.success(
          ExportOutcome(
            fileName: outcome.fileName,
            privatePath: outcome.privatePath,
            recordCount: 0,
          ),
        ),
      );

      final result = await useCase();
      expect(result.isSuccess, isTrue);
      expect(result.valueOrNull!.recordCount, 0);
    });
  });

  group('failures below', () {
    test('a database read failure is reported, not swallowed', () async {
      when(() => repository.allForExport()).thenAnswer(
        (_) async => const Result.failure(DatabaseFailure('read failed')),
      );

      expect((await useCase()).failureOrNull, isA<DatabaseFailure>());
    });

    test('a file write failure is reported', () async {
      when(
        () => csv.export(
          entries: any(named: 'entries'),
          now: any(named: 'now'),
        ),
      ).thenAnswer(
        (_) async => const Result.failure(ExportFailure('disk full')),
      );

      expect((await useCase()).failureOrNull, isA<ExportFailure>());
    });
  });

  group('share', () {
    test(
      'revalidates the session before handing the file to another app',
      () async {
        when(
          () => csv.share(any()),
        ).thenAnswer((_) async => const Result.success(null));

        final result = await useCase.share(outcome);

        expect(result.isSuccess, isTrue);
        expect(auth.requireFreshOwnerCalls, 1);
        verify(() => csv.share(outcome)).called(1);
      },
    );

    test('refuses to share after sign-out', () async {
      when(
        () => csv.share(any()),
      ).thenAnswer((_) async => const Result.success(null));
      auth.signOutLocally();

      final result = await useCase.share(outcome);

      expect(result.failureOrNull, isA<UnauthorizedFailure>());
      verifyNever(() => csv.share(any()));
    });
  });
}
