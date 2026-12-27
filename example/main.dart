import 'dart:io';

import 'package:flutter_ble_scale/scale_decoder.dart';

void main() {
  const decoder = ScaleDecoder();
  // The scanner displays the company ID separately. The MAC is illustrative.
  final reading = decoder.tryDecodePayload([
    0x19,
    0x19,
    0x17,
    0x70,
    0x0a,
    0x01,
    0x25,
    0x02,
    0x00,
    0x00,
    0x00,
    0x00,
    0x01,
  ]);
  if (reading == null) return;

  stdout.writeln('${reading.weightKg} kg (${reading.weightHex})');
  stdout.writeln('Completed: ${reading.isMeasurementComplete}');
  stdout.writeln('Scale: ${reading.deviceAddress}');
  stdout.writeln('Manufacturer data: ${reading.manufacturerDataHex}');
}
