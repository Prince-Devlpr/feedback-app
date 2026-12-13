import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/errors/failures.dart';
import '../../../domain/entities/device_owner.dart';
import '../../../domain/repositories/auth_repository.dart';

// ---------------------------------------------------------------------------
// Events
// ---------------------------------------------------------------------------

sealed class AuthEvent extends Equatable {
  const AuthEvent();

  @override
  List<Object?> get props => const [];
}

/// Starts listening to the identity provider. Dispatched once, at startup.
class AuthSubscriptionRequested extends AuthEvent {
  const AuthSubscriptionRequested();
}

class AuthGoogleSignInRequested extends AuthEvent {
  const AuthGoogleSignInRequested();
}

class AuthSignOutRequested extends AuthEvent {
  const AuthSignOutRequested();
}

/// Clears a failure after it has been shown, so the same message cannot be
/// re-displayed by a later rebuild.
class AuthFailureCleared extends AuthEvent {
  const AuthFailureCleared();
}

class _AuthOwnerChanged extends AuthEvent {
  const _AuthOwnerChanged(this.owner);

  final DeviceOwner? owner;

  @override
  List<Object?> get props => [owner];
}

// ---------------------------------------------------------------------------
// State
// ---------------------------------------------------------------------------

enum AuthStatus {
  /// Before the first answer from the identity provider. The router shows a
  /// splash rather than briefly flashing the login screen.
  unknown,
  authenticated,
  unauthenticated,
}

class AuthState extends Equatable {
  const AuthState({
    this.status = AuthStatus.unknown,
    this.owner,
    this.isSubmitting = false,
    this.failure,
  });

  final AuthStatus status;
  final DeviceOwner? owner;

  /// True while a sign-in or sign-out is in flight.
  final bool isSubmitting;

  final Failure? failure;

  bool get isAuthenticated =>
      status == AuthStatus.authenticated && owner != null;

  bool get isResolved => status != AuthStatus.unknown;

  AuthState copyWith({
    AuthStatus? status,
    DeviceOwner? owner,
    bool clearOwner = false,
    bool? isSubmitting,
    Failure? failure,
    bool clearFailure = false,
  }) {
    return AuthState(
      status: status ?? this.status,
      owner: clearOwner ? null : (owner ?? this.owner),
      isSubmitting: isSubmitting ?? this.isSubmitting,
      failure: clearFailure ? null : (failure ?? this.failure),
    );
  }

  @override
  List<Object?> get props => [status, owner, isSubmitting, failure];
}

// ---------------------------------------------------------------------------
// Bloc
// ---------------------------------------------------------------------------

/// Owns the device owner's session.
///
/// The authoritative source is the repository's `authStateChanges()` stream,
/// not the outcome of the sign-in call: a session revoked from elsewhere, or
/// an account disabled in the Firebase console, reaches the app through the
/// stream and signs the owner out.
class AuthBloc extends Bloc<AuthEvent, AuthState> {
  AuthBloc({required AuthRepository authRepository})
    : _authRepository = authRepository,
      super(const AuthState()) {
    on<AuthSubscriptionRequested>(_onSubscriptionRequested);
    on<AuthGoogleSignInRequested>(_onGoogleSignInRequested);
    on<AuthSignOutRequested>(_onSignOutRequested);
    on<AuthFailureCleared>(
      (event, emit) => emit(state.copyWith(clearFailure: true)),
    );
    on<_AuthOwnerChanged>(_onOwnerChanged);
  }

  final AuthRepository _authRepository;
  StreamSubscription<DeviceOwner?>? _subscription;

  Future<void> _onSubscriptionRequested(
    AuthSubscriptionRequested event,
    Emitter<AuthState> emit,
  ) async {
    await _subscription?.cancel();
    _subscription = _authRepository.authStateChanges().listen(
      (owner) => add(_AuthOwnerChanged(owner)),
      onError: (Object _) => add(const _AuthOwnerChanged(null)),
    );
  }

  void _onOwnerChanged(_AuthOwnerChanged event, Emitter<AuthState> emit) {
    final owner = event.owner;
    emit(
      AuthState(
        status: owner == null
            ? AuthStatus.unauthenticated
            : AuthStatus.authenticated,
        owner: owner,
        // A failure from a previous attempt is irrelevant once the session
        // resolves, and keeping it would show a stale error after a success.
        failure: null,
      ),
    );
  }

  Future<void> _onGoogleSignInRequested(
    AuthGoogleSignInRequested event,
    Emitter<AuthState> emit,
  ) async {
    if (state.isSubmitting) return;
    emit(state.copyWith(isSubmitting: true, clearFailure: true));

    final result = await _authRepository.signInWithGoogle();
    result.fold(
      (owner) {
        // The stream delivers the authenticated state; this only stops the
        // spinner, so there is one source of truth for the session.
        emit(state.copyWith(isSubmitting: false));
      },
      (failure) => emit(
        state.copyWith(
          isSubmitting: false,
          status: AuthStatus.unauthenticated,
          clearOwner: true,
          failure: failure,
        ),
      ),
    );
  }

  Future<void> _onSignOutRequested(
    AuthSignOutRequested event,
    Emitter<AuthState> emit,
  ) async {
    if (state.isSubmitting) return;
    emit(state.copyWith(isSubmitting: true, clearFailure: true));

    final result = await _authRepository.signOut();
    result.fold(
      (_) => emit(const AuthState(status: AuthStatus.unauthenticated)),
      (failure) => emit(state.copyWith(isSubmitting: false, failure: failure)),
    );
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}
