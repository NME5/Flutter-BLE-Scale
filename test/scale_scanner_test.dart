import 'dart:typed_data';

import 'package:flutter_ble_scale/flutter_ble_scale.dart';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart'
    show FlutterReactiveBle;
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'keeps repeated readings and filters unrelated advertisements',
    () async {
      final scanner = ScaleScanner(
        ble: _FakeBle([
          _device('other', [0xc0, 0, 0x1d, 0x4c]),
          _device('scale', [0x00, 0x00]),
          _device('scale', [0xc0, 0, 0x1d, 0x4c]),
          _device('scale', [0xc0, 0, 0x1d, 0x4d]),
        ]),
      );

      final readings = await scanner.scanReadings(deviceId: 'scale').toList();
      expect(readings.map((reading) => reading.device.id), ['scale', 'scale']);
      expect(readings.map((reading) => reading.measurement.weightKg), [
        75,
        75.01,
      ]);
    },
  );

  test('requires a known device to scan using the fixed offsets', () {
    final scanner = ScaleScanner(ble: _FakeBle([]));
    const decoder = ScaleDecoder(format: ScalePacketFormat.fixedOffset);

    expect(() => scanner.scanReadings(decoder: decoder), throwsArgumentError);
  });
}

DiscoveredDevice _device(String id, List<int> bytes) => DiscoveredDevice(
  id: id,
  name: 'Test device',
  serviceData: const {},
  serviceUuids: const [],
  manufacturerData: Uint8List.fromList(bytes),
  rssi: -51,
  connectable: Connectable.unavailable,
);

class _FakeBle implements FlutterReactiveBle {
  _FakeBle(this.devices);

  final List<DiscoveredDevice> devices;

  @override
  Stream<DiscoveredDevice> scanForDevices({
    required List<Uuid> withServices,
    ScanMode scanMode = ScanMode.balanced,
    bool requireLocationServicesEnabled = true,
  }) => Stream.fromIterable(devices);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
