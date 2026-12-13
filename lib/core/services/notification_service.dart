import 'package:flutter/material.dart';

import '../widgets/app_snack_bar.dart';

enum NotificationKind { success, error, warning, info }

/// The single place snack bars are shown from.
///
/// Centralised for three reasons:
///
/// * one visual language, so a success and a failure never look alike;
/// * no stacking — a new message replaces the one on screen instead of
///   queueing behind it; and
/// * no duplicates — the same text shown twice in quick succession (a retry
///   loop, two listeners reacting to one state) is dropped.
class NotificationService {
  NotificationService();

  String? _lastMessage;
  DateTime? _lastShownAt;

  /// Messages identical to the previous one inside this window are ignored.
  static const Duration duplicateWindow = Duration(milliseconds: 1200);

  void success(BuildContext context, String message) =>
      _show(context, message, NotificationKind.success);

  void error(BuildContext context, String message) =>
      _show(context, message, NotificationKind.error);

  void warning(BuildContext context, String message) =>
      _show(context, message, NotificationKind.warning);

  void info(BuildContext context, String message) =>
      _show(context, message, NotificationKind.info);

  /// Exposed so a test can assert that the de-duplication window is reset.
  void reset() {
    _lastMessage = null;
    _lastShownAt = null;
  }

  void _show(BuildContext context, String message, NotificationKind kind) {
    if (message.trim().isEmpty) return;

    final now = DateTime.now();
    final last = _lastShownAt;
    if (_lastMessage == message &&
        last != null &&
        now.difference(last) < duplicateWindow) {
      return;
    }
    _lastMessage = message;
    _lastShownAt = now;

    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;

    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        AppSnackBar.build(context: context, message: message, kind: kind),
      );
  }
}
