import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_spacing.dart';
import '../../../config/dependency_injection.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/utils/result.dart';
import '../../../domain/entities/feedback_entry.dart';
import '../../../domain/entities/media_attachment.dart';
import '../../../domain/repositories/feedback_repository.dart';
import '../../../shared/widgets/common_widgets.dart';
import '../../media_collection/presentation/widgets/attachment_card.dart';

/// One report in full, with its attachments.
class ReportDetailPage extends StatefulWidget {
  const ReportDetailPage({required this.reportId, super.key});

  final String reportId;

  @override
  State<ReportDetailPage> createState() => _ReportDetailPageState();
}

class _ReportDetailPageState extends State<ReportDetailPage> {
  late Future<Result<FeedbackEntry?>> _future;

  @override
  void initState() {
    super.initState();
    // Read through the repository, which enforces the authorisation check, so
    // a deep link to a report id cannot read the database unauthenticated.
    _future = sl<FeedbackRepository>().findById(widget.reportId);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Report details')),
      body: SafeArea(
        top: false,
        child: FutureBuilder<Result<FeedbackEntry?>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(
                child: CircularProgressIndicator(strokeWidth: 2.6),
              );
            }

            final result = snapshot.data;
            if (result == null || result.isFailure) {
              return EmptyState(
                icon: Icons.error_outline_rounded,
                title: 'Could not load the report',
                message:
                    result?.failureOrNull?.message ??
                    'Something went wrong reading the database.',
              );
            }

            final entry = result.valueOrNull;
            if (entry == null) {
              return const EmptyState(
                icon: Icons.search_off_rounded,
                title: 'Report not found',
                message: 'It may have been deleted from this device.',
              );
            }

            return _ReportBody(entry: entry);
          },
        ),
      ),
    );
  }
}

class _ReportBody extends StatelessWidget {
  const _ReportBody({required this.entry});

  final FeedbackEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screenGutter,
        AppSpacing.sm,
        AppSpacing.screenGutter,
        AppSpacing.xxl,
      ),
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Submitter', style: theme.textTheme.titleSmall),
              const SizedBox(height: AppSpacing.md),
              InfoRows(
                entries: [
                  ('Name', entry.submitter.name),
                  ('Email', entry.submitter.email),
                  ('Contact', entry.submitter.contact),
                  (
                    'Submitted',
                    DateFormat('d MMMM yyyy, HH:mm').format(entry.createdAt),
                  ),
                  ('Collected by', entry.ownerCsvLabel),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text('Issue', style: theme.textTheme.titleSmall),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Copy description',
                    visualDensity: VisualDensity.compact,
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: entry.description),
                      );
                      if (context.mounted) {
                        sl<NotificationService>().info(
                          context,
                          'Description copied.',
                        );
                      }
                    },
                    icon: const Icon(Icons.copy_rounded, size: 18),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              SelectableText(
                entry.description,
                style: theme.textTheme.bodyMedium,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Device', style: theme.textTheme.titleSmall),
              const SizedBox(height: AppSpacing.md),
              InfoRows(
                entries: [
                  ('Manufacturer', entry.device.manufacturer),
                  ('Model', entry.device.model),
                  ('Operating system', entry.device.operatingSystem),
                  ('OS version', entry.device.osVersion),
                  ('App version', entry.device.appVersion),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Padding(
          padding: const EdgeInsets.only(left: AppSpacing.xs),
          child: Text(
            entry.attachmentCount == 0
                ? 'Attachments'
                : 'Attachments (${entry.attachmentCount})',
            style: theme.textTheme.titleSmall,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        if (entry.attachments.isEmpty)
          AppCard(
            child: Row(
              children: [
                Icon(
                  Icons.attach_file_rounded,
                  size: 18,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    'No files were attached to this report.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          )
        else
          for (final attachment in entry.attachments)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: AttachmentCard(
                attachment: attachment,
                onTap: () => _previewAttachment(context, attachment),
              ),
            ),
      ],
    );
  }

  Future<void> _previewAttachment(
    BuildContext context,
    MediaAttachment attachment,
  ) async {
    // A file the owner deleted from Downloads, or that the system removed, is
    // reported plainly instead of opening an empty viewer.
    final exists = await File(attachment.privatePath).exists();
    if (!context.mounted) return;
    if (!exists) {
      sl<NotificationService>().warning(
        context,
        'That file is no longer on this device.',
      );
      return;
    }

    if (attachment.type == MediaType.video) {
      sl<NotificationService>().info(
        context,
        'Open the copy in '
        '${attachment.publicFileName == null ? 'the app folder' : 'Downloads'} '
        'to play this video.',
      );
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        insetPadding: const EdgeInsets.all(AppSpacing.lg),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // InteractiveViewer so a screenshot of small text can be read.
            InteractiveViewer(
              maxScale: 4,
              child: Image.file(
                File(attachment.privatePath),
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) => const Padding(
                  padding: EdgeInsets.all(AppSpacing.xl),
                  child: Text('That image could not be displayed.'),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Close'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
