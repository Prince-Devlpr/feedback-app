import 'package:feedback_app/core/services/app_logger.dart';
import 'package:flutter_test/flutter_test.dart';

/// Logs are the easiest place to leak the personal data this app collects, so
/// redaction is tested as a security control rather than as formatting.
void main() {
  group('redact', () {
    test('masks the local part of an e-mail address', () {
      final redacted = AppLogger.redact('Saved report for jordan@example.com');
      expect(redacted, contains('j***@example.com'));
      expect(redacted, isNot(contains('jordan@')));
    });

    test('masks every address in one line', () {
      final redacted = AppLogger.redact(
        'owner@example.com exported data for jordan@example.com',
      );
      expect(redacted, isNot(contains('owner@example.com')));
      expect(redacted, isNot(contains('jordan@example.com')));
      expect(redacted, contains('o***@example.com'));
    });

    test('keeps only the last three digits of a phone number', () {
      final redacted = AppLogger.redact('contact +233 20 123 4567');
      expect(redacted, isNot(contains('4567')));
      expect(redacted, contains('***'));
      expect(redacted, isNot(contains('20 123')));
    });

    test('removes token-like values entirely', () {
      final redacted = AppLogger.redact(
        'idToken=eyJhbGciOiJSUzI1NiIsImtpZCI6ImFiYyJ9.payloadpart.signature',
      );
      expect(redacted, contains('<redacted>'));
      expect(redacted, isNot(contains('eyJhbGciOiJSUzI1NiI')));
    });

    test('leaves messages with nothing sensitive untouched', () {
      const message = 'Database opened, schema version 1';
      expect(AppLogger.redact(message), message);
    });

    test('handles null without throwing', () {
      expect(AppLogger.redact(null), 'null');
    });

    test('redacts an exception that happens to carry an address', () {
      final redacted = AppLogger.redact(
        Exception('Could not reach account jordan@example.com'),
      );
      expect(redacted, isNot(contains('jordan@example.com')));
    });
  });

  group('logging methods', () {
    test('do not throw for any level', () {
      final logger = AppLogger();
      expect(() => logger.debug('debug jordan@example.com'), returnsNormally);
      expect(() => logger.info('info'), returnsNormally);
      expect(() => logger.warning('warning'), returnsNormally);
      expect(
        () => logger.error(
          'error',
          error: Exception('jordan@example.com'),
          stackTrace: StackTrace.current,
        ),
        returnsNormally,
      );
    });
  });
}
