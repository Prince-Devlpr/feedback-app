import 'dart:io';

import 'package:media_store_plus/media_store_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../app/configuration/app_config.dart';
import '../../core/errors/failures.dart';
import '../../core/services/app_logger.dart';
import '../../core/services/permission_service.dart';
import '../../core/utils/result.dart';

enum PublicFolder {
  media,
  exports;

  /// Path relative to the public `Download` directory.
  String get relativePath => switch (this) {
    PublicFolder.media => p.join(
      AppConfig.publicFolderName,
      AppConfig.publicMediaFolder,
    ),
    PublicFolder.exports => p.join(
      AppConfig.publicFolderName,
      AppConfig.publicExportFolder,
    ),
  };

  String get displayPath => switch (this) {
    PublicFolder.media =>
      'Download/${AppConfig.publicFolderName}/${AppConfig.publicMediaFolder}',
    PublicFolder.exports =>
      'Download/${AppConfig.publicFolderName}/${AppConfig.publicExportFolder}',
  };
}

/// Where a file ended up in public storage.
class PublicFileLocation {
  const PublicFileLocation({
    required this.uri,
    required this.fileName,
    required this.displayPath,
  });

  final String uri;

  /// The effective name. MediaStore appends a suffix on a name clash, so this
  /// can differ from the requested name; storing it is what makes a later
  /// delete reliable.
  final String fileName;

  /// Human readable location, shown to the owner after a successful write.
  final String displayPath;
}

/// Writes copies of media and CSV exports into the user-visible `Download`
/// folder, which the assignment requires.
///
/// Android uses MediaStore, so nothing is written through a raw path on API 30
/// and above and no broad storage permission is requested. `Download` is used
/// rather than `Pictures`/`DCIM` on purpose: files placed in the media
/// collections show up in the gallery alongside personal photos, and feedback
/// attachments from other people do not belong there.
///
/// iOS has no MediaStore. The documented equivalent is the app's `Documents`
/// directory, which the Files app exposes (see `UISupportsDocumentBrowser` in
/// `Info.plist`) and which the share sheet can export from.
///
/// Every method reports failure instead of throwing: a public copy is a
/// convenience on top of the private copy, so losing it must never lose an
/// attachment or block a submission.
class PublicStorageService {
  PublicStorageService({
    required AppLogger logger,
    required PermissionService permissionService,
    MediaStore? mediaStore,
  }) : _logger = logger,
       _permissions = permissionService,
       _mediaStore = mediaStore ?? MediaStore();

  final AppLogger _logger;
  final PermissionService _permissions;
  final MediaStore _mediaStore;

  bool _initialised = false;

