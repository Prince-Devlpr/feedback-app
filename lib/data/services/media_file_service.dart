import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../../app/configuration/app_config.dart';
import '../../core/errors/failures.dart';
import '../../core/services/app_logger.dart';
import '../../core/utils/result.dart';
import '../../domain/entities/media_attachment.dart';
import 'file_signature.dart';

/// Owns the app-private copy of every attachment.
///
/// A picker hands back a path in a cache directory that the system is free to
/// delete at any time, so each selected file is copied into
/// `<application support>/media/` before it is recorded. That private copy is
/// the source of truth for the whole app; the copy in the public `Download`
/// folder is a convenience written by `PublicStorageService`.
///
/// Names are generated (UUID + validated extension) rather than taken from the
/// picked file, which removes path traversal, overwriting and encoding issues
/// in one step.
class MediaFileService {
  MediaFileService({
    required AppLogger logger,
    Uuid? uuid,
    Future<Directory> Function()? supportDirectory,
  }) : _logger = logger,
       _uuid = uuid ?? const Uuid(),
       _supportDirectory = supportDirectory ?? getApplicationSupportDirectory;

  final AppLogger _logger;
  final Uuid _uuid;
  final Future<Directory> Function() _supportDirectory;

  static const String _mediaFolder = 'media';

  Future<Directory> mediaDirectory() async {
    final support = await _supportDirectory();
    final dir = Directory(p.join(support.path, _mediaFolder));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// Validates a picked file and copies it into private storage.
  ///
  /// Validation order matters: size is checked before the file is read so a
  /// huge file is never loaded, and the content signature is checked before
  /// anything is copied so a rejected file never lands in app storage.
  Future<Result<MediaAttachment>> persistPickedFile({
    required String sourcePath,
    required MediaType expectedType,
    required DateTime now,
  }) async {
    final source = File(sourcePath);

    final int length;
    try {
      if (!await source.exists()) {
        return const Result.failure(
          StorageFailure('That file is no longer available.'),
        );
      }
      length = await source.length();
    } on FileSystemException catch (error) {
      _logger.warning('Could not read a picked file: ${error.osError}');
      return const Result.failure(
        StorageFailure('That file could not be read.'),
      );
    }

    if (length <= 0) {
      return const Result.failure(StorageFailure('That file is empty.'));
    }
    if (length > AppConfig.maxAttachmentBytes) {
      final limit = AppConfig.maxAttachmentBytes ~/ (1024 * 1024);
      return Result.failure(
        StorageFailure('Attachments must be $limit MB or smaller.'),
      );
    }

    final extension = FileSignature.normalisedExtension(p.basename(sourcePath));
    if (extension.isEmpty ||
        !FileSignature.isAllowedExtension(extension, expectedType)) {
      return Result.failure(
        StorageFailure(
          expectedType == MediaType.image
              ? 'Pick a JPG, PNG, GIF, WEBP, HEIC or BMP image.'
              : 'Pick an MP4, MOV, M4V, 3GP, WEBM, MKV or AVI video.',
        ),
      );
    }

    final Uint8List head;
    try {
      final handle = await source.open();
      try {
        head = await handle.read(FileSignature.probeLength);
      } finally {
        await handle.close();
      }
    } on FileSystemException catch (error) {
      _logger.warning('Could not inspect a picked file: ${error.osError}');
      return const Result.failure(
        StorageFailure('That file could not be read.'),
      );
    }

    final detected = FileSignature.detect(head);
    if (detected == null) {
      return const Result.failure(
        StorageFailure('That file is not a supported image or video.'),
      );
    }
    if (detected != expectedType) {
      return Result.failure(
        StorageFailure(
          'That file is a ${detected.label.toLowerCase()}, not a '
          '${expectedType.label.toLowerCase()}.',
        ),
      );
    }

    final id = _uuid.v4();
    final fileName = '$id.$extension';

    try {
      final directory = await mediaDirectory();
      final destination = p.join(directory.path, fileName);

      // Belt and braces: the name is generated, but verify the resolved path
      // really is inside the media directory before writing to it.
      if (!p.isWithin(directory.path, destination)) {
        _logger.error('Refused a media path outside the media directory.');
        return const Result.failure(
          StorageFailure('That file could not be saved.'),
        );
      }

      await source.copy(destination);
      final written = await File(destination).length();
      if (written != length) {
        await _deleteQuietly(destination);
        return const Result.failure(
          StorageFailure('The file was not copied completely. Try again.'),
        );
      }

      return Result.success(
        MediaAttachment(
          id: id,
          privatePath: destination,
          fileName: fileName,
          type: expectedType,
          sizeBytes: length,
          createdAt: now,
          contentFingerprint: await contentFingerprint(destination, length),
        ),
      );
    } on FileSystemException catch (error, stackTrace) {
      _logger.error(
        'Copying an attachment into private storage failed',
        error: error.osError,
        stackTrace: stackTrace,
      );
      final isSpace =
          (error.osError?.errorCode ?? 0) == 28 ||
          (error.osError?.message ?? '').toLowerCase().contains('space');
      return Result.failure(
        StorageFailure(
          isSpace
              ? 'There is not enough space on this device to attach that file.'
              : 'That file could not be saved. Try again.',
        ),
      );
    }
  }

  /// A cheap content digest used to recognise the same file being attached
  /// twice.
  ///
  /// FNV-1a over the first [fingerprintBytes] of the file, combined with the
  /// total length. This is deliberately not a cryptographic hash: nothing
  /// security relevant depends on it, and reading a whole 50 MB video to
  /// de-duplicate a picker selection would be a poor trade. Two different
  /// media files sharing both a length and a quarter-megabyte prefix is not a
  /// case worth more code than this.
  ///
  /// Returns null when the file cannot be read, in which case the caller falls
  /// back to comparing length and media type.
  static const int fingerprintBytes = 256 * 1024;

  Future<String?> contentFingerprint(String path, int length) async {
    try {
      final handle = await File(path).open();
      try {
        final bytes = await handle.read(fingerprintBytes);
        var hash = 0x811c9dc5;
        for (final byte in bytes) {
          hash ^= byte;
          hash = (hash * 0x01000193) & 0xFFFFFFFF;
        }
        return '$length-${hash.toRadixString(16)}';
      } finally {
        await handle.close();
      }
    } on Object catch (error) {
      _logger.warning('Could not fingerprint a media file: $error');
      return null;
    }
  }

  Future<bool> fileExists(String path) {
    try {
      return File(path).exists();
    } on Object {
      return Future.value(false);
    }
  }

  /// Deletes the private copy. Never throws: a file that is already gone is
  /// the desired end state.
  Future<void> deletePrivateCopy(String path) => _deleteQuietly(path);

  Future<void> deletePrivateCopies(Iterable<String> paths) async {
    for (final path in paths) {
      await _deleteQuietly(path);
    }
  }

  /// Removes files in the private media folder that no database row points at.
  ///
  /// Called after a delete and on startup, so an interrupted submission or a
  /// failed transaction cannot leave media behind forever.
  Future<int> removeOrphans(Set<String> knownFileNames) async {
    try {
      final directory = await mediaDirectory();
      var removed = 0;
      await for (final entity in directory.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = p.basename(entity.path);
        if (!knownFileNames.contains(name)) {
          await _deleteQuietly(entity.path);
          removed++;
        }
      }
      if (removed > 0) {
        _logger.info('Removed $removed orphaned media file(s).');
      }
      return removed;
    } on Object catch (error) {
      _logger.warning('Orphan media cleanup failed: $error');
      return 0;
    }
  }

  Future<void> _deleteQuietly(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } on Object catch (error) {
      _logger.warning('Could not delete a media file: $error');
    }
  }
}
