import 'package:bloc_test/bloc_test.dart';
import 'package:feedback_app/core/errors/failures.dart';
import 'package:feedback_app/core/services/biometric_auth_service.dart';
import 'package:feedback_app/core/utils/result.dart';
import 'package:feedback_app/data/services/csv_export_service.dart';
import 'package:feedback_app/domain/usecases/export_feedback.dart';
import 'package:feedback_app/domain/usecases/manage_feedback_history.dart';
import 'package:feedback_app/features/export/bloc/export_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockExportFeedback extends Mock implements ExportFeedback {}

class _MockCountEntries extends Mock implements CountFeedbackEntries {}

void main() {
  late _MockExportFeedback exportFeedback;
  late _MockCountEntries countEntries;

  final outcome = ExportOutcome(
    fileName: 'feedback_export_20260301_093000.csv',
    privatePath: '/private/exports/feedback_export_20260301_093000.csv',
    recordCount: 3,
    publicDisplayPath: 'Download/FeedbackCollector/Exports',
    publicUri: 'content://downloads/feedback_export_20260301_093000.csv',
  );

  const ready = BiometricAvailability(
    hasBiometricHardware: true,
    canAuthenticate: true,
    enrolledBiometrics: [],
  );

  ExportBloc build() =>
      ExportBloc(exportFeedback: exportFeedback, countEntries: countEntries);

  setUpAll(() => registerFallbackValue(outcome));

  setUp(() {
    exportFeedback = _MockExportFeedback();
    countEntries = _MockCountEntries();

    when(() => countEntries()).thenAnswer((_) async => const Result.success(3));
    when(
      () => exportFeedback.verificationAvailability(),
    ).thenAnswer((_) async => ready);
    when(() => exportFeedback.authorizationProblem()).thenReturn(null);
    when(
      () => exportFeedback(),
    ).thenAnswer((_) async => Result.success(outcome));
    when(
      () => exportFeedback.share(any()),
    ).thenAnswer((_) async => const Result.success(null));
  });

  group('starting', () {
    blocTest<ExportBloc, ExportState>(
      'loads the record count and how this device verifies the owner',
      build: build,
      act: (bloc) => bloc.add(const ExportStarted()),
      wait: const Duration(milliseconds: 50),
      verify: (bloc) {
        expect(bloc.state.recordCount, 3);
        expect(bloc.state.availability, ready);
        expect(bloc.state.canExport, isTrue);
        expect(bloc.state.status, ExportStatus.idle);
      },
    );

    blocTest<ExportBloc, ExportState>(
      'checks authorisation before anything else',
      build: () {
        when(
          () => exportFeedback.authorizationProblem(),
        ).thenReturn(const UnauthorizedFailure());
        return build();
      },
      act: (bloc) => bloc.add(const ExportStarted()),
      wait: const Duration(milliseconds: 50),
      verify: (bloc) {
        expect(bloc.state.failure, isA<UnauthorizedFailure>());
        expect(bloc.state.canExport, isFalse);
        // Nothing about the stored data is revealed, not even how much of it
        // there is.
        verifyNever(() => countEntries());
      },
    );

    blocTest<ExportBloc, ExportState>(
      'refuses to offer an export when the device cannot verify the owner',
      build: () {
        when(() => exportFeedback.verificationAvailability()).thenAnswer(
          (_) async => const BiometricAvailability(
            hasBiometricHardware: false,
            canAuthenticate: false,
            enrolledBiometrics: [],
          ),
        );
        return build();
      },
      act: (bloc) => bloc.add(const ExportStarted()),
      wait: const Duration(milliseconds: 50),
      verify: (bloc) => expect(bloc.state.canExport, isFalse),
    );
  });

  group('exporting', () {
    blocTest<ExportBloc, ExportState>(
      'ends with the outcome and where the file went',
      build: build,
      act: (bloc) async {
        bloc.add(const ExportStarted());
        await Future<void>.delayed(const Duration(milliseconds: 30));
        bloc.add(const ExportRequested());
      },
      wait: const Duration(milliseconds: 100),
      verify: (bloc) {
        expect(bloc.state.status, ExportStatus.done);
        expect(bloc.state.outcome?.fileName, outcome.fileName);
        expect(bloc.state.isBusy, isFalse);
        expect(bloc.state.hasPublicWarning, isFalse);
      },
    );

    blocTest<ExportBloc, ExportState>(
      'reports a cancelled verification without producing a file',
      build: () {
        when(() => exportFeedback()).thenAnswer(
          (_) async => const Result.failure(
            BiometricFailure(
              'Verification was cancelled.',
              reason: BiometricFailureReason.cancelled,
            ),
          ),
        );
        return build();
      },
      act: (bloc) async {
        bloc.add(const ExportStarted());
        await Future<void>.delayed(const Duration(milliseconds: 30));
        bloc.add(const ExportRequested());
      },
      wait: const Duration(milliseconds: 100),
      verify: (bloc) {
        expect(bloc.state.status, ExportStatus.failure);
        expect(bloc.state.outcome, isNull);
        final failure = bloc.state.failure! as BiometricFailure;
        expect(failure.reason, BiometricFailureReason.cancelled);
      },
    );

    blocTest<ExportBloc, ExportState>(
      'surfaces a warning when the public copy could not be written',
      build: () {
        when(() => exportFeedback()).thenAnswer(
          (_) async => Result.success(
            ExportOutcome(
              fileName: outcome.fileName,
              privatePath: outcome.privatePath,
              recordCount: 3,
              publicWarning:
                  'The file could not be copied to your Downloads folder.',
            ),
          ),
        );
        return build();
      },
      act: (bloc) async {
        bloc.add(const ExportStarted());
        await Future<void>.delayed(const Duration(milliseconds: 30));
        bloc.add(const ExportRequested());
      },
      wait: const Duration(milliseconds: 100),
      verify: (bloc) {
        // The export still succeeded — the file exists inside the app and can
        // be shared — so the owner is warned rather than told it failed.
        expect(bloc.state.status, ExportStatus.done);
        expect(bloc.state.hasPublicWarning, isTrue);
      },
    );

    blocTest<ExportBloc, ExportState>(
      'reports a write failure as a failure',
      build: () {
        when(() => exportFeedback()).thenAnswer(
          (_) async => const Result.failure(
            ExportFailure('The CSV file could not be written.'),
          ),
        );
        return build();
      },
      act: (bloc) async {
        bloc.add(const ExportStarted());
        await Future<void>.delayed(const Duration(milliseconds: 30));
        bloc.add(const ExportRequested());
      },
      wait: const Duration(milliseconds: 100),
      verify: (bloc) {
        expect(bloc.state.status, ExportStatus.failure);
        expect(bloc.state.failure, isA<ExportFailure>());
      },
    );
  });

  group('sharing', () {
    blocTest<ExportBloc, ExportState>(
      'shares the file that was just written',
      build: build,
      act: (bloc) async {
        bloc.add(const ExportStarted());
        await Future<void>.delayed(const Duration(milliseconds: 30));
        bloc.add(const ExportRequested());
        await Future<void>.delayed(const Duration(milliseconds: 30));
        bloc.add(const ExportShareRequested());
      },
      wait: const Duration(milliseconds: 150),
      verify: (bloc) {
        verify(() => exportFeedback.share(any())).called(1);
        expect(bloc.state.isSharing, isFalse);
        expect(bloc.state.status, ExportStatus.done);
      },
    );

    blocTest<ExportBloc, ExportState>(
      'does nothing when there is no file to share',
      build: build,
      act: (bloc) => bloc.add(const ExportShareRequested()),
      wait: const Duration(milliseconds: 50),
      verify: (bloc) => verifyNever(() => exportFeedback.share(any())),
    );
  });

  group('dismissing', () {
    blocTest<ExportBloc, ExportState>(
      'returns to idle so the sheet can be opened again cleanly',
      build: build,
      act: (bloc) async {
        bloc.add(const ExportStarted());
        await Future<void>.delayed(const Duration(milliseconds: 30));
        bloc.add(const ExportRequested());
        await Future<void>.delayed(const Duration(milliseconds: 30));
        bloc.add(const ExportDismissed());
      },
      wait: const Duration(milliseconds: 150),
      verify: (bloc) {
        expect(bloc.state.status, ExportStatus.idle);
        expect(bloc.state.outcome, isNull);
        expect(bloc.state.failure, isNull);
      },
    );
  });
}
