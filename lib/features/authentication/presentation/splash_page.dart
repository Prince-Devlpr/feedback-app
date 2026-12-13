import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../app/theme/app_spacing.dart';
import 'widgets/app_logo.dart';

/// Shown while the session is being restored.
///
/// Exists so the app never flashes the login screen for a signed-in owner:
/// the router keeps this page up until `AuthBloc` reports a resolved state.
class SplashPage extends StatelessWidget {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const AppLogo(size: 84)
                .animate()
                .fadeIn(duration: 420.ms)
                .scale(begin: const Offset(0.9, 0.9), curve: Curves.easeOut),
            const SizedBox(height: AppSpacing.xl),
            Text(
              'Feedback Collector',
              style: theme.textTheme.titleLarge,
            ).animate(delay: 160.ms).fadeIn(duration: 360.ms),
            const SizedBox(height: AppSpacing.xxl),
            SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2.4,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Semantics(
              liveRegion: true,
              child: Text(
                'Restoring your session…',
                style: theme.textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
