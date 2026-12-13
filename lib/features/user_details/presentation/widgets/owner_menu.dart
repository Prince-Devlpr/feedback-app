import 'package:flutter/material.dart';

import '../../../../app/theme/app_spacing.dart';
import '../../../../domain/entities/device_owner.dart';
import '../../../../shared/widgets/common_widgets.dart';

enum _OwnerAction { history, export, settings, signOut }

/// The owner chip with the supporting features behind it.
class OwnerMenu extends StatelessWidget {
  const OwnerMenu({
    required this.owner,
    required this.onHistory,
    required this.onExport,
    required this.onSettings,
    required this.onSignOut,
    super.key,
  });

  final DeviceOwner owner;
  final VoidCallback onHistory;
  final VoidCallback onExport;
  final VoidCallback onSettings;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return PopupMenuButton<_OwnerAction>(
      tooltip: 'Account and tools',
      position: PopupMenuPosition.under,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      onSelected: (action) {
        switch (action) {
          case _OwnerAction.history:
            onHistory();
          case _OwnerAction.export:
            onExport();
          case _OwnerAction.settings:
            onSettings();
          case _OwnerAction.signOut:
            onSignOut();
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem(
          enabled: false,
          height: 60,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('Signed in as', style: theme.textTheme.labelSmall),
              Text(
                owner.email,
                style: theme.textTheme.titleSmall,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem(
          value: _OwnerAction.history,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.history_rounded),
            title: Text('Feedback history'),
          ),
        ),
        const PopupMenuItem(
          value: _OwnerAction.export,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.ios_share_rounded),
            title: Text('Export to CSV'),
          ),
        ),
        const PopupMenuItem(
          value: _OwnerAction.settings,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.tune_rounded),
            title: Text('Settings'),
          ),
        ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: _OwnerAction.signOut,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.logout_rounded, color: theme.colorScheme.error),
            title: Text(
              'Sign out',
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        ),
      ],
      child: OwnerChip(owner: owner),
    );
  }
}