  /// Must run once before any other method. Safe to call more than once.
  Future<void> initialize() async {
    if (_initialised || !Platform.isAndroid) {
      _initialised = true;
      return;
    }
    try {
      MediaStore.appFolder = AppConfig.publicFolderName;
      await MediaStore.ensureInitialized();
      _initialised = true;
    } on Object catch (error, stackTrace) {
      _logger.error(
        'MediaStore initialisation failed',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  bool get isSupported => Platform.isAndroid || Platform.isIOS;

  /// Copies [sourcePath] into the public folder under [fileName].
  Future<Result<PublicFileLocation>> savePublicCopy({
    required String sourcePath,
    required String fileName,
    required PublicFolder folder,
  }) async {
    if (!await File(sourcePath).exists()) {
      return const Result.failure(
        PublicStorageFailure('The file to copy no longer exists.'),
      );
    }

    if (Platform.isAndroid) {
      return _saveWithMediaStore(
        sourcePath: sourcePath,
        fileName: fileName,
        folder: folder,
      );
    }
    if (Platform.isIOS) {
      return _saveToDocuments(
        sourcePath: sourcePath,
        fileName: fileName,
        folder: folder,
      );
    }
    return const Result.failure(
      PublicStorageFailure(
        'Saving to a shared folder is not supported on this platform.',
      ),
    );
  }

  Future<Result<PublicFileLocation>> _saveWithMediaStore({
    required String sourcePath,
    required String fileName,
    required PublicFolder folder,
  }) async {
    await initialize();
    if (!_initialised) {
      return const Result.failure(
        PublicStorageFailure(
          'Shared storage is unavailable, so no copy was saved to Downloads.',
        ),
      );
    }

    final permission = await _permissions.ensurePublicDownloadWriteAccess();
    if (permission.isFailure) {
      final failure = permission.failureOrNull!;
      return Result.failure(
        PublicStorageFailure(failure.message, debugDetail: failure.debugDetail),
      );
    }

    // MediaStore copies from a temporary file and deletes it afterwards, so a
    // throwaway copy is handed over instead of the private original. The temp
    // file is named exactly as the public file should be, because the plugin
    // takes the name from the path it is given.
    String? tempPath;
    try {
      final tempDir = await getTemporaryDirectory();
      final stagingDir = Directory(p.join(tempDir.path, 'public_staging'));
      if (!await stagingDir.exists()) {
        await stagingDir.create(recursive: true);
      }
      tempPath = p.join(stagingDir.path, fileName);
      await File(sourcePath).copy(tempPath);

      final info = await _mediaStore.saveFile(
        tempFilePath: tempPath,
        dirType: DirType.download,
        dirName: DirName.download,
        relativePath: folder.relativePath,
      );

      if (info == null) {
        return const Result.failure(
          PublicStorageFailure(
            'The copy to Downloads was refused by the system.',
          ),
        );
      }
      if (info.isDuplicated) {
        _logger.info('MediaStore stored the file as "${info.name}".');
      }
      return Result.success(
        PublicFileLocation(
          uri: info.uri.toString(),
          fileName: info.name,
          displayPath: folder.displayPath,
        ),
      );
    } on Object catch (error, stackTrace) {
      _logger.error(
        'Writing to the public Download folder failed',
        error: error,
        stackTrace: stackTrace,
      );
      return const Result.failure(
        PublicStorageFailure(
          'Could not save a copy to Downloads. The file is still stored '
          'inside the app.',
        ),
      );
    } finally {
      if (tempPath != null) await _deleteQuietly(tempPath);
    }
  }

  /// iOS equivalent: the app's `Documents` directory, reachable from the Files
  /// app and exportable through the share sheet.
  Future<Result<PublicFileLocation>> _saveToDocuments({
    required String sourcePath,
    required String fileName,
    required PublicFolder folder,
  }) async {
    try {
      final documents = await getApplicationDocumentsDirectory();
      final target = Directory(p.join(documents.path, folder.relativePath));
      if (!await target.exists()) await target.create(recursive: true);

      var destination = p.join(target.path, fileName);
      if (!p.isWithin(target.path, destination)) {
        return const Result.failure(
          PublicStorageFailure('That file name cannot be used.'),
        );
      }
      // Never overwrite an existing export or copy.
      var attempt = 1;
      while (await File(destination).exists()) {
        final base = p.basenameWithoutExtension(fileName);
        final ext = p.extension(fileName);
        destination = p.join(target.path, '$base ($attempt)$ext');
        attempt++;
      }

      await File(sourcePath).copy(destination);
      return Result.success(
        PublicFileLocation(
          uri: Uri.file(destination).toString(),
          fileName: p.basename(destination),
          displayPath:
              'Files app › Feedback Collector › ${folder.relativePath}',
        ),
      );
    } on Object catch (error, stackTrace) {
      _logger.error(
        'Writing to the Documents directory failed',
        error: error,
        stackTrace: stackTrace,
      );
      return const Result.failure(
        PublicStorageFailure(
          'Could not save a shared copy. The file is still stored inside the '
          'app.',
        ),
      );
    }
  }

  /// Removes a public copy. Returns true when the file is gone afterwards.
  Future<bool> deletePublicCopy({
    required String fileName,
    required PublicFolder folder,
  }) async {
    try {
      if (Platform.isAndroid) {
        await initialize();
        if (!_initialised) return false;
        return await _mediaStore.deleteFile(
          fileName: fileName,
          dirType: DirType.download,
          dirName: DirName.download,
          relativePath: folder.relativePath,
        );
      }
      if (Platform.isIOS) {
        final documents = await getApplicationDocumentsDirectory();
        final path = p.join(documents.path, folder.relativePath, fileName);
        await _deleteQuietly(path);
        return !await File(path).exists();
      }
      return false;
    } on Object catch (error) {
      // A copy the user already deleted from Downloads throws here; that is
      // the outcome we wanted, so it is logged and not surfaced.
      _logger.warning('Could not delete a public copy: $error');
      return false;
    }
  }

  Future<void> _deleteQuietly(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } on Object catch (error) {
      _logger.warning('Could not delete a temporary file: $error');
    }
  }
}
