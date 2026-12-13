import '../../app/configuration/app_config.dart';

/// Pure input validation helpers. Returning `null` means "valid".
///
/// These are deliberately free of Flutter imports so that they can be unit
/// tested directly and reused by both the BLoCs and the form fields.
class Validators {
  const Validators._();

  // Deliberately conservative: one `@`, a dot-separated domain, no spaces.
  static final RegExp _email = RegExp(
    r'^[A-Za-z0-9._%+\-]+@[A-Za-z0-9\-]+(\.[A-Za-z0-9\-]+)*\.[A-Za-z]{2,}$',
  );

  static final RegExp _nameAllowed = RegExp(
    r"^[\p{L}\p{M} '\-.]+$",
    unicode: true,
  );

  static String? name(String? input) {
    final value = (input ?? '').trim();
    if (value.isEmpty) return 'Please enter the full name.';
    if (value.length < 2) return 'Name is too short.';
    if (value.length > 120) return 'Name must be 120 characters or fewer.';
    if (!_nameAllowed.hasMatch(value)) {
      return 'Use letters, spaces, hyphens and apostrophes only.';
    }
    return null;
  }

  static String? email(String? input) {
    final value = (input ?? '').trim();
    if (value.isEmpty) return 'Please enter an email address.';
    if (value.length > 254) return 'Email address is too long.';
    if (!_email.hasMatch(value)) return 'Enter a valid email address.';
    return null;
  }

  static final RegExp _indianMobile = RegExp(r'^[6-9]\d{9}$');

  /// Accepts Indian mobile numbers: 10 digits starting with 6–9, optionally
  /// prefixed with `+91`, `91`, or a leading `0`, while tolerating spaces,
  /// dashes, and brackets as typed.
  static String? contactNumber(String? input) {
    final value = (input ?? '').trim();
    if (value.isEmpty) return 'Please enter a contact number.';
    if (!RegExp(r'^\+?[\d\s()\-]+$').hasMatch(value)) {
      return 'Use digits, spaces, - and an optional +91 prefix only.';
    }

    final digits = value.replaceAll(RegExp(r'\D'), '');
    final String national;
    if (value.startsWith('+')) {
      if (!digits.startsWith('91')) {
        return 'Enter an Indian mobile number (+91 or 10 digits).';
      }
      if (digits.length != 12) {
        return 'Enter a valid 10-digit Indian mobile number (starts with 6–9).';
      }
      national = digits.substring(2);
    } else if (digits.length == 10) {
      national = digits;
    } else if (digits.length == 11 && digits.startsWith('0')) {
      national = digits.substring(1);
    } else if (digits.length == 12 && digits.startsWith('91')) {
      national = digits.substring(2);
    } else {
      return 'Enter a valid 10-digit Indian mobile number (starts with 6–9).';
    }

    if (!_indianMobile.hasMatch(national)) {
      return 'Enter a valid 10-digit Indian mobile number (starts with 6–9).';
    }
    return null;
  }

  static String? description(String? input) {
    final value = (input ?? '').trim();
    if (value.isEmpty) return 'Please describe the issue.';
    if (value.length < AppConfig.minDescriptionLength) {
      final missing = AppConfig.minDescriptionLength - value.length;
      return 'Add $missing more character${missing == 1 ? '' : 's'} '
          '(at least ${AppConfig.minDescriptionLength}).';
    }
    if (value.length > AppConfig.maxDescriptionLength) {
      return 'Description must be ${AppConfig.maxDescriptionLength} '
          'characters or fewer.';
    }
    return null;
  }
}
