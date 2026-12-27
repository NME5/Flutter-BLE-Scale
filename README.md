# Flutter BLE Scale

`flutter_ble_scale` discovers nearby Bluetooth Low Energy devices on Android and iOS and converts supported scale advertisements into weight readings. Each reading includes the raw weight field in hex, kilograms, pounds, the original manufacturer bytes, and the device ID and signal strength.

## Install locally

Add a path dependency to your Flutter app's `pubspec.yaml` and run `flutter pub get`. Set `path` to the folder containing this package's `pubspec.yaml`.

```yaml
dependencies:
  flutter_ble_scale:
    path: ../Bluetooth Scale
```

## Read nearby scale measurements

Configure the host app's Bluetooth permissions, enable Bluetooth, and step on the scale to wake it up. Listen to `scanner.status` to surface adapter state and permission errors in your app.

```dart
import 'package:flutter_ble_scale/flutter_ble_scale.dart';

final scanner = ScaleScanner();
final subscription = scanner.scanReadings().listen((reading) {
  final weight = reading.measurement;
  print('${reading.device.id}: ${weight.weightKg} kg (${weight.weightHex})');
}, onError: (Object error) {
  print('Scale scan failed: $error');
});

// When leaving the screen or stopping the scan:
// await subscription.cancel();
```

Use `scanDevices()` to inspect nearby device IDs and manufacturer data. Pass an ID to `scanReadings(deviceId: id)` to limit readings to that device. Device IDs are platform-specific. Cancel the device discovery subscription before starting the readings subscription.

## Decode saved manufacturer data

Import `package:flutter_ble_scale/scale_decoder.dart` to decode bytes without initializing Flutter or Bluetooth. Run the offline example with `dart run example/main.dart` after installing dependencies.

```dart
final measurement = const ScaleDecoder().tryDecode([
  0xc0, 0x5c, 0x14, 0x37, 0x17, 0x70, 0x0a, 0x01, 0x25,
  0x02, 0x00, 0x00, 0x00, 0x00, 0x01,
]);
print(measurement?.weightKg);  // 51.75
print(measurement?.weightHex); // 0x1437
print(measurement?.deviceAddress); // 02:00:00:00:00:01
print(measurement?.statusHex); // 0x1770
print(measurement?.isMeasurementComplete); // true
print(measurement?.unitCodeHex); // 0x0A0125
print(measurement?.weightUnit); // ScaleWeightUnit.kilograms
```

Use `tryDecode` for manufacturer data starting with `C0 XX`, optionally preceded by `FF` or `10 FF`. When the scanner lists the company ID separately, pass the remaining 13 bytes to `tryDecodePayload`. The offsets below start at the first weight byte.

| Bytes | Field | Interpretation |
| --- | --- | --- |
| 0–1 | Weight | Big-endian. In kg mode, `19 19` gives 6425 / 100 = 64.25 kg. |
| 2–3 | Status | `00 00` in progress, `17 70` complete. Other values give a null completion flag. |
| 4–6 | Unit | `0A 01 24` and `0A 01 25` kg, `0A 01 31` lb, `0A 01 39` st:lb. |
| 7–12 | MAC address | Six bytes in display order. |

Check `weightUnit` before using conversions. Unknown units retain the legacy assumption of hundredths of a kilogram. The optional `fixedOffset` format reads manufacturer bytes 11 and 12 as hundredths of a kilogram and requires a device ID when scanning.

### Pound and stone precision

The observed pound code identifies the unit. Confirm the decimal position on your scale. By default, `05 62` gives 13.78 lb. For a display showing 137.8 lb, use the same decoder setting for saved data and live scans.

```dart
const decoder = ScaleDecoder(poundResolution: PoundResolution.tenths);
final readings = ScaleScanner().scanReadings(decoder: decoder);
```

Stone conversion is provisional. The decoder interprets `09 58` as 9.58 stone and rounds to whole pounds for `weightStonePounds` (`9:8`). Only one display example is available. Use `weightHex` to compare the original field with the scale display.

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
