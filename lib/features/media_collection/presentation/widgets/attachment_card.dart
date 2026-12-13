import 'dart:io';

import 'package:flutter/material.dart';

import '../../../../app/theme/app_spacing.dart';
import '../../../../domain/entities/media_attachment.dart';
import '../../../../shared/widgets/common_widgets.dart';

/// One attached file, with a preview and a remove control.
class AttachmentCard extends StatelessWidget {
  const AttachmentCard({
    required this.attachment,
    this.onRemove,
    this.onTap,
    super.key,
  });

  final MediaAttachment attachment;
  final VoidCallback? onRemove;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          AttachmentThumbnail(attachment: attachment, onTap: onTap),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(attachment.type.label, style: theme.textTheme.titleSmall),
                const SizedBox(height: AppSpacing.xxs),
                Text(attachment.readableSize, style: theme.textTheme.bodySmall),
                const SizedBox(height: AppSpacing.xs),
                _StorageBadge(attachment: attachment),
              ],
            ),
          ),
          if (onRemove != null)
            IconButton(
              onPressed: onRemove,
              tooltip: 'Remove this ${attachment.type.label.toLowerCase()}',
              icon: const Icon(Icons.close_rounded),
              style: IconButton.styleFrom(
                foregroundColor: theme.colorScheme.error,
                backgroundColor: theme.colorScheme.errorContainer,
                minimumSize: const Size(40, 40),
              ),
            ),
        ],
      ),
    );
  }
}

/// Square preview.
///
/// Images decode at thumbnail resolution via `cacheWidth`, so a 12 MP photo
/// does not sit in memory at full size just to fill a 64 px box. Videos show
/// an icon rather than a generated frame: extracting one would mean decoding
/// the file on the UI isolate for a decoration.
class AttachmentThumbnail extends StatelessWidget {
  const AttachmentThumbnail({
    required this.attachment,
    this.size = 64,
    this.onTap,
    super.key,
  });

  final MediaAttachment attachment;
  final double size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final radius = BorderRadius.circular(AppRadius.md);

    final preview = attachment.type == MediaType.image
        ? Image.file(
            File(attachment.privatePath),
            width: size,
            height: size,
            fit: BoxFit.cover,
            cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
            filterQuality: FilterQuality.low,
            // A file deleted from under the app, or one that turns out not to
            // decode, shows a placeholder instead of throwing in build.
            errorBuilder: (context, error, stackTrace) =>
                _MediaIcon(icon: Icons.broken_image_outlined, size: size),
          )
        : _MediaIcon(icon: Icons.play_circle_outline_rounded, size: size);

    return Semantics(
      label: '${attachment.type.label} attachment',
      button: onTap != null,
      child: Material(
        color: theme.colorScheme.surfaceContainer,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(width: size, height: size, child: preview),
        ),
      ),
    );
  }
}

class _MediaIcon extends StatelessWidget {
  const _MediaIcon({required this.icon, required this.size});

  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: size,
      height: size,
      child: Center(
        child: Icon(
          icon,
          size: size * 0.42,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// Says where this file lives, so the owner can see at a glance whether a
/// public copy exists.
class _StorageBadge extends StatelessWidget {
  const _StorageBadge({required this.attachment});

  final MediaAttachment attachment;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasPublic = attachment.hasPublicCopy;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          hasPublic ? Icons.folder_open_rounded : Icons.lock_outline_rounded,
          size: 13,
          color: theme.colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: AppSpacing.xs),
        Flexible(
          child: Text(
            hasPublic ? 'In app + Downloads' : 'Stored in the app',
            style: theme.textTheme.labelSmall,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
