import '../../app/configuration/app_config.dart';
import '../../core/errors/failures.dart';
import '../../core/utils/result.dart';
import '../../data/services/media_file_service.dart';
import '../../data/services/media_picker_service.dart';
import '../entities/media_attachment.dart';

/// What came back from one attach attempt.
class AttachMediaOutcome {
  const AttachMediaOutcome({
    required this.attached,
    this.rejected = const [],
    this.cancelled = false,
  });

  final List<MediaAttachment> attached;

  /// Per-file reasons for anything that was picked but not accepted, so the UI
  /// can explain exactly what was wrong instead of failing the whole batch.
  final List<String> rejected;

  final bool cancelled;
}

/// Picks media, validates it and copies it into private storage.
class AttachMedia {
  const AttachMedia({
    required MediaPickerService pickerService,
    required MediaFileService fileService,
    DateTime Function()? clock,
  }) : _picker = pickerService,
       _files = fileService,
       _now = clock ?? DateTime.now;

  final MediaPickerService _picker;
  final MediaFileService _files;
  final DateTime Function() _now;

  Future<Result<AttachMediaOutcome>> call({
    required MediaType type,
    required MediaPickSource source,
    required List<MediaAttachment> existing,
  }) async {
    final remaining = AppConfig.maxAttachmentsPerReport - existing.length;
    if (remaining <= 0) {
      return Result.failure(
        ValidationFailure(
          'You can attach up to ${AppConfig.maxAttachmentsPerReport} files '
          'per report.',
        ),
      );
    }

    final picked = switch (type) {
      MediaType.image => await _picker.pickImages(
        source: source,
        remainingSlots: remaining,
      ),
      MediaType.video => await _picker.pickVideo(source: source),
    };
    if (picked.isFailure) return Result.failure(picked.failureOrNull!);

    final paths = picked.valueOrNull!;
    if (paths.isEmpty) {
      return const Result.success(
        AttachMediaOutcome(attached: [], cancelled: true),
      );
    }

    final attached = <MediaAttachment>[];
    final rejected = <String>[];

    for (final path in paths.take(remaining)) {
      final result = await _files.persistPickedFile(
        sourcePath: path,
        expectedType: type,
        now: _now(),
      );

      await result.fold((attachment) async {
        // Same bytes picked twice: drop the second copy rather than storing
        // the file and the row twice.
        final duplicate = _findDuplicate([
          ...existing,
          ...attached,
        ], attachment);
        if (duplicate != null) {
          await _files.deletePrivateCopy(attachment.privatePath);
          rejected.add('That ${type.label.toLowerCase()} is already attached.');
        } else {
          attached.add(attachment);
        }
      }, (failure) async => rejected.add(failure.message));
    }

    if (paths.length > remaining) {
      rejected.add(
        'Only $remaining more file${remaining == 1 ? '' : 's'} could be '
        'added (limit ${AppConfig.maxAttachmentsPerReport}).',
      );
    }

    if (attached.isEmpty && rejected.isNotEmpty) {
      return Result.failure(StorageFailure(rejected.first));
    }
    return Result.success(
      AttachMediaOutcome(attached: attached, rejected: rejected),
    );
  }

  /// Removes an attachment and its private file.
  Future<void> discard(MediaAttachment attachment) {
    return _files.deletePrivateCopy(attachment.privatePath);
  }

  /// Removes every private file for a draft that was abandoned.
  Future<void> discardAll(Iterable<MediaAttachment> attachments) {
    return _files.deletePrivateCopies(
      attachments.map((attachment) => attachment.privatePath),
    );
  }

  /// Compares content fingerprints, falling back to length and media type
  /// when a fingerprint could not be computed.
  static MediaAttachment? _findDuplicate(
    List<MediaAttachment> existing,
    MediaAttachment candidate,
  ) {
    for (final attachment in existing) {
      final a = attachment.contentFingerprint;
      final b = candidate.contentFingerprint;
      if (a != null && b != null) {
        if (a == b) return attachment;
        continue;
      }
      if (attachment.sizeBytes == candidate.sizeBytes &&
          attachment.type == candidate.type) {
        return attachment;
      }
    }
    return null;
  }
}
