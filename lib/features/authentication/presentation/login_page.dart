import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../app/app.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../config/dependency_injection.dart';
import '../../../core/errors/failures.dart';
import '../../../core/services/notification_service.dart';
import '../../../shared/widgets/common_widgets.dart';
import '../bloc/auth_bloc.dart';
import 'widgets/app_logo.dart';
import 'widgets/google_sign_in_button.dart';

/// Screen 1 of 5 — Google login.
///
/// The only way into the app. Nothing below this screen is reachable without
/// an authenticated device owner.
class LoginPage extends StatelessWidget {
  const LoginPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final startupFailure = AppStartupScope.failureOf(context);

    return Scaffold(
      body: AuroraBackground(
        child: BlocConsumer<AuthBloc, AuthState>(
          listenWhen: (previous, current) =>
              previous.failure != current.failure && current.failure != null,
          listener: (context, state) {
            final failure = state.failure;
            if (failure == null) return;
            // Backing out of the Google account chooser is a decision, not an
            // error, so it is not reported as one.
            if (failure is AuthFailure && failure.isCancellation) return;
            sl<NotificationService>().error(context, failure.message);
          },
          builder: (context, state) {
            final blocked = startupFailure is ConfigurationFailure;

            return SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight,
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 440),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const SizedBox(height: AppSpacing.xxxl),
                              Center(
                                child: const AppLogo(size: 88)
                                    .animate()
                                    .fadeIn(duration: 500.ms)
                                    .slideY(
                                      begin: 0.18,
                                      curve: Curves.easeOutCubic,
                                    ),
                              ),
                              const SizedBox(height: AppSpacing.xxl),
                              Text(
                                    'Collect feedback that\nactually gets fixed',
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.headlineMedium,
                                  )
                                  .animate(delay: 120.ms)
                                  .fadeIn(duration: 460.ms)
                                  .slideY(begin: 0.14, curve: Curves.easeOut),
                              const SizedBox(height: AppSpacing.md),
                              Text(
                                'Sign in to start recording bug reports, '
                                'device details and screenshots from the '
                                'people around you.',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ).animate(delay: 220.ms).fadeIn(duration: 460.ms),
                              const SizedBox(height: AppSpacing.xxl),
                              if (blocked)
                                Padding(
                                  padding: const EdgeInsets.only(
                                    bottom: AppSpacing.lg,
                                  ),
                                  child: _ConfigurationNotice(
                                    message: startupFailure.message,
                                  ),
                                ).animate().fadeIn(duration: 360.ms),
                              GoogleSignInButton(
                                    isBusy: state.isSubmitting,
                                    onPressed: blocked
                                        ? null
                                        : () => context.read<AuthBloc>().add(
                                            const AuthGoogleSignInRequested(),
                                          ),
                                  )
                                  .animate(delay: 320.ms)
                                  .fadeIn(duration: 460.ms)
                                  .slideY(begin: 0.2, curve: Curves.easeOut),
                              const SizedBox(height: AppSpacing.lg),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.lock_outline_rounded,
                                    size: 15,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: AppSpacing.xs + 2),
                                  Flexible(
                                    child: Text(
                                      'Reports stay on this device',
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ),
                                ],
                              ).animate(delay: 420.ms).fadeIn(),
                              const SizedBox(height: AppSpacing.xxxl),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}

class _ConfigurationNotice extends StatelessWidget {
  const _ConfigurationNotice({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      color: theme.colorScheme.errorContainer,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.settings_suggest_rounded,
            color: theme.colorScheme.onErrorContainer,
            size: 20,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Setup required',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: theme.colorScheme.onErrorContainer,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  message,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onErrorContainer,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
