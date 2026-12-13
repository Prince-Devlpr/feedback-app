import '../../core/errors/failures.dart';
import '../../core/services/app_logger.dart';
import '../../core/services/biometric_auth_service.dart';
import '../../core/utils/result.dart';
import '../../data/services/csv_export_service.dart';
import '../repositories/auth_repository.dart';
import '../repositories/feedback_repository.dart';

/// The only path to a CSV export.
///
/// The order of the three gates is the point of this class:
///
/// 1. the Firebase session is revalidated, so a signed-out or revoked owner
///    cannot export;
/// 2. the operating system verifies the person holding the device with
///    fingerprint, face or the device credential;
/// 3. only then is any feedback read or written.
///
/// Nothing is generated before step 2 succeeds, so a cancelled prompt leaves
/// no file behind — not even a temporary one.
class ExportFeedback {
  const ExportFeedback({
    required AuthRepository authRepository,
    required FeedbackRepository feedbackRepository,
    required BiometricAuthService biometricAuthService,
    required CsvExportService csvExportService,
    required AppLogger logger,
    DateTime Function()? clock,
  }) : _auth = authRepository,
       _feedback = feedbackRepository,
       _biometrics = biometricAuthService,
       _csv = csvExportService,
       _logger = logger,
       _clock = clock;

  final AuthRepository _auth;
  final FeedbackRepository _feedback;
  final BiometricAuthService _biometrics;
  final CsvExportService _csv;
  final AppLogger _logger;
  final DateTime Function()? _clock;

  Future<Result<ExportOutcome>> call() async {
    final session = await _auth.requireFreshOwner();
    if (session.isFailure) return Result.failure(session.failureOrNull!);

    final verified = await _biometrics.authenticate(
      reason: 'Verify your identity to export collected feedback',
    );
    if (verified.isFailure) return Result.failure(verified.failureOrNull!);

    final entries = await _feedback.allForExport();
    if (entries.isFailure) return Result.failure(entries.failureOrNull!);

    final list = entries.valueOrNull!;
    if (list.isEmpty) {
      // A header-only file is still written, so the owner gets a valid CSV
      // rather than a dead end, and the UI says plainly that it is empty.
      _logger.info('Exporting an empty feedback database.');
    }

    final result = await _csv.export(
      entries: list,
      now: (_clock ?? DateTime.now)(),
    );
    if (result.isSuccess) {
      // Keeps generated CSVs from piling up inside the app.
      await _csv.pruneLocalExports();
    }
    return result;
  }

  /// Opens the share sheet for an export the owner just created.
  Future<Result<void>> share(ExportOutcome outcome) async {
    final session = await _auth.requireFreshOwner();
    if (session.isFailure) return Result.failure(session.failureOrNull!);
    return _csv.share(outcome);
  }

  /// Whether this device can verify the owner at all, so the UI can explain
  /// up front why export may be unavailable.
  Future<BiometricAvailability> verificationAvailability() {
    return _biometrics.availability();
  }

  /// Guards against showing the export sheet to someone who is not signed in.
  Failure? authorizationProblem() {
    if (_auth.currentOwner == null) return const UnauthorizedFailure();
    return null;
  }
}
