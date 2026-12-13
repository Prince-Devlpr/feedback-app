import 'package:bloc_test/bloc_test.dart';
import 'package:feedback_app/features/user_details/bloc/user_details_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_doubles.dart';

void main() {
  group('validation state', () {
    blocTest<UserDetailsBloc, UserDetailsState>(
      'starts empty and invalid',
      build: UserDetailsBloc.new,
      verify: (bloc) {
        expect(bloc.state.isValid, isFalse);
        expect(bloc.state.accepted, isFalse);
      },
    );

    blocTest<UserDetailsBloc, UserDetailsState>(
      'becomes valid once all three fields are acceptable',
      build: UserDetailsBloc.new,
      act: (bloc) => bloc
        ..add(const UserDetailsNameChanged('Jordan Mensah'))
        ..add(const UserDetailsEmailChanged('jordan@example.com'))
        ..add(const UserDetailsContactChanged('+91 98765 43210')),
      verify: (bloc) {
        expect(bloc.state.isValid, isTrue);
        expect(bloc.state.submitter.name, 'Jordan Mensah');
      },
    );

    blocTest<UserDetailsBloc, UserDetailsState>(
      'reports a per-field error for a malformed e-mail',
      build: UserDetailsBloc.new,
      act: (bloc) => bloc.add(const UserDetailsEmailChanged('not-an-email')),
      verify: (bloc) {
        expect(bloc.state.emailError, isNotNull);
        expect(bloc.state.nameError, isNotNull); // still empty
        expect(bloc.state.isValid, isFalse);
      },
    );

    blocTest<UserDetailsBloc, UserDetailsState>(
      'rejects non-Indian contact numbers',
      build: UserDetailsBloc.new,
      act: (bloc) => bloc
        ..add(const UserDetailsNameChanged('Jordan Mensah'))
        ..add(const UserDetailsEmailChanged('jordan@example.com'))
        ..add(const UserDetailsContactChanged('+233 20 123 4567')),
      verify: (bloc) {
        expect(bloc.state.contactError, isNotNull);
        expect(bloc.state.isValid, isFalse);
      },
    );
  });

  group('when an error becomes visible', () {
    blocTest<UserDetailsBloc, UserDetailsState>(
      'stays hidden while a field is untouched, so the form is not hostile',
      build: UserDetailsBloc.new,
      act: (bloc) => bloc.add(const UserDetailsEmailChanged('bad')),
      verify: (bloc) {
        expect(bloc.state.emailError, isNotNull);
        expect(bloc.state.visibleError(UserDetailsField.email), isNull);
      },
    );

    blocTest<UserDetailsBloc, UserDetailsState>(
      'appears after the field loses focus',
      build: UserDetailsBloc.new,
      act: (bloc) => bloc
        ..add(const UserDetailsEmailChanged('bad'))
        ..add(const UserDetailsFieldBlurred(UserDetailsField.email)),
      verify: (bloc) {
        expect(bloc.state.visibleError(UserDetailsField.email), isNotNull);
      },
    );

    blocTest<UserDetailsBloc, UserDetailsState>(
      'appears on every field after a failed submit attempt',
      build: UserDetailsBloc.new,
      act: (bloc) => bloc.add(const UserDetailsSubmitted()),
      verify: (bloc) {
        expect(bloc.state.accepted, isFalse);
        expect(bloc.state.visibleError(UserDetailsField.name), isNotNull);
        expect(bloc.state.visibleError(UserDetailsField.email), isNotNull);
        expect(bloc.state.visibleError(UserDetailsField.contact), isNotNull);
      },
    );
  });

  group('submit', () {
    blocTest<UserDetailsBloc, UserDetailsState>(
      'accepts a complete form exactly once',
      build: UserDetailsBloc.new,
      act: (bloc) => bloc
        ..add(const UserDetailsNameChanged('Jordan Mensah'))
        ..add(const UserDetailsEmailChanged('jordan@example.com'))
        ..add(const UserDetailsContactChanged('+91 98765 43210'))
        ..add(const UserDetailsSubmitted()),
      verify: (bloc) {
        // `accepted` is a one-shot signal the page listens for; it must not
        // stay true, or a later rebuild would navigate again.
        expect(bloc.state.accepted, isTrue);
      },
    );

    blocTest<UserDetailsBloc, UserDetailsState>(
      'clears the accepted flag on the next change',
      build: UserDetailsBloc.new,
      act: (bloc) => bloc
        ..add(const UserDetailsNameChanged('Jordan Mensah'))
        ..add(const UserDetailsEmailChanged('jordan@example.com'))
        ..add(const UserDetailsContactChanged('+91 98765 43210'))
        ..add(const UserDetailsSubmitted())
        ..add(const UserDetailsNameChanged('Jordan Mensah Jr')),
      verify: (bloc) => expect(bloc.state.accepted, isFalse),
    );

    blocTest<UserDetailsBloc, UserDetailsState>(
      'refuses an incomplete form',
      build: UserDetailsBloc.new,
      act: (bloc) => bloc
        ..add(const UserDetailsNameChanged('Jordan Mensah'))
        ..add(const UserDetailsSubmitted()),
      verify: (bloc) {
        // `accepted` is the gate the page listens for, so an incomplete form
        // simply never signals it.
        expect(bloc.state.accepted, isFalse);
        expect(bloc.state.isValid, isFalse);
      },
    );

    blocTest<UserDetailsBloc, UserDetailsState>(
      'trims the details it hands on',
      build: UserDetailsBloc.new,
      act: (bloc) => bloc
        ..add(const UserDetailsNameChanged('  Jordan Mensah  '))
        ..add(const UserDetailsEmailChanged('  jordan@example.com '))
        ..add(const UserDetailsContactChanged(' +91 98765 43210 '))
        ..add(const UserDetailsSubmitted()),
      verify: (bloc) {
        expect(bloc.state.submitter.name, 'Jordan Mensah');
        expect(bloc.state.submitter.email, 'jordan@example.com');
      },
    );
  });

  group('restore and clear', () {
    blocTest<UserDetailsBloc, UserDetailsState>(
      'restores a draft without marking the fields as touched',
      build: UserDetailsBloc.new,
      act: (bloc) => bloc.add(const UserDetailsRestored(testSubmitter)),
      verify: (bloc) {
        expect(bloc.state.isValid, isTrue);
        expect(bloc.state.visibleError(UserDetailsField.name), isNull);
      },
    );

    blocTest<UserDetailsBloc, UserDetailsState>(
      'clears everything, so the next person starts from a blank form',
      build: UserDetailsBloc.new,
      act: (bloc) => bloc
        ..add(const UserDetailsRestored(testSubmitter))
        ..add(const UserDetailsCleared()),
      verify: (bloc) {
        expect(bloc.state.isValid, isFalse);
        expect(bloc.state.submitter.name, isEmpty);
        expect(bloc.state.submitter.email, isEmpty);
        expect(bloc.state.accepted, isFalse);
        expect(bloc.state.visibleError(UserDetailsField.email), isNull);
      },
    );
  });
}
