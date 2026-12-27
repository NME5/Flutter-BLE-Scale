import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';

import 'scale_decoder.dart';

/// A decoded measurement and the BLE scan result that carried it.
final class ScaleReading {
  /// Creates a reading from a device and its decoded measurement.
  const ScaleReading({required this.device, required this.measurement});

  /// The discovered device, including its ID, advertised name, and RSSI.
  final DiscoveredDevice device;

  /// The weight and raw manufacturer data.
  final ScaleMeasurement measurement;
}

/// Scans nearby BLE advertisements without connecting to devices.
final class ScaleScanner {
  /// Creates a scanner using Flutter Reactive BLE.
  ScaleScanner({FlutterReactiveBle? ble}) : _ble = ble ?? FlutterReactiveBle();

  final FlutterReactiveBle _ble;

  /// Emits adapter status changes, including permission and availability state.
  Stream<BleStatus> get status => _ble.statusStream;

  /// Emits nearby devices, including repeated advertisements from each device.
  /// Cancel the subscription to stop scanning.
  Stream<DiscoveredDevice> scanDevices() => _ble.scanForDevices(
    withServices: const [],
    scanMode: ScanMode.lowLatency,
    requireLocationServicesEnabled: false,
  );

  /// Emits decoded readings. [deviceId] limits results to a known device.
  ///
  /// The fixed-offset layout requires [deviceId] because it has no signature.
  /// Cancel the subscription to stop scanning.
  Stream<ScaleReading> scanReadings({
    String? deviceId,
    ScaleDecoder decoder = const ScaleDecoder(),
  }) {
    if (decoder.format == ScalePacketFormat.fixedOffset &&
        (deviceId == null || deviceId.isEmpty)) {
      throw ArgumentError('The fixed-offset layout requires a device ID.');
    }

    return scanDevices()
        .where((device) => deviceId == null || device.id == deviceId)
        .expand((device) {
          final measurement = decoder.tryDecode(device.manufacturerData);
          return [
            if (measurement != null)
              ScaleReading(device: device, measurement: measurement),
          ];
        });
  }
}
