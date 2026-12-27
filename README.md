# Flutter BLE Scale

Use `flutter_ble_scale` to read weight from a Bluetooth Low Energy (BLE) scale in a Flutter app on Android or iOS. It decodes manufacturer data in BLE advertisements, so you can follow a live measurement and detect when weighing finishes without pairing or connecting.

[pub.dev](https://pub.dev/packages/flutter_ble_scale) · [API reference](https://pub.dev/documentation/flutter_ble_scale/latest/) · [GitHub](https://github.com/NME5/Flutter-BLE-Scale) · [MIT license](https://github.com/NME5/Flutter-BLE-Scale/blob/master/LICENSE)

## Will my scale work?

Check **Manufacturer Data** in a BLE scanner while the scale is awake. The default decoder looks for a two-byte prefix starting with `C0`. Some scanners show these two bytes separately as the company ID.

Here is a completed **64.25 kg** reading with an illustrative MAC address.

```text
C0 32  | 19 19  | 17 70  | 0A 01 25 | 02 00 00 00 00 01
prefix | weight | status | unit     | MAC address
```

Compare several readings with the scale display. A matching prefix alone cannot identify a scale. If the device only sends weight through a connected GATT characteristic, this package cannot read it.

| What you have | Where to start |
| --- | --- |
| A nearby scale broadcasting weight | [Scan for measurements](#scan-for-measurements) |
| Manufacturer bytes including the company ID | Use [`tryDecode`](#decode-manufacturer-data) |
| A 13-byte payload with the company ID shown separately | Use [`tryDecodePayload`](#decode-manufacturer-data) |
| A known weight field at offsets 11 and 12 | See [fixed offsets](#fixed-offsets) |

## Installation

Requires Flutter 3.32.0 or later and Dart `^3.8.1`. Run this command in your Flutter app.

```sh
flutter pub add flutter_ble_scale
```

## Scan for measurements

Enable Bluetooth and grant the [required permissions](#platform-setup). Call `scanForWeights()` from your app, then wake the scale. This example prints completed readings with recognized units for 30 seconds.

```dart
import 'package:flutter_ble_scale/flutter_ble_scale.dart';

Future<void> scanForWeights() async {
  final scanner = ScaleScanner();
  final subscription = scanner.scanReadings().listen((reading) {
    final weight = reading.measurement;
    if (weight.isMeasurementComplete != true) return;
    if (weight.weightUnit == ScaleWeightUnit.unknown) return;
    print('${reading.device.id}: ${weight.weightKg} kg (${weight.weightHex})');
  }, onError: (Object error) {
    print('Scale scan failed: $error');
  });

  await Future<void>.delayed(const Duration(seconds: 30));
  await subscription.cancel();
}
```

- **Live weight** — Remove the completion check to show readings while the scale is weighing. `isMeasurementComplete` is `false` during weighing, `true` when complete, and `null` for an unknown or missing status.
- **One scale** — Find the device with `scanDevices()`, cancel discovery, then pass its `device.id` to `scanReadings(deviceId: id)`. The platform ID can differ from the MAC address in `measurement.deviceAddress`.
- **Repeated results** — A scale can broadcast the same completed measurement several times. If you need one result, cancel the subscription after the first matching completed reading.

## Decode manufacturer data

Use `ScaleDecoder` to parse captured bytes without starting a scan. Both calls below decode the same measurement. Choose the one that matches how your scanner reports the company ID.

```dart
import 'package:flutter_ble_scale/scale_decoder.dart';

void main() {
  const decoder = ScaleDecoder();
  const payload = [
    0x19, 0x19, 0x17, 0x70, 0x0a, 0x01, 0x25,
    0x02, 0x00, 0x00, 0x00, 0x00, 0x01,
  ];

  // Company ID included in the manufacturer bytes.
  final measurement = decoder.tryDecode([0xc0, 0x32, ...payload]);
  if (measurement == null) return;
  print(measurement.weightKg); // 64.25
  print(measurement.weightHex); // 0x1919
  print(measurement.deviceAddress); // 02:00:00:00:00:01
  print(measurement.isMeasurementComplete); // true

  // Company ID shown separately.
  final fromPayload = decoder.tryDecodePayload(payload);
  print(fromPayload?.weightKg); // 64.25
}
```

## Packet format

`tryDecode` accepts manufacturer data starting with `C0 XX`, an `FF C0 XX` prefix, or a length-prefixed manufacturer record such as `10 FF C0 XX …`. Extract that record first if you have a full advertising packet.

`tryDecodePayload` expects exactly 13 bytes with `0A 01` at offsets 4 and 5. The table counts from the first weight byte, starting at zero.

| Bytes | Field | Interpretation |
| --- | --- | --- |
| 0–1 | Weight | Big-endian. In kg mode, `19 19` gives 6425 / 100 = 64.25 kg. |
| 2–3 | Status | `00 00` in progress, `17 70` complete. Other values give a null completion flag. |
| 4–6 | Unit | `0A 01 24` and `0A 01 25` kg, `0A 01 31` lb, `0A 01 39` st:lb. |
| 7–12 | MAC address | Six bytes in display order. |

Use `weightValue` for the scale's selected unit, `weightKg` or `weightLb` for conversions, and `rawWeight` for the original integer. Check `weightUnit` first. When it is `ScaleWeightUnit.unknown`, the decoder assumes hundredths of a kilogram.

### Pound and stone precision

The observed pound code identifies the unit. Confirm the decimal position on your scale. By default, `05 62` gives 13.78 lb. For a display showing 137.8 lb, use the same decoder setting for saved data and live scans.

```dart
const decoder = ScaleDecoder(poundResolution: PoundResolution.tenths);
final readings = ScaleScanner().scanReadings(decoder: decoder);
```

Stone conversion is provisional. The decoder interprets `09 58` as 9.58 stone and rounds to whole pounds for `weightStonePounds` (`9:8`). Only one display example is available. Use `weightHex` to compare the original field with the scale display.

### Fixed offsets

Use `const ScaleDecoder(format: ScalePacketFormat.fixedOffset)` only if you know that manufacturer bytes 11 and 12 encode hundredths of a kilogram. Pass both `decoder` and `deviceId` to `scanReadings`. This layout has no identifying prefix and provides no unit code, completion flag, or MAC address. The filters in the default scan example would skip these readings.

## Platform setup

### Android

Add these declarations under `<manifest>` in the host app's `android/app/src/main/AndroidManifest.xml`.

```xml
<uses-permission android:name="android.permission.BLUETOOTH" android:maxSdkVersion="30" />
<uses-permission android:name="android.permission.BLUETOOTH_ADMIN" android:maxSdkVersion="30" />
<uses-permission android:name="android.permission.BLUETOOTH_SCAN" android:usesPermissionFlags="neverForLocation" />
<uses-permission android:name="android.permission.BLUETOOTH_CONNECT" />
<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" android:maxSdkVersion="30" />
<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" android:maxSdkVersion="30" />
```

Request Nearby Devices permission at runtime on Android 12 and later. On Android 11 and older, request location permission and enable location services if required by the phone. Android can filter some advertisements when `neverForLocation` is set. See the [Flutter Reactive BLE platform setup](https://pub.dev/packages/flutter_reactive_ble/versions/5.4.0) and the [Android Bluetooth permissions guide](https://developer.android.com/develop/connectivity/bluetooth/bt-permissions).

### iOS

Add `NSBluetoothAlwaysUsageDescription` to the host app's `ios/Runner/Info.plist` with a message explaining why the app scans for a scale. If the app also supports iOS 12, add `NSBluetoothPeripheralUsageDescription`. Test scanning on a physical phone.

## Troubleshooting

| Symptom | What to check |
| --- | --- |
| No devices appear | Listen to `scanner.status` and check for `BleStatus.ready`. Wake the scale while scanning. |
| The device appears but no weight prints | Inspect `device.manufacturerData` from `scanDevices()`. Compare it with the [packet format](#packet-format). Check whether the example's status or unit filters skipped the reading. |
| Weight in pounds is off by a factor of ten | Compare `weightHex` with the display and select the correct [pound resolution](#pound-and-stone-precision). |

To [report a compatibility issue](https://github.com/NME5/Flutter-BLE-Scale/issues), include the scale model, phone OS, package version, and an example packet with the expected reading and unit. Replace the six address bytes with dummy bytes before posting.
