import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../domain/entities/device_snapshot.dart';
import 'app_logger.dart';

/// Collects the device and app version context attached to a report.
///
/// Only make, model, OS and app version are read. No advertising id, no
/// Android id, no serial number and no IMEI: none of them help reproduce a
/// bug, and collecting them would be an unnecessary privacy cost.
class DeviceInfoService {
  DeviceInfoService({DeviceInfoPlugin? deviceInfo, required AppLogger logger})
    : _deviceInfo = deviceInfo ?? DeviceInfoPlugin(),
      _logger = logger;

  final DeviceInfoPlugin _deviceInfo;
  final AppLogger _logger;

  DeviceSnapshot? _cached;

  /// Never throws: a device that refuses to describe itself produces
  /// "Unknown" values rather than blocking a report from being filed.
  Future<DeviceSnapshot> currentSnapshot() async {
    final cached = _cached;
    if (cached != null) return cached;

    final appVersion = await _appVersion();
    DeviceSnapshot snapshot;
    try {
      if (Platform.isAndroid) {
        final info = await _deviceInfo.androidInfo;
        snapshot = DeviceSnapshot(
          manufacturer: _orUnknown(info.manufacturer),
          model: _orUnknown(info.model),
          operatingSystem: 'Android',
          osVersion:
              '${_orUnknown(info.version.release)} '
              '(API ${info.version.sdkInt})',
          appVersion: appVersion,
        );
      } else if (Platform.isIOS) {
        final info = await _deviceInfo.iosInfo;
        snapshot = DeviceSnapshot(
          manufacturer: 'Apple',
          model: _orUnknown(info.utsname.machine),
          operatingSystem: _orUnknown(info.systemName),
          osVersion: _orUnknown(info.systemVersion),
          appVersion: appVersion,
        );
      } else {
        snapshot = DeviceSnapshot(
          manufacturer: _orUnknown(Platform.operatingSystem),
          model: 'Unknown',
          operatingSystem: _orUnknown(Platform.operatingSystem),
          osVersion: _orUnknown(Platform.operatingSystemVersion),
          appVersion: appVersion,
        );
      }
    } on Object catch (error, stackTrace) {
      _logger.warning('Could not read device information: $error');
      _logger.debug(stackTrace);
      snapshot = DeviceSnapshot(
        manufacturer: 'Unknown',
        model: 'Unknown',
        operatingSystem: _orUnknown(Platform.operatingSystem),
        osVersion: 'Unknown',
        appVersion: appVersion,
      );
    }

    _cached = snapshot;
    return snapshot;
  }

  Future<String> _appVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      return '${info.version} (${info.buildNumber})';
    } on Object catch (error) {
      _logger.warning('Could not read package information: $error');
      return 'Unknown';
    }
  }

  static String _orUnknown(String? value) {
    final trimmed = value?.trim();
    return (trimmed == null || trimmed.isEmpty) ? 'Unknown' : trimmed;
  }
}
