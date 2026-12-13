import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:feedback_app/core/errors/failures.dart';
import 'package:feedback_app/core/utils/result.dart';
import 'package:feedback_app/domain/entities/device_owner.dart';
import 'package:feedback_app/features/authentication/bloc/auth_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/test_doubles.dart';

void main() {
  late MockAuthRepository repository;
  late StreamController<DeviceOwner?> ownerStream;

  setUp(() {
    repository = MockAuthRepository();
    ownerStream = StreamController<DeviceOwner?>.broadcast();
    when(repository.authStateChanges).thenAnswer((_) => ownerStream.stream);
    when(() => repository.currentOwner).thenReturn(null);
  });

  tearDown(() => ownerStream.close());

  group('subscription', () {
    blocTest<AuthBloc, AuthState>(
      'starts unknown, so the router can wait instead of flashing the login '
      'screen',
      build: () => AuthBloc(authRepository: repository),
      verify: (bloc) {
        expect(bloc.state.status, AuthStatus.unknown);
        expect(bloc.state.isResolved, isFalse);
      },
    );

    blocTest<AuthBloc, AuthState>(
      'resolves to unauthenticated when the stream reports nobody',
      build: () => AuthBloc(authRepository: repository),
      act: (bloc) async {
        bloc.add(const AuthSubscriptionRequested());
        await Future<void>.delayed(Duration.zero);
        ownerStream.add(null);
      },
      wait: const Duration(milliseconds: 20),
      verify: (bloc) {
        expect(bloc.state.status, AuthStatus.unauthenticated);
        expect(bloc.state.owner, isNull);
      },
    );

    blocTest<AuthBloc, AuthState>(
      'resolves to authenticated when the stream reports an owner',
      build: () => AuthBloc(authRepository: repository),
      act: (bloc) async {
        bloc.add(const AuthSubscriptionRequested());
        await Future<void>.delayed(Duration.zero);
        ownerStream.add(testOwner);
      },
      wait: const Duration(milliseconds: 20),
      verify: (bloc) {
        expect(bloc.state.isAuthenticated, isTrue);
        expect(bloc.state.owner?.email, testOwner.email);
      },
    );

    blocTest<AuthBloc, AuthState>(
      'follows the repository back to unauthenticated when the session ends '
      'elsewhere',
      build: () => AuthBloc(authRepository: repository),
      act: (bloc) async {
        bloc.add(const AuthSubscriptionRequested());
        await Future<void>.delayed(Duration.zero);
        ownerStream.add(testOwner);
        await Future<void>.delayed(Duration.zero);
        // Revoked token, password change, account removed: the stream is the
        // single source of truth, not a stored flag.
        ownerStream.add(null);
      },
      wait: const Duration(milliseconds: 20),
      verify: (bloc) {
        expect(bloc.state.status, AuthStatus.unauthenticated);
        expect(bloc.state.owner, isNull);
      },
    );
  });

  group('sign in', () {
    blocTest<AuthBloc, AuthState>(
      'shows and then clears the busy state',
      build: () {
        when(repository.signInWithGoogle).thenAnswer((_) async {
          return const Result.success(testOwner);
        });
        return AuthBloc(authRepository: repository);
      },
      act: (bloc) => bloc.add(const AuthGoogleSignInRequested()),
      verify: (bloc) {
        expect(bloc.state.isSubmitting, isFalse);
        verify(repository.signInWithGoogle).called(1);
      },
    );

    blocTest<AuthBloc, AuthState>(
      'does not declare itself authenticated on its own',
      build: () {
        when(repository.signInWithGoogle).thenAnswer((_) async {
          return const Result.success(testOwner);
        });
        return AuthBloc(authRepository: repository);
      },
      act: (bloc) => bloc.add(const AuthGoogleSignInRequested()),
      verify: (bloc) {
        // Only the repository's auth stream may flip the status, so a stale
        // success cannot leave the app believing it is signed in.
        expect(bloc.state.status, AuthStatus.unknown);
      },
    );

    blocTest<AuthBloc, AuthState>(
      'surfaces a failure the login screen can show',
      build: () {
        when(repository.signInWithGoogle).thenAnswer((_) async {
          return const Result.failure(
            AuthFailure('Google sign-in did not complete.'),
          );
        });
        return AuthBloc(authRepository: repository);
      },
      act: (bloc) => bloc.add(const AuthGoogleSignInRequested()),
      verify: (bloc) {
        expect(bloc.state.failure, isA<AuthFailure>());
        expect(bloc.state.isSubmitting, isFalse);
      },
    );

    blocTest<AuthBloc, AuthState>(
      'marks a cancellation as such, so the screen can stay quiet',
      build: () {
        when(repository.signInWithGoogle).thenAnswer((_) async {
          return const Result.failure(
            AuthFailure('Cancelled.', isCancellation: true),
          );
        });
        return AuthBloc(authRepository: repository);
      },
      act: (bloc) => bloc.add(const AuthGoogleSignInRequested()),
      verify: (bloc) {
        final failure = bloc.state.failure! as AuthFailure;
        expect(failure.isCancellation, isTrue);
      },
    );

    blocTest<AuthBloc, AuthState>(
      'clears a failure when asked',
      build: () {
        when(repository.signInWithGoogle).thenAnswer((_) async {
          return const Result.failure(AuthFailure('nope'));
        });
        return AuthBloc(authRepository: repository);
      },
      act: (bloc) => bloc
        ..add(const AuthGoogleSignInRequested())
        ..add(const AuthFailureCleared()),
      verify: (bloc) => expect(bloc.state.failure, isNull),
    );
  });

  group('sign out', () {
    blocTest<AuthBloc, AuthState>(
      'asks the repository to end the session',
      build: () {
        when(
          repository.signOut,
        ).thenAnswer((_) async => const Result.success(null));
        return AuthBloc(authRepository: repository);
      },
      act: (bloc) => bloc.add(const AuthSignOutRequested()),
      verify: (bloc) {
        verify(repository.signOut).called(1);
        expect(bloc.state.isSubmitting, isFalse);
      },
    );

    blocTest<AuthBloc, AuthState>(
      'reports a sign-out that did not work',
      build: () {
        when(repository.signOut).thenAnswer(
          (_) async => const Result.failure(AuthFailure('could not sign out')),
        );
        return AuthBloc(authRepository: repository);
      },
      act: (bloc) => bloc.add(const AuthSignOutRequested()),
      verify: (bloc) => expect(bloc.state.failure, isA<AuthFailure>()),
    );
  });

  group('close', () {
    test(
      'cancels the subscription, so no state is emitted afterwards',
      () async {
        final bloc = AuthBloc(authRepository: repository);
        bloc.add(const AuthSubscriptionRequested());
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await bloc.close();

        // Would throw "Cannot emit new states after calling close" if the
        // subscription were still live.
        ownerStream.add(testOwner);
        await Future<void>.delayed(const Duration(milliseconds: 10));
        expect(bloc.isClosed, isTrue);
      },
    );
  });
}
