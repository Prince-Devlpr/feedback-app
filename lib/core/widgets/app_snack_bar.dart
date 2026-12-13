import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_spacing.dart';
import '../services/notification_service.dart';

/// The app's snack bar.
///
/// Built here rather than inline so every notification has the same shape,
/// icon treatment and contrast. Colours are chosen for a readable contrast
/// ratio against their own background in both themes, and the text can wrap to
/// three lines so a real sentence is never clipped to "…".
class AppSnackBar {
  const AppSnackBar._();

  static SnackBar build({
    required BuildContext context,
    required String message,
    required NotificationKind kind,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final style = _styleFor(kind, isDark);

    return SnackBar(
      elevation: 0,
      backgroundColor: Colors.transparent,
      padding: EdgeInsets.zero,
      margin: const EdgeInsets.all(AppSpacing.lg),
      behavior: SnackBarBehavior.floating,
      duration: switch (kind) {
        NotificationKind.error => const Duration(seconds: 6),
        NotificationKind.warning => const Duration(seconds: 5),
        NotificationKind.success => const Duration(seconds: 3),
        NotificationKind.info => const Duration(seconds: 4),
      },
      dismissDirection: DismissDirection.horizontal,
      content: Semantics(
        liveRegion: true,
        container: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: style.background,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: style.border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.4 : 0.08),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.md + 2,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(style.icon, color: style.foreground, size: 20),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    message,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: style.foreground,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static _SnackStyle _styleFor(NotificationKind kind, bool isDark) {
    switch (kind) {
      case NotificationKind.success:
        return _SnackStyle(
          icon: Icons.check_circle_rounded,
          background: isDark
              ? const Color(0xFF123328)
              : const Color(0xFFE8F8F1),
          border: isDark ? const Color(0xFF1F5B47) : const Color(0xFFBCE8D7),
          foreground: isDark ? AppColors.darkAccent : const Color(0xFF0C6B4F),
        );
      case NotificationKind.error:
        return _SnackStyle(
          icon: Icons.error_rounded,
          background: isDark
              ? const Color(0xFF3A1D21)
              : const Color(0xFFFDECEC),
          border: isDark ? const Color(0xFF6B2C32) : const Color(0xFFF7C9CA),
          foreground: isDark ? AppColors.darkError : const Color(0xFF8C1D21),
        );
      case NotificationKind.warning:
        return _SnackStyle(
          icon: Icons.warning_rounded,
          background: isDark
              ? const Color(0xFF3A2E14)
              : const Color(0xFFFFF5E2),
          border: isDark ? const Color(0xFF6B5420) : const Color(0xFFF6DEAE),
          foreground: isDark
              ? const Color(0xFFF7C566)
              : const Color(0xFF7A5200),
        );
      case NotificationKind.info:
        return _SnackStyle(
          icon: Icons.info_rounded,
          background: isDark
              ? const Color(0xFF19213C)
              : const Color(0xFFEDF1FD),
          border: isDark ? const Color(0xFF2E3A66) : const Color(0xFFC9D6F7),
          foreground: isDark
              ? const Color(0xFF9EB7F5)
              : const Color(0xFF1B3B86),
        );
    }
  }
}

class _SnackStyle {
  const _SnackStyle({
    required this.icon,
    required this.background,
    required this.border,
    required this.foreground,
  });

  final IconData icon;
  final Color background;
  final Color border;
  final Color foreground;
}
