import '../../core/utils/result.dart';
import '../entities/device_owner.dart';

/// Authentication of the device owner.
///
/// The presentation layer depends on this interface, not on Firebase, so the
/// sign-in mechanism can be swapped or faked in tests without touching a BLoC.
abstract interface class AuthRepository {
  /// Prepares the underlying SDKs. Must complete before [signInWithGoogle].
  Future<Result<void>> initialize();

  /// Emits the current owner, or null when signed out. Driven by the identity
  /// provider rather than by a locally stored flag, so a revoked or expired
  /// session is reflected here.
  Stream<DeviceOwner?> authStateChanges();

  /// The owner right now, or null. Used by guards that cannot await a stream.
  DeviceOwner? get currentOwner;

  Future<Result<DeviceOwner>> signInWithGoogle();

  Future<Result<void>> signOut();

  /// Re-checks the session with the identity provider before a sensitive
  /// operation, so a token that was revoked while the app sat in the
  /// background is caught.
  Future<Result<DeviceOwner>> requireFreshOwner();
}
