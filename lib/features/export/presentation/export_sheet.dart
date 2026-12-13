import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../app/theme/app_spacing.dart';
import '../../../config/dependency_injection.dart';
import '../../../core/errors/failures.dart';
import '../../../core/services/notification_service.dart';
import '../../../data/services/csv_builder.dart';
import '../../../domain/usecases/export_feedback.dart';
import '../../../domain/usecases/manage_feedback_history.dart';
import '../../../shared/widgets/common_widgets.dart';
import '../bloc/export_bloc.dart';

/// Opens the export sheet.
Future<void> showExportSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => BlocProvider(
      create: (_) => ExportBloc(
        exportFeedback: sl<ExportFeedback>(),
        countEntries: sl<CountFeedbackEntries>(),
      )..add(const ExportStarted()),
      child: const _ExportSheet(),
    ),
  );
}

class _ExportSheet extends StatelessWidget {
  const _ExportSheet();

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<ExportBloc, ExportState>(
      listenWhen: (previous, current) =>
          previous.failure != current.failure && current.failure != null,
      listener: (context, state) {
        final failure = state.failure!;
        final notifications = sl<NotificationService>();
        // A cancelled verification is the owner's decision; it is stated
        // plainly, not dressed up as a failure.
        if (failure is BiometricFailure &&
            failure.reason == BiometricFailureReason.cancelled) {
          notifications.info(context, failure.message);
        } else {
          notifications.error(context, failure.message);
        }
      },
      builder: (context, state) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              0,
              AppSpacing.lg,
              AppSpacing.lg,
            ),
            child: AnimatedSize(
              duration: AppDurations.normal,
              curve: Curves.easeOut,
              alignment: Alignment.topCenter,
              child: switch (state.status) {
                ExportStatus.done => _ExportDone(state: state),
                _ => _ExportPrompt(state: state),
              },
            ),
          ),
        );
      },
    );
  }
}

class _ExportPrompt extends StatelessWidget {
  const _ExportPrompt({required this.state});

  final ExportState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final availability = state.availability;
    final blocked = availability != null && !availability.canAuthenticate;
    final count = state.recordCount;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: theme.colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Icon(
                Icons.table_chart_rounded,
                color: theme.colorScheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Export to CSV', style: theme.textTheme.titleLarge),
                  Text(
                    count == null
                        ? 'Counting reports…'
                        : '$count report${count == 1 ? '' : 's'} on this '
                              'device',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('The file will contain', style: theme.textTheme.titleSmall),
              const SizedBox(height: AppSpacing.sm),
              for (final header in CsvBuilder.headers)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.xxs + 1),
                  child: Row(
                    children: [
                      Icon(
                        Icons.check_rounded,
                        size: 14,
                        color: theme.colorScheme.tertiary,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(header, style: theme.textTheme.bodySmall),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              blocked ? Icons.lock_clock_rounded : Icons.fingerprint_rounded,
              size: 18,
              color: blocked
                  ? theme.colorScheme.error
                  : theme.colorScheme.primary,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                availability?.description ??
                    'Checking how this device verifies you…',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: blocked ? theme.colorScheme.error : null,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        PrimaryButton(
          label: switch (state.status) {
            ExportStatus.verifying => 'Waiting for verification…',
            ExportStatus.exporting => 'Writing the file…',
            _ => 'Verify and export',
          },
          icon: Icons.lock_open_rounded,
          isBusy: state.isBusy,
          onPressed: state.canExport
              ? () => context.read<ExportBloc>().add(const ExportRequested())
              : null,
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Exported files leave the app\'s protection. Anyone who can open '
          'your Downloads folder can read them.',
          textAlign: TextAlign.center,
          style: theme.textTheme.labelSmall,
        ),
      ],
    );
  }
}

class _ExportDone extends StatelessWidget {
  const _ExportDone({required this.state});

  final ExportState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final outcome = state.outcome!;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: theme.colorScheme.tertiary.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Icon(
                Icons.check_rounded,
                color: theme.colorScheme.tertiary,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Export complete', style: theme.textTheme.titleLarge),
                  Text(
                    outcome.recordCount == 0
                        ? 'The database is empty, so the file has headers only'
                        : '${outcome.recordCount} report'
                              '${outcome.recordCount == 1 ? '' : 's'} written',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ).animate().fadeIn(duration: 300.ms),
        const SizedBox(height: AppSpacing.lg),
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: InfoRows(
            entries: [
              ('File name', outcome.fileName),
              ('Saved to', outcome.publicDisplayPath ?? 'Inside the app only'),
            ],
          ),
        ),
        if (outcome.publicWarning != null) ...[
          const SizedBox(height: AppSpacing.md),
          AppCard(
            color: theme.colorScheme.errorContainer,
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  size: 18,
                  color: theme.colorScheme.onErrorContainer,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    outcome.publicWarning!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onErrorContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        PrimaryButton(
          label: 'Share the file',
          icon: Icons.ios_share_rounded,
          isBusy: state.isSharing,
          onPressed: () =>
              context.read<ExportBloc>().add(const ExportShareRequested()),
        ),
        const SizedBox(height: AppSpacing.sm),
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Done'),
        ),
      ],
    );
  }
}
