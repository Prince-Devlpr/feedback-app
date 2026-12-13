import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../app/configuration/app_config.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../config/dependency_injection.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/services/permission_service.dart';
import '../../../core/services/secure_store_service.dart';
import '../../../domain/usecases/manage_feedback_history.dart';
import '../../../shared/widgets/common_widgets.dart';

/// Settings and data controls.
///
/// This screen is where the one deliberate privacy trade-off in the app is
/// explained and can be undone: the assignment requires media and exports to
/// be written into the public `Download` folder, which puts them outside the
/// app's sandbox. The owner can see that plainly here and remove the public
/// copies without losing any report.
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _removingPublicCopies = false;
  bool _cleaningOrphans = false;
  String? _appVersion;

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (mounted) {
        setState(() => _appVersion = '${info.version} (${info.buildNumber})');
      }
    } on Object {
      if (mounted) setState(() => _appVersion = 'Unknown');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screenGutter,
            AppSpacing.sm,
            AppSpacing.screenGutter,
            AppSpacing.xxl,
          ),
          children: [
            _SectionLabel('Where your data lives'),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Bullet(
                    icon: Icons.lock_outline_rounded,
                    title: 'Reports and media stay on this device',
                    body:
                        'Everything is stored in a local SQLite database and '
                        'in app-private storage. Nothing is uploaded to a '
                        'server.',
                  ),
                  const Divider(height: AppSpacing.xl),
                  _Bullet(
                    icon: Icons.folder_open_rounded,
                    title: 'Copies in your Downloads folder',
                    body:
                        'A copy of each attachment and every CSV export is '
                        'also written to '
                        'Download/${AppConfig.publicFolderName}. Those copies '
                        'are outside the app\'s protection: other apps and '
                        'anyone using this device can open them.',
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Remove public copies',
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Deletes everything this app placed in your Downloads '
                    'folder. Your reports and their attachments are kept '
                    'inside the app.',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  OutlinedButton.icon(
                    onPressed: _removingPublicCopies
                        ? null
                        : _removePublicCopies,
                    icon: _removingPublicCopies
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2.2),
                          )
                        : const Icon(Icons.cleaning_services_rounded, size: 18),
                    label: const Text('Remove copies from Downloads'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            _SectionLabel('Storage maintenance'),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Clean up unused files',
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Removes media files left behind by reports that were '
                    'never completed.',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  OutlinedButton.icon(
                    onPressed: _cleaningOrphans ? null : _cleanUpOrphans,
                    icon: _cleaningOrphans
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2.2),
                          )
                        : const Icon(Icons.delete_sweep_outlined, size: 18),
                    label: const Text('Clean up now'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            _SectionLabel('Permissions'),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'This app asks for as little as possible: the system photo '
                    'picker needs no media permission, and writing to '
                    'Downloads through MediaStore needs no storage permission '
                    'on Android 11 and newer.',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  OutlinedButton.icon(
                    onPressed: () =>
                        sl<PermissionService>().openSystemSettings(),
                    icon: const Icon(Icons.settings_outlined, size: 18),
                    label: const Text('Open system settings'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            _SectionLabel('About'),
            AppCard(
              child: InfoRows(
                entries: [
                  ('App version', _appVersion ?? 'Loading…'),
                  ('Data storage', 'Local SQLite (Drift)'),
                  ('Export format', 'CSV, UTF-8 with BOM'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _removePublicCopies() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove copies from Downloads?'),
        content: Text(
          'Files this app wrote to Download/${AppConfig.publicFolderName} '
          'will be deleted. Your reports and their attachments stay inside '
          'the app. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _removingPublicCopies = true);
    final result = await sl<RemovePublicMediaCopies>()();
    if (!mounted) return;
    setState(() => _removingPublicCopies = false);

    // Re-arms the disclosure, so the owner is told again the next time
    // copies start being written to a folder other apps can read.
    await sl<SecureStoreService>().resetPublicStorageNotice();
    if (!mounted) return;

    final notifications = sl<NotificationService>();
    result.fold(
      (removed) => notifications.success(
        context,
        removed == 0
            ? 'There were no public copies to remove.'
            : 'Removed $removed public cop${removed == 1 ? 'y' : 'ies'}.',
      ),
      (failure) => notifications.error(context, failure.message),
    );
  }

  Future<void> _cleanUpOrphans() async {
    setState(() => _cleaningOrphans = true);
    final result = await sl<CleanUpOrphanedMedia>()();
    if (!mounted) return;
    setState(() => _cleaningOrphans = false);

    final notifications = sl<NotificationService>();
    result.fold(
      (removed) => notifications.success(
        context,
        removed == 0
            ? 'Nothing to clean up.'
            : 'Removed $removed unused file${removed == 1 ? '' : 's'}.',
      ),
      (failure) => notifications.error(context, failure.message),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(
        left: AppSpacing.xs,
        bottom: AppSpacing.sm,
      ),
      child: Text(text, style: Theme.of(context).textTheme.labelMedium),
    );
  }
}

class _Bullet extends StatelessWidget {
  const _Bullet({required this.icon, required this.title, required this.body});

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: theme.colorScheme.primary),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.titleSmall),
              const SizedBox(height: AppSpacing.xs),
              Text(body, style: theme.textTheme.bodySmall),
            ],
          ),
        ),
      ],
    );
  }
}
