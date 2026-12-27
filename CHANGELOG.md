## 0.1.3

- Clarify scale compatibility, scanning, packet decoding, and troubleshooting in the README.

## 0.1.2

- Document installation from pub.dev and link to the GitHub repository.
- Show how to filter completed readings, stop scanning, and decode saved packets.

## 0.1.1

- Decode 13-byte scale payloads when the scanner shows the company ID separately.
- Allow pound readings to use tenths or hundredths of a pound.
- Keep MAC and status fields within the advertised record boundaries.

## 0.1.0

- Discover nearby Android and iOS BLE advertisements using Flutter Reactive BLE.
- Decode the CompositionAI prototype's weight, weighing status, kilogram/pound/stone unit codes, and trailing MAC address.
- Preserve manufacturer-data bytes and support an opt-in fixed-offset decoder.
- Expose raw weight, hexadecimal fields, kilograms, pounds, and BLE device metadata.
