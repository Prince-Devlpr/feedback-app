import 'package:image_picker/image_picker.dart';

import '../../core/errors/failures.dart';
import '../../core/services/app_logger.dart';
import '../../core/utils/result.dart';

enum MediaPickSource { gallery, camera }

/// Thin wrapper around `image_picker`.
///
/// Exists so that the BLoC never touches a plugin directly and so that
/// cancellation — which the plugin reports as a null result — becomes an
/// explicit, testable outcome rather than a silent no-op.
///
/// On Android 13 and newer this reaches the system photo picker, which returns
/// only the items the user selected and therefore needs no media read
/// permission at all.
class MediaPickerService {
  MediaPickerService({ImagePicker? picker, required AppLogger logger})
    : _picker = picker ?? ImagePicker(),
      _logger = logger;

  final ImagePicker _picker;
  final AppLogger _logger;

  /// Returns the picked paths, or an empty list when the user cancelled.
  Future<Result<List<String>>> pickImages({
    required MediaPickSource source,
    int remainingSlots = 1,
  }) async {
    try {
      if (source == MediaPickSource.camera || remainingSlots <= 1) {
        final file = await _picker.pickImage(
          source: source == MediaPickSource.camera
              ? ImageSource.camera
              : ImageSource.gallery,
          // Keeps a 108MP phone photo from becoming a 20 MB attachment while
          // staying far above the resolution a screenshot needs.
          maxWidth: 2560,
          maxHeight: 2560,
          imageQuality: 88,
        );
        return Result.success(file == null ? const [] : [file.path]);
      }

      final files = await _picker.pickMultiImage(
        limit: remainingSlots,
        maxWidth: 2560,
        maxHeight: 2560,
        imageQuality: 88,
      );
      return Result.success(files.map((file) => file.path).toList());
    } on Object catch (error, stackTrace) {
      return Result.failure(_mapError(error, stackTrace, 'image'));
    }
  }

  Future<Result<List<String>>> pickVideo({
    required MediaPickSource source,
  }) async {
    try {
      final file = await _picker.pickVideo(
        source: source == MediaPickSource.camera
            ? ImageSource.camera
            : ImageSource.gallery,
        maxDuration: const Duration(minutes: 3),
      );
      return Result.success(file == null ? const [] : [file.path]);
    } on Object catch (error, stackTrace) {
      return Result.failure(_mapError(error, stackTrace, 'video'));
    }
  }

  Failure _mapError(Object error, StackTrace stackTrace, String kind) {
    final text = error.toString().toLowerCase();
    if (text.contains('camera_access_denied') ||
        text.contains('photo_access_denied') ||
        text.contains('denied')) {
      _logger.warning('Media picker access denied for $kind.');
      return const PermissionFailure(
        'Access was denied, so nothing could be attached. You can allow it '
        'in system settings.',
        permanentlyDenied: true,
      );
    }
    if (text.contains('no_available_camera') || text.contains('camera_error')) {
      _logger.warning('Camera unavailable: $error');
      return const StorageFailure('No camera is available on this device.');
    }
    _logger.error(
      'Picking a $kind failed',
      error: error,
      stackTrace: stackTrace,
    );
    return StorageFailure('That $kind could not be opened. Please try again.');
  }
}
