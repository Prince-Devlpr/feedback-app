import 'package:flutter/foundation.dart';
import 'package:logger/logger.dart';

/// Application logger.
///
/// Two deliberate properties:
///
/// * In release builds the log level is raised to `warning`, so the verbose
///   trace used while developing never ships.
/// * Every message passes through [redact], which masks e-mail addresses,
///   phone numbers and anything that looks like a bearer/ID token. Personal
///   data and credentials must not reach logcat or the Xcode console.
class AppLogger {
  AppLogger({Logger? logger})
    : _logger =
          logger ??
          Logger(
            level: kReleaseMode ? Level.warning : Level.debug,
            filter: ProductionFilter(),
            printer: PrettyPrinter(
              methodCount: 0,
              errorMethodCount: 6,
              colors: false,
              printEmojis: false,
            ),
          );

  final Logger _logger;

  static final RegExp _emailPattern = RegExp(
    r'[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}',
  );
  static final RegExp _phonePattern = RegExp(
    r'(?<!\w)\+?\d[\d\s().\-]{7,}\d(?!\w)',
  );
  static final RegExp _tokenPattern = RegExp(
    r'(?<=(token|Bearer|idToken|accessToken|password|secret|key)["\x27:= ]{1,4})[A-Za-z0-9._\-]{8,}',
    caseSensitive: false,
  );

  /// Masks personal data and secrets in [input].
  @visibleForTesting
  static String redact(Object? input) {
    var text = input?.toString() ?? 'null';
    text = text.replaceAll(_tokenPattern, '<redacted>');
    text = text.replaceAllMapped(_emailPattern, (match) {
      final value = match.group(0)!;
      final at = value.indexOf('@');
      final first = value.substring(0, 1);
      return '$first***${value.substring(at)}';
    });
    text = text.replaceAllMapped(_phonePattern, (match) {
      final digits = match.group(0)!.replaceAll(RegExp(r'\D'), '');
      final tail = digits.length >= 3
          ? digits.substring(digits.length - 3)
          : '';
      return '***$tail';
    });
    return text;
  }

  void debug(Object? message) => _logger.d(redact(message));

  void info(Object? message) => _logger.i(redact(message));

  void warning(Object? message) => _logger.w(redact(message));

  void error(Object? message, {Object? error, StackTrace? stackTrace}) {
    _logger.e(
      redact(message),
      error: error == null ? null : redact(error),
      stackTrace: kReleaseMode ? null : stackTrace,
    );
  }
}
