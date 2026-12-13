import 'package:feedback_app/app/configuration/app_config.dart';
import 'package:feedback_app/core/helpers/validators.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('name', () {
    test('accepts ordinary and accented names', () {
      for (final value in [
        'Jordan Mensah',
        "O'Brien",
        'Anne-Marie',
        'Dr. Ama Serwaa',
        'José Álvarez',
        'Nguyễn Thị Minh',
      ]) {
        expect(Validators.name(value), isNull, reason: value);
      }
    });

    test('rejects empty or whitespace-only input', () {
      expect(Validators.name(null), isNotNull);
      expect(Validators.name(''), isNotNull);
      expect(Validators.name('   '), isNotNull);
    });

    test('rejects digits and symbols that do not belong in a name', () {
      for (final value in ['Jordan 123', 'user@example.com', '<script>']) {
        expect(Validators.name(value), isNotNull, reason: value);
      }
    });

    test('returns a message a person can act on', () {
      expect(Validators.name(''), contains('name'));
    });
  });

  group('email', () {
    test('accepts valid addresses', () {
      for (final value in [
        'jordan@example.com',
        'first.last+tag@sub.example.co.uk',
        'a_b-c@example.io',
      ]) {
        expect(Validators.email(value), isNull, reason: value);
      }
    });

    test('rejects malformed addresses', () {
      for (final value in [
        '',
        'jordan',
        'jordan@',
        '@example.com',
        'jordan@example',
        'jordan example@test.com',
        'jordan@@example.com',
      ]) {
        expect(Validators.email(value), isNotNull, reason: value);
      }
    });

    test('ignores surrounding whitespace', () {
      expect(Validators.email('  jordan@example.com  '), isNull);
    });
  });

  group('contactNumber', () {
    test('accepts valid Indian mobile number formats', () {
      for (final value in [
        '+91 98765 43210',
        '+919876543210',
        '+91-98765-43210',
        '+91 (987) 654-3210',
        '9876543210',
        '98765 43210',
        '6123456789',
        '7123456789',
        '8123456789',
        '9198765432',
        '09876543210',
        '919876543210',
      ]) {
        expect(Validators.contactNumber(value), isNull, reason: value);
      }
    });

    test('rejects non-Indian country codes', () {
      for (final value in ['+233 20 123 4567', '+44 7700 900123', '+1 415 555 0100']) {
        expect(Validators.contactNumber(value), isNotNull, reason: value);
      }
    });

    test('rejects Indian numbers not starting with 6-9 or wrong digit count', () {
      for (final value in [
        '5123456789',
        '1234567890',
        '+91 5123456789',
        '05123456789',
        '98765',
        '+91',
        '9876543210123',
      ]) {
        expect(Validators.contactNumber(value), isNotNull, reason: value);
      }
    });

    test('rejects letters and misplaced plus signs', () {
      expect(Validators.contactNumber('call me'), isNotNull);
      expect(Validators.contactNumber('98+76543210'), isNotNull);
      expect(Validators.contactNumber('++919876543210'), isNotNull);
    });

    test('rejects empty input', () {
      expect(Validators.contactNumber(''), isNotNull);
      expect(Validators.contactNumber(null), isNotNull);
    });
  });

  group('description', () {
    test('accepts a description at or above the minimum length', () {
      final value = 'x' * AppConfig.minDescriptionLength;
      expect(Validators.description(value), isNull);
    });

    test('rejects an empty description', () {
      expect(Validators.description(''), isNotNull);
      expect(Validators.description(null), isNotNull);
    });

    test('says how many more characters are needed', () {
      final short = 'x' * (AppConfig.minDescriptionLength - 5);
      final message = Validators.description(short);
      expect(message, isNotNull);
      expect(message, contains('5'));
    });

    test('rejects a description over the maximum length', () {
      final tooLong = 'x' * (AppConfig.maxDescriptionLength + 1);
      expect(Validators.description(tooLong), isNotNull);
    });

    test('measures the trimmed value, so spaces cannot pad it out', () {
      final padded = '${' ' * 100}short';
      expect(Validators.description(padded), isNotNull);
    });
  });
}
