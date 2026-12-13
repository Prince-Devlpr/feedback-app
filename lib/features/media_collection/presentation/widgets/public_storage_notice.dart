import 'package:flutter/material.dart';

import '../../../../app/configuration/app_config.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../config/dependency_injection.dart';
import '../../../../core/services/secure_store_service.dart';

/// First-run disclosure about the public `Download` copies.
///
/// The assignment requires attachments and exports to be written where the
/// user can find them, which means outside the app's sandbox. That is a real
/// privacy consequence for the people whose screenshots are being collected,
/// so it is stated once, in plain words, before the first copy is written —
/// not buried in a settings screen the owner may never open.
///
/// Shown at most once per install; the acknowledgement lives in
/// platform-protected storage and can be re-armed from Settings.
Future<void> maybeShowPublicStorageNotice(BuildContext context) async {
  final store = sl<SecureStoreService>();
  if (await store.hasAcknowledgedPublicStorageNotice()) return;
  if (!context.mounted) return;

  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) {
      final theme = Theme.of(context);
      return AlertDialog(
        icon: Icon(
          Icons.folder_shared_outlined,
          color: theme.colorScheme.primary,
          size: 32,
        ),
        title: const Text('About files saved to Downloads'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'When you submit a report, a copy of each attachment is saved '
              'to Download/${AppConfig.publicFolderName} so you can find it '
              'outside this app. CSV exports go there too.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              'Those copies are not protected by this app. Other apps, and '
              'anyone who uses this device, can open them.',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              'The originals stay in the app\'s private storage either way, '
              'and you can remove the public copies at any time from '
              'Settings.',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () async {
              await store.acknowledgePublicStorageNotice();
              if (context.mounted) Navigator.of(context).pop();
            },
            child: const Text('I understand'),
          ),
        ],
      );
    },
  );
}
