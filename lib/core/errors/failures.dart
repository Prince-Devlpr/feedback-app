import 'package:equatable/equatable.dart';

/// Base class for every recoverable error surfaced to the presentation layer.
///
/// [message] is always safe to show to a user: it never carries a stack trace,
/// a file system path or any other internal detail. [debugDetail] is for logs
/// only and must not be rendered.
sealed class Failure extends Equatable implements Exception {
  const Failure(this.message, {this.debugDetail});

  final String message;
  final String? debugDetail;

  @override
  List<Object?> get props => [runtimeType, message];

  @override
  String toString() => '$runtimeType($message)';
}

/// Google Sign-In / Firebase Authentication problems.
class AuthFailure extends Failure {
  const AuthFailure(
    super.message, {
    super.debugDetail,
    this.isCancellation = false,
  });

  /// True when the user dismissed the Google account chooser. The UI stays
  /// silent for cancellations instead of showing an error.
  final bool isCancellation;

  @override
  List<Object?> get props => [...super.props, isCancellation];
}

/// The device owner is not signed in, or lost their session, while attempting a
/// privileged operation.
class UnauthorizedFailure extends Failure {
  const UnauthorizedFailure([
    super.message = 'You need to be signed in to do that.',
  ]);
}

/// Firebase was not configured for this build.
class ConfigurationFailure extends Failure {
  const ConfigurationFailure(super.message, {super.debugDetail});
}

class ValidationFailure extends Failure {
  const ValidationFailure(super.message, {super.debugDetail});
}

class DatabaseFailure extends Failure {
  const DatabaseFailure(super.message, {super.debugDetail});
}

class StorageFailure extends Failure {
  const StorageFailure(super.message, {super.debugDetail});
}

/// Writing to the public `Download` folder failed. The private copy is intact,
/// so this is reported as a warning rather than as a lost attachment.
class PublicStorageFailure extends Failure {
  const PublicStorageFailure(super.message, {super.debugDetail});
}

class PermissionFailure extends Failure {
  const PermissionFailure(
    super.message, {
    super.debugDetail,
    this.permanentlyDenied = false,
  });

  final bool permanentlyDenied;

  @override
  List<Object?> get props => [...super.props, permanentlyDenied];
}

/// Device-level authentication (fingerprint, face, PIN, pattern or password)
/// did not succeed.
class BiometricFailure extends Failure {
  const BiometricFailure(
    super.message, {
    super.debugDetail,
    this.reason = BiometricFailureReason.failed,
  });

  final BiometricFailureReason reason;

  @override
  List<Object?> get props => [...super.props, reason];
}

enum BiometricFailureReason {
  /// The user cancelled the system prompt.
  cancelled,

  /// Hardware is missing or the platform cannot authenticate at all.
  unavailable,

  /// No fingerprint/face enrolled and no device lock configured.
  notEnrolled,

  /// Too many attempts.
  lockedOut,

  /// Presented credentials did not match.
  failed,
}

class ExportFailure extends Failure {
  const ExportFailure(super.message, {super.debugDetail});
}

class UnexpectedFailure extends Failure {
  const UnexpectedFailure([
    super.message = 'Something went wrong. Please try again.',
    String? debugDetail,
  ]) : super(debugDetail: debugDetail);
}
