import 'package:equatable/equatable.dart';

/// Non-identifying information about the device the issue was observed on.
///
/// Deliberately limited to make/model/OS/app version — no advertising id, no
/// serial number, no IMEI and no Android id, because none of those are needed
/// to reproduce a bug.
class DeviceSnapshot extends Equatable {
  const DeviceSnapshot({
    required this.manufacturer,
    required this.model,
    required this.operatingSystem,
    required this.osVersion,
    required this.appVersion,
  });

  const DeviceSnapshot.unknown()
    : manufacturer = 'Unknown',
      model = 'Unknown',
      operatingSystem = 'Unknown',
      osVersion = 'Unknown',
      appVersion = 'Unknown';

  final String manufacturer;
  final String model;
  final String operatingSystem;
  final String osVersion;
  final String appVersion;

  String get shortLabel => '$manufacturer $model';

  /// Multi-line label used for the CSV `User Device` column.
  String get csvLabel =>
      'Manufacturer: $manufacturer\n'
      'Model: $model\n'
      'OS: $operatingSystem $osVersion\n'
      'App version: $appVersion';

  @override
  List<Object?> get props => [
    manufacturer,
    model,
    operatingSystem,
    osVersion,
    appVersion,
  ];
}
