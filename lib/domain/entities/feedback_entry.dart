import 'package:equatable/equatable.dart';

import 'device_snapshot.dart';
import 'media_attachment.dart';
import 'submitter_details.dart';

/// One complete collected report: who submitted it, what they reported, which
/// device it happened on, which attachments came with it, and which device
/// owner collected it.
class FeedbackEntry extends Equatable {
  const FeedbackEntry({
    required this.id,
    required this.submitter,
    required this.description,
    required this.device,
    required this.ownerEmail,
    required this.createdAt,
    required this.attachments,
    this.ownerName,
  });

  final String id;
  final SubmitterDetails submitter;
  final String description;
  final DeviceSnapshot device;

  /// Captured at submission time so that the CSV stays accurate even if the
  /// owner later signs in with a different account.
  final String ownerEmail;
  final String? ownerName;

  final DateTime createdAt;
  final List<MediaAttachment> attachments;

  String get ownerCsvLabel {
    final name = ownerName?.trim();
    if (name == null || name.isEmpty) return ownerEmail;
    return '$name <$ownerEmail>';
  }

  /// Short, single-line summary used in the history list and as the
  /// `Bug/Issue` title in the CSV.
  String get summary {
    final collapsed = description.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (collapsed.length <= 80) return collapsed;
    return '${collapsed.substring(0, 77)}...';
  }

  int get attachmentCount => attachments.length;

  @override
  List<Object?> get props => [
    id,
    submitter,
    description,
    device,
    ownerEmail,
    ownerName,
    createdAt,
    attachments,
  ];
}
