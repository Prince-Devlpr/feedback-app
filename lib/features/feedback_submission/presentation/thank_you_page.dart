import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../app/configuration/app_config.dart';
import '../../../app/router/app_routes.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../config/dependency_injection.dart';
import '../../../core/services/notification_service.dart';
import '../../../shared/widgets/common_widgets.dart';
import '../bloc/feedback_submission_bloc.dart';
import 'widgets/success_check.dart';

/// Screen 5 of 5 — confirmation, then back to User Details.
///
/// Three things matter here:
///
/// * the success state is only shown once the database transaction has
///   actually committed — the screen renders a progress state until then;
/// * the redirect timer starts only on success, is cancelled in `dispose` and
///   is guarded by a flag, so it cannot navigate twice or fire after the
///   screen is gone;
/// * arriving back at User Details clears the draft, so the next report starts
///   from an empty form rather than inheriting the last person's details.
class ThankYouPage extends StatefulWidget {
  const ThankYouPage({super.key});

  @override
  State<ThankYouPage> createState() => _ThankYouPageState();
}

class _ThankYouPageState extends State<ThankYouPage> {
  Timer? _redirectTimer;
  Timer? _tickTimer;
  bool _hasNavigated = false;
  int _secondsLeft = AppConfig.thankYouRedirectDelay.inSeconds;

  @override
  void initState() {
    super.initState();
    final state = context.read<FeedbackSubmissionBloc>().state;
    if (state.isSuccess) _startCountdown();
  }

  void _startCountdown() {
    if (_redirectTimer != null) return;
    _tickTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() => _secondsLeft = (_secondsLeft - 1).clamp(0, 99));
    });
    _redirectTimer = Timer(AppConfig.thankYouRedirectDelay, _goToNextEntry);
  }

  void _cancelTimers() {
    _redirectTimer?.cancel();
    _redirectTimer = null;
    _tickTimer?.cancel();
    _tickTimer = null;
  }

  /// Returns to User Details for another entry. Idempotent: the button and the
  /// timer both call it, and only the first call navigates.
  void _goToNextEntry() {
    if (_hasNavigated || !mounted) return;
    _hasNavigated = true;
    _cancelTimers();

    context.read<FeedbackSubmissionBloc>().add(const FeedbackDraftDiscarded());
    // `go`, not `push`: the collection steps are finished, so the back gesture
    // must not walk back into them.
    context.go(AppRoutes.userDetails);
  }

  @override
  void dispose() {
    _cancelTimers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return BlocConsumer<FeedbackSubmissionBloc, FeedbackSubmissionState>(
      listener: (context, state) {
        if (state.isSuccess) {
          _startCountdown();
          final warning = state.outcome?.publicCopyWarning;
          if (warning != null) {
            sl<NotificationService>().warning(context, warning);
          }
        }
      },
      builder: (context, state) {
        if (state.status == FeedbackSubmissionStatus.failure) {
          return _SubmissionFailed(
            message:
                state.failure?.message ??
                'The report could not be saved. Please try again.',
            onRetry: () => context.read<FeedbackSubmissionBloc>().add(
              const FeedbackSubmitted(),
            ),
            onBack: () {
              context.read<FeedbackSubmissionBloc>().add(
                const FeedbackSubmissionReset(),
              );
              context.pop();
            },
          );
        }

        if (!state.isSuccess) return const _SavingReport();

        final outcome = state.outcome;
        final attachmentCount = outcome?.entry.attachmentCount ?? 0;

        return Scaffold(
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.screenGutter,
                  vertical: AppSpacing.xl,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(child: SuccessCheck()),
                      const SizedBox(height: AppSpacing.xl),
                      Text(
                        'Thank you!',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineMedium,
                      ).animate(delay: 320.ms).fadeIn(duration: 380.ms),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        'The report has been saved on this device.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ).animate(delay: 400.ms).fadeIn(duration: 380.ms),
                      const SizedBox(height: AppSpacing.xl),
                      AppCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            InfoRows(
                              entries: [
                                (
                                  'Submitted by',
                                  outcome?.entry.submitter.name ?? '—',
                                ),
                                (
                                  'Attachments',
                                  attachmentCount == 0
                                      ? 'None'
                                      : '$attachmentCount file'
                                            '${attachmentCount == 1 ? '' : 's'}',
                                ),
                                if (outcome?.publicDisplayPath != null)
                                  (
                                    'Copies saved to',
                                    outcome!.publicDisplayPath!,
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ).animate(delay: 480.ms).fadeIn(duration: 380.ms),
                      const SizedBox(height: AppSpacing.xl),
                      PrimaryButton(
                        label: 'Add another report',
                        icon: Icons.add_rounded,
                        onPressed: _goToNextEntry,
                      ).animate(delay: 560.ms).fadeIn(duration: 380.ms),
                      const SizedBox(height: AppSpacing.md),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          _secondsLeft > 0
                              ? 'Returning to User Details in $_secondsLeft '
                                    'second${_secondsLeft == 1 ? '' : 's'}…'
                              : 'Returning to User Details…',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      TextButton.icon(
                        onPressed: () {
                          _cancelTimers();
                          setState(() => _secondsLeft = 0);
                          context.go(AppRoutes.history);
                        },
                        icon: const Icon(Icons.history_rounded, size: 18),
                        label: const Text('View all reports instead'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SavingReport extends StatelessWidget {
  const _SavingReport();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                strokeWidth: 2.6,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Semantics(
              liveRegion: true,
              child: Text(
                'Saving the report…',
                style: theme.textTheme.titleMedium,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Writing to the database and copying attachments.',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _SubmissionFailed extends StatelessWidget {
  const _SubmissionFailed({
    required this.message,
    required this.onRetry,
    required this.onBack,
  });

  final String message;
  final VoidCallback onRetry;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(
                    Icons.error_outline_rounded,
                    size: 52,
                    color: theme.colorScheme.error,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    'The report was not saved',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  PrimaryButton(
                    label: 'Try again',
                    icon: Icons.refresh_rounded,
                    onPressed: onRetry,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  OutlinedButton(
                    onPressed: onBack,
                    child: const Text('Back to attachments'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
