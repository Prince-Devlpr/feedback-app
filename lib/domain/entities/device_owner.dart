import 'package:equatable/equatable.dart';

/// The authenticated person operating the app and collecting feedback.
///
/// Not to be confused with a [SubmitterDetails] — the owner signs in with
/// Google, the submitter never authenticates.
class DeviceOwner extends Equatable {
  const DeviceOwner({
    required this.uid,
    required this.email,
    this.displayName,
    this.photoUrl,
  });

  final String uid;
  final String email;
  final String? displayName;
  final String? photoUrl;

  /// Label used for the CSV `Device Owner` column.
  String get csvLabel {
    final name = displayName?.trim();
    if (name == null || name.isEmpty) return email;
    return '$name <$email>';
  }

  String get initials {
    final source = (displayName?.trim().isNotEmpty ?? false)
        ? displayName!.trim()
        : email;
    final parts = source
        .split(RegExp(r'[\s.@_\-]+'))
        .where((p) => p.isNotEmpty);
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) + parts.elementAt(1).substring(0, 1))
        .toUpperCase();
  }

  @override
  List<Object?> get props => [uid, email, displayName, photoUrl];
}
