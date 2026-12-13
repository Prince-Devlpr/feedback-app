import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../app/configuration/app_config.dart';
import '../../../app/router/app_routes.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../config/dependency_injection.dart';
import '../../../core/services/device_info_service.dart';
import '../../../domain/entities/device_snapshot.dart';
import '../../../shared/widgets/app_scaffold.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/common_widgets.dart';
import '../../feedback_submission/bloc/feedback_submission_bloc.dart';
import '../bloc/bug_description_bloc.dart';

/// Screen 3 of 5 — what went wrong, plus the device it happened on.
class BugDescriptionPage extends StatelessWidget {
  const BugDescriptionPage({super.key});

  @override
  Widget build(BuildContext context) {
    final existing = context.read<FeedbackSubmissionBloc>().state.draft;
    return BlocProvider(
      create: (_) => BugDescriptionBloc(
        deviceInfoService: sl<DeviceInfoService>(),
      )..add(BugDescriptionStarted(existingDescription: existing.description)),
      child: _BugDescriptionView(initialText: existing.description),
    );
  }
}

class _BugDescriptionView extends StatefulWidget {
  const _BugDescriptionView({required this.initialText});

  final String initialText;

  @override
  State<_BugDescriptionView> createState() => _BugDescriptionViewState();
}

class _BugDescriptionViewState extends State<_BugDescriptionView> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialText,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return BlocListener<BugDescriptionBloc, BugDescriptionState>(
      listenWhen: (previous, current) => current.accepted,
      listener: (context, state) {
        final device = state.device;
        if (device == null) return;
        FocusScope.of(context).unfocus();
        context.read<FeedbackSubmissionBloc>().add(
          BugDescriptionProvided(
            description: state.description,
            device: device,
          ),
        );
        context.push(AppRoutes.mediaCollection);
      },
      child: AppScaffold(
        title: 'Describe the issue',
        subtitle: 'The more detail, the easier it is to fix',
        footer: PrimaryButton(
          label: 'Continue',
          icon: Icons.arrow_forward_rounded,
          onPressed: () => context.read<BugDescriptionBloc>().add(
            const BugDescriptionSubmitted(),
          ),
        ),
        child: BlocBuilder<BugDescriptionBloc, BugDescriptionState>(
          builder: (context, state) {
            final bloc = context.read<BugDescriptionBloc>();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: AppSpacing.sm),
                const StepProgress(step: 2, total: 3, label: 'Bug description'),
                const SizedBox(height: AppSpacing.xl),
                AppTextField(
                  controller: _controller,
                  label: 'What happened?',
                  hint:
                      'Describe what you did, what you expected and what '
                      'happened instead.',
                  prefixIcon: null,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.newline,
                  textCapitalization: TextCapitalization.sentences,
                  maxLines: 9,
                  minLines: 6,
                  maxLength: AppConfig.maxDescriptionLength,
                  errorText: state.visibleError,
                  onChanged: (value) => bloc.add(BugDescriptionChanged(value)),
                  onBlur: () => bloc.add(const BugDescriptionBlurred()),
                ),
                const SizedBox(height: AppSpacing.md),
                _CharacterMeter(state: state),
                const SizedBox(height: AppSpacing.xl),
                _DeviceCard(
                  device: state.device,
                  isLoading: state.isLoadingDevice,
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.privacy_tip_outlined,
                      size: 15,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: AppSpacing.xs + 2),
                    Expanded(
                      child: Text(
                        'Only make, model, OS and app version are recorded — '
                        'no device identifiers.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xl),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Live character count with a progress bar towards the minimum length.
class _CharacterMeter extends StatelessWidget {
  const _CharacterMeter({required this.state});

  final BugDescriptionState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reachedMinimum = state.remainingToMinimum == 0;

    return Semantics(
      liveRegion: true,
      child: Row(
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.pill),
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(end: state.minimumProgress),
                duration: AppDurations.normal,
                curve: Curves.easeOut,
                builder: (context, value, _) => LinearProgressIndicator(
                  value: value,
                  minHeight: 6,
                  backgroundColor: theme.colorScheme.surfaceContainer,
                  color: reachedMinimum
                      ? theme.colorScheme.tertiary
                      : theme.colorScheme.primary,
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Text(
            reachedMinimum
                ? '${state.characterCount} / '
                      '${AppConfig.maxDescriptionLength}'
                : '${state.remainingToMinimum} more',
            style: theme.textTheme.labelMedium?.copyWith(
              color: reachedMinimum
                  ? theme.colorScheme.tertiary
                  : theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _DeviceCard extends StatelessWidget {
  const _DeviceCard({required this.device, required this.isLoading});

  final DeviceSnapshot? device;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.smartphone_rounded,
                size: 18,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: AppSpacing.sm),
              Text('Device details', style: theme.textTheme.titleSmall),
              const Spacer(),
              Text(
                'Collected automatically',
                style: theme.textTheme.labelSmall,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          AnimatedSwitcher(
            duration: AppDurations.normal,
            child: isLoading || device == null
                ? const _DeviceSkeleton(key: ValueKey('loading'))
                : InfoRows(
                    key: const ValueKey('loaded'),
                    entries: [
                      ('Manufacturer', device!.manufacturer),
                      ('Model', device!.model),
                      ('Operating system', device!.operatingSystem),
                      ('OS version', device!.osVersion),
                      ('App version', device!.appVersion),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _DeviceSkeleton extends StatelessWidget {
  const _DeviceSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surfaceContainer;
    return Column(
          children: [
            for (var i = 0; i < 5; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Row(
                  children: [
                    Container(
                      width: 96,
                      height: 12,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Container(
                        height: 12,
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        )
        .animate(onPlay: (c) => c.repeat(reverse: true))
        .fadeIn(duration: 700.ms, begin: 0.55);
  }
}
