import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../app/configuration/app_config.dart';
import '../../../app/router/app_routes.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../config/dependency_injection.dart';
import '../../../core/services/notification_service.dart';
import '../../../domain/usecases/attach_media.dart';
import '../../../shared/widgets/app_scaffold.dart';
import '../../../shared/widgets/common_widgets.dart';
import '../../feedback_submission/bloc/feedback_submission_bloc.dart';
import '../bloc/media_collection_bloc.dart';
import 'widgets/attachment_card.dart';
import 'widgets/attachment_picker_sheet.dart';
import 'widgets/public_storage_notice.dart';

/// Screen 4 of 5 — screenshots, images and videos.
///
/// Attachments are optional: an issue without a screenshot is still worth
/// recording, so the primary action is always enabled and reads differently
/// when nothing is attached.
class MediaCollectionPage extends StatelessWidget {
  const MediaCollectionPage({super.key});

  @override
  Widget build(BuildContext context) {
    final draft = context.read<FeedbackSubmissionBloc>().state.draft;
    return BlocProvider(
      create: (_) =>
          MediaCollectionBloc(attachMedia: sl<AttachMedia>())
            ..add(MediaCollectionStarted(draft.attachments)),
      child: const _MediaCollectionView(),
    );
  }
}

class _MediaCollectionView extends StatefulWidget {
  const _MediaCollectionView();

  @override
  State<_MediaCollectionView> createState() => _MediaCollectionViewState();
}

class _MediaCollectionViewState extends State<_MediaCollectionView> {
  @override
  void initState() {
    super.initState();
    // Told once, before the first file is copied anywhere public.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) maybeShowPublicStorageNotice(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return MultiBlocListener(
      listeners: [
        BlocListener<MediaCollectionBloc, MediaCollectionState>(
          listenWhen: (previous, current) =>
              previous.failure != current.failure && current.failure != null,
          listener: (context, state) {
            sl<NotificationService>().error(context, state.failure!.message);
            context.read<MediaCollectionBloc>().add(const MediaNoticeCleared());
          },
        ),
        BlocListener<MediaCollectionBloc, MediaCollectionState>(
          listenWhen: (previous, current) =>
              previous.notices != current.notices && current.notices.isNotEmpty,
          listener: (context, state) {
            // One combined message rather than a burst of snack bars.
            sl<NotificationService>().warning(context, state.notices.join(' '));
          },
        ),
        // Keeps the draft in step with the list, so stepping back and forward
        // does not lose or duplicate attachments.
        BlocListener<MediaCollectionBloc, MediaCollectionState>(
          listenWhen: (previous, current) =>
              previous.attachments != current.attachments,
          listener: (context, state) {
            context.read<FeedbackSubmissionBloc>().add(
              AttachmentsProvided(state.attachments),
            );
          },
        ),
      ],
      child: BlocBuilder<MediaCollectionBloc, MediaCollectionState>(
        builder: (context, state) {
          return AppScaffold(
            title: 'Add screenshots',
            subtitle: 'Optional, but very helpful',
            footer: Column(
              children: [
                if (state.canAddMore)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: OutlinedButton.icon(
                      onPressed: state.isPicking
                          ? null
                          : () => _openPicker(context, state),
                      icon: const Icon(Icons.add_rounded, size: 20),
                      label: Text(
                        state.isEmpty
                            ? 'Add an attachment'
                            : 'Add another (${state.remainingSlots} left)',
                      ),
                    ),
                  ),
                PrimaryButton(
                  label: state.isEmpty
                      ? 'Submit without attachments'
                      : 'Review and submit',
                  icon: Icons.arrow_forward_rounded,
                  isBusy: state.isPicking,
                  onPressed: () => _submit(context),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: AppSpacing.sm),
                const StepProgress(
                  step: 3,
                  total: 3,
                  label: 'Media collection',
                ),
                const SizedBox(height: AppSpacing.xl),
                if (state.isEmpty)
                  _EmptyAttachments(
                    isPicking: state.isPicking,
                    onAdd: () => _openPicker(context, state),
                  )
                else
                  _AttachmentList(state: state),
                const SizedBox(height: AppSpacing.lg),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.folder_shared_outlined,
                      size: 15,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: AppSpacing.xs + 2),
                    Expanded(
                      child: Text(
                        'A copy of each file is saved to '
                        'Download/${AppConfig.publicFolderName} when you '
                        'submit, so you can find it outside the app.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xl),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _openPicker(
    BuildContext context,
    MediaCollectionState state,
  ) async {
    final choice = await showAttachmentPickerSheet(context);
    if (choice == null || !context.mounted) return;
    context.read<MediaCollectionBloc>().add(
      MediaRequested(type: choice.type, source: choice.source),
    );
  }

  void _submit(BuildContext context) {
    final bloc = context.read<FeedbackSubmissionBloc>();
    bloc.add(
      AttachmentsProvided(
        context.read<MediaCollectionBloc>().state.attachments,
      ),
    );
    bloc.add(const FeedbackSubmitted());
    context.push(AppRoutes.thankYou);
  }
}

class _AttachmentList extends StatelessWidget {
  const _AttachmentList({required this.state});

  final MediaCollectionState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              '${state.attachments.length} attached',
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(width: AppSpacing.sm),
            Text(
              '· ${state.imageCount} image${state.imageCount == 1 ? '' : 's'}'
              ', ${state.videoCount} video'
              '${state.videoCount == 1 ? '' : 's'}',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        // A plain Column inside the page's scroll view: the list is capped at
        // ten items, so a nested scrollable would add complexity (and a second
        // scroll gesture) for nothing.
        for (final attachment in state.attachments)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child:
                AttachmentCard(
                      key: ValueKey(attachment.id),
                      attachment: attachment,
                      onRemove: () => context.read<MediaCollectionBloc>().add(
                        MediaRemoved(attachment),
                      ),
                    )
                    .animate(target: attachment.id == state.lastAddedId ? 1 : 0)
                    .fadeIn(duration: AppDurations.normal)
                    .slideY(begin: 0.12, curve: Curves.easeOutCubic),
          ),
        if (state.isPicking)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: _PickingPlaceholder(),
          ),
      ],
    );
  }
}

class _PickingPlaceholder extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      child: Row(
        children: [
          SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              'Copying the file into the app…',
              style: theme.textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyAttachments extends StatelessWidget {
  const _EmptyAttachments({required this.isPicking, required this.onAdd});

  final bool isPicking;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return DottedBorderBox(
      onTap: isPicking ? null : onAdd,
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: theme.colorScheme.primaryContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(
              isPicking
                  ? Icons.hourglass_top_rounded
                  : Icons.photo_library_outlined,
              size: 28,
              color: theme.colorScheme.onPrimaryContainer,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            isPicking ? 'Opening the picker…' : 'No attachments yet',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Add up to ${AppConfig.maxAttachmentsPerReport} screenshots, '
            'photos or short videos.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    ).animate().fadeIn(duration: 320.ms);
  }
}

/// Dashed drop-zone style container for the empty state.
class DottedBorderBox extends StatelessWidget {
  const DottedBorderBox({required this.child, this.onTap, super.key});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: CustomPaint(
          painter: _DashedBorderPainter(color: theme.colorScheme.outline),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.xxl,
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;

    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          const Radius.circular(AppRadius.lg),
        ),
      );

    const dash = 6.0;
    const gap = 5.0;
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = (distance + dash).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance = next + gap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter oldDelegate) =>
      oldDelegate.color != color;
}
