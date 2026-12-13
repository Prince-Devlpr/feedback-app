import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../app/configuration/app_config.dart';
import '../../core/errors/failures.dart';
import '../../core/services/app_logger.dart';
import '../../core/services/secure_store_service.dart';
import '../../core/utils/result.dart';
import '../../domain/entities/device_owner.dart';
import '../../domain/repositories/auth_repository.dart';

/// Google Sign-In on top of Firebase Authentication.
///
/// The ID token from Google is exchanged for a Firebase credential — the app
/// never sees or stores a Google password, and there is no local password
/// store of any kind. Session state comes from `authStateChanges()`, so a
/// revoked or expired session signs the owner out instead of leaving a stale
/// "logged in" flag behind.
class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository({
    required FirebaseAuth firebaseAuth,
    required GoogleSignIn googleSignIn,
    required SecureStoreService secureStore,
    required AppLogger logger,
  }) : _firebaseAuth = firebaseAuth,
       _googleSignIn = googleSignIn,
       _secureStore = secureStore,
       _logger = logger;

  final FirebaseAuth _firebaseAuth;
  final GoogleSignIn _googleSignIn;
  final SecureStoreService _secureStore;
  final AppLogger _logger;

  bool _initialised = false;

  @override
  Future<Result<void>> initialize() async {
    if (_initialised) return const Result.success(null);
    if (!AppConfig.hasGoogleServerClientId) {
      // Android's Credential Manager only returns a Google ID token when a
      // server client id is supplied, and without an ID token there is no
      // Firebase credential to sign in with. Failing loudly here beats a
      // sign-in button that silently never works.
      return const Result.failure(
        ConfigurationFailure(
          'Google Sign-In is not configured for this build. See README.md: '
          'the app must be run with --dart-define=GOOGLE_SERVER_CLIENT_ID.',
        ),
      );
    }
    try {
      await _googleSignIn.initialize(
        serverClientId: AppConfig.googleServerClientId,
        clientId: AppConfig.googleIosClientId.isEmpty
            ? null
            : AppConfig.googleIosClientId,
      );
      _initialised = true;
      return const Result.success(null);
    } on GoogleSignInException catch (error) {
      _logger.error('Google Sign-In initialisation failed: ${error.code.name}');
      return Result.failure(_mapGoogleException(error));
    } on Object catch (error, stackTrace) {
      _logger.error(
        'Google Sign-In initialisation failed',
        error: error,
        stackTrace: stackTrace,
      );
      return const Result.failure(
        AuthFailure('Sign-in is unavailable right now. Please try again.'),
      );
    }
  }

  @override
  Stream<DeviceOwner?> authStateChanges() {
    return _firebaseAuth.authStateChanges().asyncMap((user) async {
      final owner = _toOwner(user);
      if (owner == null) {
        await _secureStore.clearOwner();
      } else {
        await _secureStore.cacheOwner(
          uid: owner.uid,
          email: owner.email,
          displayName: owner.displayName,
        );
      }
      return owner;
    });
  }

  @override
  DeviceOwner? get currentOwner => _toOwner(_firebaseAuth.currentUser);

  @override
  Future<Result<DeviceOwner>> signInWithGoogle() async {
    final ready = await initialize();
    if (ready.isFailure) return Result.failure(ready.failureOrNull!);

    try {
      if (!_googleSignIn.supportsAuthenticate()) {
        return const Result.failure(
          ConfigurationFailure(
            'Google Sign-In is not supported on this platform build.',
          ),
        );
      }

      final account = await _googleSignIn.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        _logger.error('Google returned no ID token; check serverClientId.');
        return const Result.failure(
          ConfigurationFailure(
            'Google did not return the token Firebase needs. Check the OAuth '
            'client configuration (SHA-1 fingerprint and server client id).',
          ),
        );
      }

      final credential = GoogleAuthProvider.credential(idToken: idToken);
      final result = await _firebaseAuth.signInWithCredential(credential);
      final owner = _toOwner(result.user);
      if (owner == null) {
        return const Result.failure(
          AuthFailure('Sign-in did not complete. Please try again.'),
        );
      }

      await _secureStore.cacheOwner(
        uid: owner.uid,
        email: owner.email,
        displayName: owner.displayName,
      );
      // Identity only, never the token.
      _logger.info('Device owner signed in: ${owner.email}');
      return Result.success(owner);
    } on GoogleSignInException catch (error) {
      _logger.warning('Google Sign-In rejected: ${error.code.name}');
      return Result.failure(_mapGoogleException(error));
    } on FirebaseAuthException catch (error) {
      _logger.warning('Firebase rejected the credential: ${error.code}');
      return Result.failure(_mapFirebaseException(error));
    } on Object catch (error, stackTrace) {
      _logger.error('Sign-in failed', error: error, stackTrace: stackTrace);
      return const Result.failure(
        AuthFailure('Sign-in failed. Please try again.'),
      );
    }
  }

  @override
  Future<Result<void>> signOut() async {
    try {
      // Google first, then Firebase: if the Google call throws, the Firebase
      // session is still cleared below rather than being left open.
      try {
        await _googleSignIn.signOut();
      } on Object catch (error) {
        _logger.warning('Google sign-out reported: $error');
      }
      await _firebaseAuth.signOut();
      await _secureStore.clearOwner();
      return const Result.success(null);
    } on Object catch (error, stackTrace) {
      _logger.error('Sign-out failed', error: error, stackTrace: stackTrace);
      return const Result.failure(
        AuthFailure('Could not sign out. Please try again.'),
      );
    }
  }

  @override
  Future<Result<DeviceOwner>> requireFreshOwner() async {
    final user = _firebaseAuth.currentUser;
    if (user == null) return const Result.failure(UnauthorizedFailure());
    try {
      // Forces a token refresh against Firebase; a disabled account or a
      // revoked session throws here instead of quietly passing the check.
      await user.getIdToken(true);
      await user.reload();
      final owner = _toOwner(_firebaseAuth.currentUser);
      if (owner == null) return const Result.failure(UnauthorizedFailure());
      return Result.success(owner);
    } on FirebaseAuthException catch (error) {
      _logger.warning('Session revalidation failed: ${error.code}');
      return const Result.failure(
        UnauthorizedFailure(
          'Your session has expired. Sign in again to continue.',
        ),
      );
    } on Object catch (error) {
      // Offline token refresh failures must not lock the owner out of their
      // own local data, so the cached Firebase user is accepted here.
      _logger.warning('Could not refresh the session token: $error');
      final owner = _toOwner(_firebaseAuth.currentUser);
      if (owner == null) return const Result.failure(UnauthorizedFailure());
      return Result.success(owner);
    }
  }

  DeviceOwner? _toOwner(User? user) {
    if (user == null) return null;
    final email = user.email;
    if (email == null || email.isEmpty) {
      // Google accounts always carry an e-mail; if one is missing the session
      // is not something this app can attribute reports to.
      _logger.warning('Signed-in user has no email address.');
      return null;
    }
    return DeviceOwner(
      uid: user.uid,
      email: email,
      displayName: user.displayName,
      photoUrl: user.photoURL,
    );
  }

  AuthFailure _mapGoogleException(GoogleSignInException error) {
    return switch (error.code) {
      GoogleSignInExceptionCode.canceled => const AuthFailure(
        'Sign-in cancelled.',
        isCancellation: true,
      ),
      GoogleSignInExceptionCode.interrupted => const AuthFailure(
        'Sign-in was interrupted. Please try again.',
      ),
      GoogleSignInExceptionCode.clientConfigurationError ||
      GoogleSignInExceptionCode.providerConfigurationError => const AuthFailure(
        'Google Sign-In is not configured correctly for this build. Check the '
        'Firebase project, the SHA-1 fingerprint and the OAuth client ids.',
      ),
      GoogleSignInExceptionCode.uiUnavailable => const AuthFailure(
        'The Google sign-in screen could not be shown. Please try again.',
      ),
      GoogleSignInExceptionCode.userMismatch => const AuthFailure(
        'That is a different Google account than the one expected.',
      ),
      GoogleSignInExceptionCode.unknownError => const AuthFailure(
        'Google sign-in failed. Please try again.',
      ),
    };
  }

  AuthFailure _mapFirebaseException(FirebaseAuthException error) {
    return switch (error.code) {
      'network-request-failed' => const AuthFailure(
        'No internet connection. Connect and try signing in again.',
      ),
      'user-disabled' => const AuthFailure('This account has been disabled.'),
      'account-exists-with-different-credential' ||
      'credential-already-in-use' => const AuthFailure(
        'That email is already linked to a different sign-in method.',
      ),
      'invalid-credential' => const AuthFailure(
        'Google returned a credential Firebase would not accept. Please try '
        'again.',
      ),
      'operation-not-allowed' => const AuthFailure(
        'Google sign-in is not enabled for this Firebase project.',
      ),
      'too-many-requests' => const AuthFailure(
        'Too many attempts. Please wait a moment and try again.',
      ),
      _ => const AuthFailure('Sign-in failed. Please try again.'),
    };
  }
}
