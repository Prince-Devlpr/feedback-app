import 'package:equatable/equatable.dart';

/// Details of the person whose feedback is being collected.
///
/// The submitter is never authenticated — these values are typed in by the
/// device owner on their behalf.
class SubmitterDetails extends Equatable {
  const SubmitterDetails({
    required this.name,
    required this.email,
    required this.contact,
  });

  final String name;
  final String email;
  final String contact;

  SubmitterDetails trimmed() => SubmitterDetails(
    name: name.trim(),
    email: email.trim(),
    contact: contact.trim(),
  );

  /// Multi-line label used for the CSV `User Details` column.
  String get csvLabel => 'Name: $name\nEmail: $email\nContact: $contact';

  @override
  List<Object?> get props => [name, email, contact];
}
