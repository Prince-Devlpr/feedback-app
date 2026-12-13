import 'package:flutter/material.dart';

import '../../../../app/theme/app_spacing.dart';
import '../../../../data/services/media_picker_service.dart';
import '../../../../domain/entities/media_attachment.dart';

/// What the owner chose in the attachment sheet.
class AttachmentChoice {
  const AttachmentChoice({required this.type, required this.source});

  final MediaType type;
  final MediaPickSource source;
}

/// Bottom sheet offering the four ways to attach something.
///
/// Returns null when dismissed, which the caller treats as "no change" rather
/// than as an error.
Future<AttachmentChoice?> showAttachmentPickerSheet(BuildContext context) {
  return showModalBottomSheet<AttachmentChoice>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) {
      final theme = Theme.of(context);
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            0,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(
                  left: AppSpacing.xs,
                  bottom: AppSpacing.md,
                ),
                child: Text(
                  'Attach evidence',
                  style: theme.textTheme.titleLarge,
                ),
              ),
              _Option(
                icon: Icons.photo_library_outlined,
                title: 'Choose images',
                subtitle: 'Screenshots or photos from this device',
                choice: const AttachmentChoice(
                  type: MediaType.image,
                  source: MediaPickSource.gallery,
                ),
              ),
              _Option(
                icon: Icons.photo_camera_outlined,
                title: 'Take a photo',
                subtitle: 'Capture the issue right now',
                choice: const AttachmentChoice(
                  type: MediaType.image,
                  source: MediaPickSource.camera,
                ),
              ),
              _Option(
                icon: Icons.video_library_outlined,
                title: 'Choose a video',
                subtitle: 'A screen recording or clip',
                choice: const AttachmentChoice(
                  type: MediaType.video,
                  source: MediaPickSource.gallery,
                ),
              ),
              _Option(
                icon: Icons.videocam_outlined,
                title: 'Record a video',
                subtitle: 'Up to three minutes',
                choice: const AttachmentChoice(
                  type: MediaType.video,
                  source: MediaPickSource.camera,
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _Option extends StatelessWidget {
  const _Option({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.choice,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final AttachmentChoice choice;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Material(
        color: theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: InkWell(
          onTap: () => Navigator.of(context).pop(choice),
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Icon(icon, size: 20, color: theme.colorScheme.primary),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(title, style: theme.textTheme.titleSmall),
                      Text(subtitle, style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
