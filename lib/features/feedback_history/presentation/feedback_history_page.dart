import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/router/app_routes.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../config/dependency_injection.dart';
import '../../../core/services/notification_service.dart';
import '../../../data/models/feedback_record.dart';
import '../../../domain/entities/feedback_entry.dart';
import '../../../domain/usecases/manage_feedback_history.dart';
import '../../../shared/widgets/common_widgets.dart';
import '../../export/presentation/export_sheet.dart';
import '../bloc/feedback_history_bloc.dart';

/// Every report collected on this device, with search, filter, sort and
/// delete.
class FeedbackHistoryPage extends StatelessWidget {
  const FeedbackHistoryPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => FeedbackHistoryBloc(
        loadHistory: sl<LoadFeedbackHistory>(),
        deleteEntry: sl<DeleteFeedbackEntry>(),
      )..add(const FeedbackHistoryRequested()),
      child: const _FeedbackHistoryView(),
    );
  }
}

class _FeedbackHistoryView extends StatefulWidget {
  const _FeedbackHistoryView();

  @override
  State<_FeedbackHistoryView> createState() => _FeedbackHistoryViewState();
}

class _FeedbackHistoryViewState extends State<_FeedbackHistoryView> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return BlocListener<FeedbackHistoryBloc, FeedbackHistoryState>(
      listenWhen: (previous, current) =>
          previous.failure != current.failure && current.failure != null ||
          current.deletedReportId != null,
      listener: (context, state) {
        final notifications = sl<NotificationService>();
        if (state.failure != null) {
          notifications.error(context, state.failure!.message);
        } else if (state.deletedReportId != null) {
          notifications.success(context, 'Report deleted.');
        }
        context.read<FeedbackHistoryBloc>().add(
          const FeedbackHistoryNoticeCleared(),
        );
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Feedback history'),
          actions: [
            IconButton(
              tooltip: 'Export to CSV',
              onPressed: () => showExportSheet(context),
              icon: const Icon(Icons.ios_share_rounded),
            ),
            const SizedBox(width: AppSpacing.sm),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.screenGutter,
                ),
                child: _SearchAndFilters(controller: _searchController),
              ),
              const SizedBox(height: AppSpacing.md),
              Expanded(
                child: BlocBuilder<FeedbackHistoryBloc, FeedbackHistoryState>(
                  builder: (context, state) {
                    if (state.isLoading && state.entries.isEmpty) {
                      return const Center(
                        child: CircularProgressIndicator(strokeWidth: 2.6),
                      );
                    }

                    if (state.status == FeedbackHistoryStatus.failure &&
                        state.entries.isEmpty) {
                      return EmptyState(
                        icon: Icons.cloud_off_rounded,
                        title: 'Could not load reports',
                        message:
                            state.failure?.message ??
                            'Something went wrong reading the database.',
                        action: FilledButton(
                          onPressed: () => context
                              .read<FeedbackHistoryBloc>()
                              .add(const FeedbackHistoryRequested()),
                          child: const Text('Try again'),
                        ),
                      );
                    }

                    if (state.entries.isEmpty) {
                      return state.hasActiveQuery
                          ? EmptyState(
                              icon: Icons.search_off_rounded,
                              title: 'No matching reports',
                              message:
                                  'Try a different search term or clear the '
                                  'filter.',
                              action: OutlinedButton(
                                onPressed: () {
                                  _searchController.clear();
                                  final bloc = context
                                      .read<FeedbackHistoryBloc>();
                                  bloc
                                    ..add(
                                      const FeedbackHistorySearchChanged(''),
                                    )
                                    ..add(
                                      const FeedbackHistoryFilterChanged(
                                        FeedbackFilter.all,
                                      ),
                                    );
                                },
                                child: const Text('Clear filters'),
                              ),
                            )
                          : EmptyState(
                              icon: Icons.inbox_rounded,
                              title: 'No reports yet',
                              message:
                                  'Reports you collect will appear here, '
                                  'ready to export.',
                              action: FilledButton.icon(
                                onPressed: () =>
                                    context.go(AppRoutes.userDetails),
                                icon: const Icon(Icons.add_rounded, size: 20),
                                label: const Text('Collect feedback'),
                              ),
                            );
                    }

                    return ListView.separated(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.screenGutter,
                        0,
                        AppSpacing.screenGutter,
                        AppSpacing.xl,
                      ),
                      itemCount: state.entries.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: AppSpacing.md),
                      itemBuilder: (context, index) {
                        final entry = state.entries[index];
                        return _ReportTile(
                          key: ValueKey(entry.id),
                          entry: entry,
                          isDeleting: state.deletingReportId == entry.id,
                          onOpen: () =>
                              context.push(AppRoutes.reportDetailFor(entry.id)),
                          onDelete: () => _confirmDelete(context, entry),
                        ).animate().fadeIn(
                          delay: Duration(milliseconds: 14 * index),
                          duration: 260.ms,
                        );
                      },
                    );
                  },
                ),
              ),
              BlocBuilder<FeedbackHistoryBloc, FeedbackHistoryState>(
                buildWhen: (previous, current) =>
                    previous.entries.length != current.entries.length,
                builder: (context, state) {
                  if (state.entries.isEmpty) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.screenGutter,
                      0,
                      AppSpacing.screenGutter,
                      AppSpacing.md,
                    ),
                    child: Text(
                      '${state.entries.length} report'
                      '${state.entries.length == 1 ? '' : 's'} shown',
                      style: theme.textTheme.labelSmall,
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, FeedbackEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this report?'),
        content: Text(
          entry.attachmentCount == 0
              ? 'The report from ${entry.submitter.name} will be removed. '
                    'This cannot be undone.'
              : 'The report from ${entry.submitter.name} and its '
                    '${entry.attachmentCount} attachment'
                    '${entry.attachmentCount == 1 ? '' : 's'} will be '
                    'removed, including the copies in your Downloads folder. '
                    'This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep it'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              minimumSize: const Size(0, 44),
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    context.read<FeedbackHistoryBloc>().add(
      FeedbackHistoryEntryDeleted(entry.id),
    );
  }
}

class _SearchAndFilters extends StatelessWidget {
  const _SearchAndFilters({required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<FeedbackHistoryBloc, FeedbackHistoryState>(
      buildWhen: (previous, current) =>
          previous.sort != current.sort ||
          previous.filter != current.filter ||
          previous.search != current.search,
      builder: (context, state) {
        final bloc = context.read<FeedbackHistoryBloc>();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: controller,
              textInputAction: TextInputAction.search,
              onChanged: (value) =>
                  bloc.add(FeedbackHistorySearchChanged(value)),
              decoration: InputDecoration(
                hintText: 'Search name, email or description',
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                suffixIcon: state.search.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          controller.clear();
                          bloc.add(const FeedbackHistorySearchChanged(''));
                        },
                      ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.md,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final filter in FeedbackFilter.values)
                    Padding(
                      padding: const EdgeInsets.only(right: AppSpacing.sm),
                      child: FilterChip(
                        label: Text(filter.label),
                        selected: state.filter == filter,
                        onSelected: (_) =>
                            bloc.add(FeedbackHistoryFilterChanged(filter)),
                      ),
                    ),
                  const SizedBox(width: AppSpacing.xs),
                  PopupMenuButton<FeedbackSort>(
                    tooltip: 'Sort order',
                    initialValue: state.sort,
                    onSelected: (sort) =>
                        bloc.add(FeedbackHistorySortChanged(sort)),
                    itemBuilder: (context) => [
                      for (final sort in FeedbackSort.values)
                        PopupMenuItem(value: sort, child: Text(sort.label)),
                    ],
                    child: Chip(
                      avatar: const Icon(Icons.sort_rounded, size: 16),
                      label: Text(state.sort.label),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ReportTile extends StatelessWidget {
  const _ReportTile({
    required this.entry,
    required this.isDeleting,
    required this.onOpen,
    required this.onDelete,
    super.key,
  });

  final FeedbackEntry entry;
  final bool isDeleting;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final date = DateFormat('d MMM yyyy, HH:mm').format(entry.createdAt);

    return Opacity(
      opacity: isDeleting ? 0.5 : 1,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: isDeleting ? null : onOpen,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: theme.colorScheme.primaryContainer,
                      child: Text(
                        _initialsOf(entry.submitter.name),
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            entry.submitter.name,
                            style: theme.textTheme.titleSmall,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(date, style: theme.textTheme.bodySmall),
                        ],
                      ),
                    ),
                    if (isDeleting)
                      const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2.2),
                      )
                    else
                      IconButton(
                        tooltip: 'Delete report',
                        onPressed: onDelete,
                        icon: const Icon(Icons.delete_outline_rounded),
                        style: IconButton.styleFrom(
                          foregroundColor: theme.colorScheme.error,
                          minimumSize: const Size(40, 40),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  entry.summary,
                  style: theme.textTheme.bodyMedium,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: AppSpacing.md),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: [
                    _MetaChip(
                      icon: Icons.attach_file_rounded,
                      label: entry.attachmentCount == 0
                          ? 'No attachments'
                          : '${entry.attachmentCount} attachment'
                                '${entry.attachmentCount == 1 ? '' : 's'}',
                    ),
                    _MetaChip(
                      icon: Icons.smartphone_rounded,
                      label: entry.device.shortLabel,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _initialsOf(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
        .toUpperCase();
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: AppSpacing.xs),
          Text(label, style: theme.textTheme.labelSmall),
        ],
      ),
    );
  }
}
