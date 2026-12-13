import 'package:local_auth/local_auth.dart';
import 'package:local_auth_android/local_auth_android.dart';
import 'package:local_auth_darwin/local_auth_darwin.dart';

import '../errors/failures.dart';
import '../utils/result.dart';
import 'app_logger.dart';

/// Device-level authentication used as the gate in front of CSV export.
///
/// This is the real operating system prompt via `local_auth`. There is no
/// in-app password screen anywhere in this project, nothing is compared in
/// Dart, and no biometric data is read, stored or transmitted — the platform
/// only ever answers "yes" or "no".
///
/// `biometricOnly` is deliberately false: the assignment asks for
/// "fingerprint/password", so a device PIN, pattern or password is accepted as
/// a fallback on devices with no enrolled fingerprint.
class BiometricAuthService {
  BiometricAuthService({LocalAuthentication? auth, required AppLogger logger})
    : _auth = auth ?? LocalAuthentication(),
      _logger = logger;

  final LocalAuthentication _auth;
  final AppLogger _logger;

  /// What the device can currently do, used to show accurate guidance before
  /// the owner taps Export.
  Future<BiometricAvailability> availability() async {
    try {
      final supportsBiometrics = await _auth.canCheckBiometrics;
      final supportsDevice = await _auth.isDeviceSupported();
      final enrolled = supportsBiometrics
          ? await _auth.getAvailableBiometrics()
          : const <BiometricType>[];
      return BiometricAvailability(
        hasBiometricHardware: supportsBiometrics,
        canAuthenticate: supportsDevice,
        enrolledBiometrics: enrolled,
      );
    } on Object catch (error) {
      _logger.warning('Biometric availability check failed: $error');
      return const BiometricAvailability(
        hasBiometricHardware: false,
        canAuthenticate: false,
        enrolledBiometrics: <BiometricType>[],
      );
    }
  }

  /// Prompts for fingerprint/face, falling back to the device credential.
  ///
  /// Returns a [BiometricFailure] for every unsuccessful outcome, carrying a
  /// [BiometricFailureReason] so the caller can tell "the owner changed their
  /// mind" apart from "this device cannot do it".
  Future<Result<void>> authenticate({required String reason}) async {
    final state = await availability();
    if (!state.canAuthenticate) {
      return const Result.failure(
        BiometricFailure(
          'This device cannot verify your identity. Set up a screen lock '
          '(PIN, pattern, password or fingerprint) to export feedback.',
          reason: BiometricFailureReason.unavailable,
        ),
      );
    }

    try {
      final success = await _auth.authenticate(
        localizedReason: reason,
        persistAcrossBackgrounding: true,
        biometricOnly: false,
        sensitiveTransaction: true,
        authMessages: const <AuthMessages>[
          AndroidAuthMessages(
            signInTitle: 'Verify it is you',
            signInHint: 'Confirm to export collected feedback',
            cancelButton: 'Cancel',
          ),
          IOSAuthMessages(
            cancelButton: 'Cancel',
            localizedFallbackTitle: 'Use passcode',
          ),
        ],
      );
      if (success) return const Result.success(null);
      return const Result.failure(
        BiometricFailure(
          'Verification was not completed, so nothing was exported.',
          reason: BiometricFailureReason.failed,
        ),
      );
    } on LocalAuthException catch (error, stackTrace) {
      // Only the code is logged: the description can echo platform text, and
      // nothing about the attempt is useful enough to risk in a log.
      _logger.warning('Local authentication rejected: ${error.code.name}');
      _logger.debug(stackTrace);
      return Result.failure(_mapException(error));
    } on Object catch (error, stackTrace) {
      _logger.error(
        'Local authentication error',
        error: error,
        stackTrace: stackTrace,
      );
      return const Result.failure(
        BiometricFailure(
          'Could not verify your identity, so nothing was exported.',
          reason: BiometricFailureReason.failed,
        ),
      );
    }
  }

  BiometricFailure _mapException(LocalAuthException error) {
    return switch (error.code) {
      LocalAuthExceptionCode.userCanceled ||
      LocalAuthExceptionCode.systemCanceled ||
      LocalAuthExceptionCode.timeout => const BiometricFailure(
        'Verification cancelled. Nothing was exported.',
        reason: BiometricFailureReason.cancelled,
      ),
      LocalAuthExceptionCode.noCredentialsSet => const BiometricFailure(
        'No screen lock is set up on this device. Add a PIN, pattern or '
        'password to export feedback.',
        reason: BiometricFailureReason.notEnrolled,
      ),
      LocalAuthExceptionCode.noBiometricsEnrolled => const BiometricFailure(
        'No fingerprint or face is enrolled. Enrol one, or set a device '
        'screen lock, to export feedback.',
        reason: BiometricFailureReason.notEnrolled,
      ),
      LocalAuthExceptionCode.noBiometricHardware ||
      LocalAuthExceptionCode.biometricHardwareTemporarilyUnavailable ||
      LocalAuthExceptionCode.uiUnavailable ||
      LocalAuthExceptionCode.deviceError => const BiometricFailure(
        'Identity verification is unavailable on this device right now, so '
        'export is blocked.',
        reason: BiometricFailureReason.unavailable,
      ),
      LocalAuthExceptionCode.temporaryLockout => const BiometricFailure(
        'Too many failed attempts. Try again in a moment.',
        reason: BiometricFailureReason.lockedOut,
      ),
      LocalAuthExceptionCode.biometricLockout => const BiometricFailure(
        'Verification is locked. Unlock your device with your PIN or password '
        'first.',
        reason: BiometricFailureReason.lockedOut,
      ),
      LocalAuthExceptionCode.authInProgress => const BiometricFailure(
        'A verification prompt is already open.',
        reason: BiometricFailureReason.failed,
      ),
      LocalAuthExceptionCode.userRequestedFallback ||
      LocalAuthExceptionCode.unknownError => const BiometricFailure(
        'Could not verify your identity, so nothing was exported.',
        reason: BiometricFailureReason.failed,
      ),
    };
  }
}

class BiometricAvailability {
  const BiometricAvailability({
    required this.hasBiometricHardware,
    required this.canAuthenticate,
    required this.enrolledBiometrics,
  });

  final bool hasBiometricHardware;

  /// True when the platform can authenticate at all, biometric or credential.
  final bool canAuthenticate;

  final List<BiometricType> enrolledBiometrics;

  bool get hasEnrolledBiometrics => enrolledBiometrics.isNotEmpty;

  /// Short description shown next to the export button.
  String get description {
    if (!canAuthenticate) {
      return 'No screen lock set up — export unavailable';
    }
    if (enrolledBiometrics.contains(BiometricType.face)) {
      return 'Face or device credential required';
    }
    if (enrolledBiometrics.contains(BiometricType.fingerprint) ||
        enrolledBiometrics.contains(BiometricType.strong)) {
      return 'Fingerprint or device credential required';
    }
    return 'Device credential required';
  }
}
