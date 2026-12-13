import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:permission_handler/permission_handler.dart';

import '../errors/failures.dart';
import '../utils/result.dart';
import 'app_logger.dart';

/// Requests the few permissions this app actually needs, and nothing else.
///
/// The picker used for attachments is the system photo picker, which hands
/// back a single file the user chose and needs no media read permission on
/// modern Android or on iOS. Writing into `Download` through MediaStore needs
/// no permission from API 30 onwards either. The only case left is Android 9
/// and older, where a direct file write requires `WRITE_EXTERNAL_STORAGE`;
/// that permission is declared with `maxSdkVersion="29"` so it disappears on
/// newer systems.
class PermissionService {
  PermissionService({DeviceInfoPlugin? deviceInfo, required AppLogger logger})
    : _deviceInfo = deviceInfo ?? DeviceInfoPlugin(),
      _logger = logger;

  final DeviceInfoPlugin _deviceInfo;
  final AppLogger _logger;

  int? _androidSdk;

  Future<int> androidSdkInt() async {
    if (!Platform.isAndroid) return 0;
    final cached = _androidSdk;
    if (cached != null) return cached;
    try {
      final info = await _deviceInfo.androidInfo;
      return _androidSdk = info.version.sdkInt;
    } on Object catch (error) {
      _logger.warning('Could not read the Android SDK level: $error');
      // Assume a modern system: that path asks for no storage permission.
      return _androidSdk = 30;
    }
  }

  /// Ensures the app may write into the public `Download` folder.
  ///
  /// A success does not mean a permission was granted — on most devices it
  /// means none was needed.
  Future<Result<void>> ensurePublicDownloadWriteAccess() async {
    if (!Platform.isAndroid) return const Result.success(null);

    final sdk = await androidSdkInt();
    if (sdk >= 30) {
      // Scoped storage: MediaStore inserts into Download without permission.
      return const Result.success(null);
    }

    try {
      var status = await Permission.storage.status;
      if (status.isGranted) return const Result.success(null);
      if (status.isPermanentlyDenied) {
        return const Result.failure(
          PermissionFailure(
            'Storage access is turned off for this app, so copies cannot be '
            'saved to Downloads. You can allow it in system settings.',
            permanentlyDenied: true,
          ),
        );
      }
      status = await Permission.storage.request();
      if (status.isGranted) return const Result.success(null);
      return Result.failure(
        PermissionFailure(
          'Without storage access, files cannot be saved to Downloads. They '
          'are still stored safely inside the app.',
          permanentlyDenied: status.isPermanentlyDenied,
        ),
      );
    } on Object catch (error, stackTrace) {
      _logger.error(
        'Storage permission request failed',
        error: error,
        stackTrace: stackTrace,
      );
      return const Result.failure(
        PermissionFailure('Could not check storage access on this device.'),
      );
    }
  }

  Future<bool> openSystemSettings() => openAppSettings();
}
