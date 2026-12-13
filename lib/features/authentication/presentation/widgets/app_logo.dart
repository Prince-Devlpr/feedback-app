import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';

/// The app mark.
///
/// Drawn rather than shipped as an image: it scales to any size without a
/// second asset, and it keeps the repository free of binary files that would
/// need licence attribution.
class AppLogo extends StatelessWidget {
  const AppLogo({this.size = 72, super.key});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Feedback Collector',
      image: true,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * 0.3),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.primary, AppColors.secondary],
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.28),
              blurRadius: size * 0.3,
              offset: Offset(0, size * 0.12),
            ),
          ],
        ),
        child: Center(
          child: Icon(
            Icons.rate_review_rounded,
            size: size * 0.46,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}

/// Soft background wash used behind the login screen.
class AuroraBackground extends StatelessWidget {
  const AuroraBackground({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isDark
              ? [const Color(0xFF171A33), AppColors.darkBackground]
              : [const Color(0xFFEFEDFF), AppColors.background],
        ),
      ),
      child: Stack(
        children: [
          // Two low-opacity blobs, no blur filter: a BackdropFilter here would
          // cost a full-screen render pass on every frame for a decoration
          // nobody would miss.
          Positioned(
            top: -90,
            right: -60,
            child: _Blob(
              size: 240,
              color: AppColors.secondary.withValues(alpha: isDark ? 0.22 : 0.3),
            ),
          ),
          Positioned(
            bottom: -70,
            left: -70,
            child: _Blob(
              size: 220,
              color: AppColors.accent.withValues(alpha: isDark ? 0.14 : 0.2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.screenGutter,
            ),
            child: child,
          ),
        ],
      ),
    );
  }
}

class _Blob extends StatelessWidget {
  const _Blob({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
        ),
      ),
    );
  }
}
