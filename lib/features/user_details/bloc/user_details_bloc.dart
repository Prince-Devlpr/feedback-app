import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/helpers/validators.dart';
import '../../../domain/entities/submitter_details.dart';

// ---------------------------------------------------------------------------
// Events
// ---------------------------------------------------------------------------

sealed class UserDetailsEvent extends Equatable {
  const UserDetailsEvent();

  @override
  List<Object?> get props => const [];
}

class UserDetailsNameChanged extends UserDetailsEvent {
  const UserDetailsNameChanged(this.value);

  final String value;

  @override
  List<Object?> get props => [value];
}

class UserDetailsEmailChanged extends UserDetailsEvent {
  const UserDetailsEmailChanged(this.value);

  final String value;

  @override
  List<Object?> get props => [value];
}

class UserDetailsContactChanged extends UserDetailsEvent {
  const UserDetailsContactChanged(this.value);

  final String value;

  @override
  List<Object?> get props => [value];
}

/// Marks a field as touched when focus leaves it, which is what turns on
/// inline validation for that field.
class UserDetailsFieldBlurred extends UserDetailsEvent {
  const UserDetailsFieldBlurred(this.field);

  final UserDetailsField field;

  @override
  List<Object?> get props => [field];
}

/// Attempts to continue to the next screen.
class UserDetailsSubmitted extends UserDetailsEvent {
  const UserDetailsSubmitted();
}

/// Loads an existing draft back into the form, used when the owner steps back.
class UserDetailsRestored extends UserDetailsEvent {
  const UserDetailsRestored(this.submitter);

  final SubmitterDetails submitter;

  @override
  List<Object?> get props => [submitter];
}

class UserDetailsCleared extends UserDetailsEvent {
  const UserDetailsCleared();
}

enum UserDetailsField { name, email, contact }

// ---------------------------------------------------------------------------
// State
// ---------------------------------------------------------------------------

class UserDetailsState extends Equatable {
  const UserDetailsState({
    this.name = '',
    this.email = '',
    this.contact = '',
    this.touched = const {},
    this.submissionAttempted = false,
    this.accepted = false,
  });

  final String name;
  final String email;
  final String contact;

  final Set<UserDetailsField> touched;

  /// Set once Continue has been pressed; from then on every field shows its
  /// error, not just the ones that were visited.
  final bool submissionAttempted;

  /// True for exactly one state emission after a valid submit, which the page
  /// listens for to navigate. It is not a "form is valid" flag.
  final bool accepted;

  String? get nameError => Validators.name(name);
  String? get emailError => Validators.email(email);
  String? get contactError => Validators.contactNumber(contact);

  bool get isValid =>
      nameError == null && emailError == null && contactError == null;

  /// The error to render for [field], or null while it should stay quiet.
  String? visibleError(UserDetailsField field) {
    final shouldShow = submissionAttempted || touched.contains(field);
    if (!shouldShow) return null;
    return switch (field) {
      UserDetailsField.name => nameError,
      UserDetailsField.email => emailError,
      UserDetailsField.contact => contactError,
    };
  }

  SubmitterDetails get submitter =>
      SubmitterDetails(name: name, email: email, contact: contact).trimmed();

  UserDetailsState copyWith({
    String? name,
    String? email,
    String? contact,
    Set<UserDetailsField>? touched,
    bool? submissionAttempted,
    bool? accepted,
  }) {
    return UserDetailsState(
      name: name ?? this.name,
      email: email ?? this.email,
      contact: contact ?? this.contact,
      touched: touched ?? this.touched,
      submissionAttempted: submissionAttempted ?? this.submissionAttempted,
      accepted: accepted ?? false,
    );
  }

  @override
  List<Object?> get props => [
    name,
    email,
    contact,
    touched,
    submissionAttempted,
    accepted,
  ];
}

// ---------------------------------------------------------------------------
// Bloc
// ---------------------------------------------------------------------------

/// Holds the submitter form.
///
/// Every keystroke goes through an event, so the field values, the validation
/// results and the enabled state of the Continue button all come from this
/// BLoC. The widgets hold no form state of their own.
class UserDetailsBloc extends Bloc<UserDetailsEvent, UserDetailsState> {
  UserDetailsBloc() : super(const UserDetailsState()) {
    on<UserDetailsNameChanged>(
      (event, emit) => emit(state.copyWith(name: event.value)),
    );
    on<UserDetailsEmailChanged>(
      (event, emit) => emit(state.copyWith(email: event.value)),
    );
    on<UserDetailsContactChanged>(
      (event, emit) => emit(state.copyWith(contact: event.value)),
    );
    on<UserDetailsFieldBlurred>(
      (event, emit) =>
          emit(state.copyWith(touched: {...state.touched, event.field})),
    );
    on<UserDetailsSubmitted>((event, emit) {
      emit(state.copyWith(submissionAttempted: true, accepted: state.isValid));
    });
    on<UserDetailsRestored>((event, emit) {
      emit(
        UserDetailsState(
          name: event.submitter.name,
          email: event.submitter.email,
          contact: event.submitter.contact,
        ),
      );
    });
    on<UserDetailsCleared>((event, emit) => emit(const UserDetailsState()));
  }
}
