import 'package:flutter_ble_scale/flutter_ble_scale.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const decoder = ScaleDecoder();

  test('reads the big-endian weight field and snapshots the payload', () {
    final bytes = [0xc0, 0x00, 0x1d, 0x4c];
    final measurement = decoder.tryDecode(bytes)!;
    bytes[2] = 0x00;

    expect(measurement.rawWeight, 7500);
    expect(measurement.weightKg, 75);
    expect(measurement.weightLb, closeTo(165.3467, 0.0001));
    expect(measurement.weightHex, '0x1D4C');
    expect(measurement.manufacturerDataHex, 'C0 00 1D 4C');
    expect(() => measurement.manufacturerData[2] = 0, throwsUnsupportedError);
  });

  test('reads a complete manufacturer advertising record', () {
    final measurement = decoder.tryDecode([5, 0xff, 0xc0, 0, 0, 1]);
    expect(measurement?.weightHex, '0x0001');
    expect(measurement?.weightKg, 0.01);
  });

  test('rejects unrelated bytes, invalid bytes, and truncated records', () {
    expect(decoder.tryDecode([]), isNull);
    expect(decoder.tryDecode([0xc0, 0, 1]), isNull);
    expect(decoder.tryDecode([0xc0, 0, -1, 0]), isNull);
    expect(decoder.tryDecode([0xc0, 0, 0, 256]), isNull);
    expect(decoder.tryDecode([0x10, 0xff, 0xc0, 0, 0, 1]), isNull);
    expect(decoder.tryDecode(List.filled(13, 0)), isNull);
  });

  test('reads offsets 11 and 12 only for the fixed-offset layout', () {
    const fixed = ScaleDecoder(format: ScalePacketFormat.fixedOffset);
    final bytes = [...List.filled(11, 0), 0x1d, 0x4c];

    expect(decoder.tryDecode(bytes), isNull);
    expect(fixed.tryDecode(bytes.sublist(0, 12)), isNull);
    expect(fixed.tryDecode(bytes)?.weightKg, 75);
  });
}
