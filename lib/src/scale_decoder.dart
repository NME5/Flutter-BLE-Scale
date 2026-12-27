/// Manufacturer-data layouts supported by [ScaleDecoder].
enum ScalePacketFormat {
  /// CompositionAI manufacturer data beginning with the two-byte `C0 XX`
  /// prefix, followed by a two-byte big-endian weight field.
  c0,

  /// Manufacturer data with the weight at offsets 11 and 12.
  /// Use this format only with a device already known to use those offsets.
  fixedOffset,
}

/// Unit codes recognized in CompositionAI manufacturer data.
enum ScaleWeightUnit {
  /// Unit codes `0A 01 24` and `0A 01 25`.
  kilograms,

  /// Unit code `0A 01 31`.
  pounds,

  /// Unit code `0A 01 39`.
  stone,

  /// A unit code that has not been identified.
  unknown,
}

/// Precision of the integer sent in pound mode.
enum PoundResolution {
  /// One count represents 0.1 lb.
  tenths(10),

  /// One count represents 0.01 lb.
  hundredths(100);

  const PoundResolution(this.countsPerPound);

  /// Number of raw counts representing one pound.
  final int countsPerPound;
}

/// A decoded weight and a snapshot of the bytes it came from.
final class ScaleMeasurement {
  ScaleMeasurement._({
    required this.format,
    required this.rawWeight,
    required List<int> manufacturerData,
    required this.deviceAddress,
    required this.statusCode,
    required this.unitCode,
    required this.poundResolution,
  }) : manufacturerData = List<int>.unmodifiable(manufacturerData);

  /// The layout used to decode this reading.
  final ScalePacketFormat format;

  /// The unsigned two-byte field before unit-specific conversion.
  final int rawWeight;

  /// Decoder setting used for pound readings.
  final PoundResolution poundResolution;

  /// The original manufacturer-data bytes.
  final List<int> manufacturerData;

  /// The trailing six bytes as a MAC address in packet order.
  final String? deviceAddress;

  /// The two-byte measurement status, when present.
  final int? statusCode;

  /// The three-byte measurement-unit code, when present.
  final int? unitCode;

  /// The recognized measurement unit, or [ScaleWeightUnit.unknown].
  ScaleWeightUnit get weightUnit => switch (unitCode) {
    0x0a0124 || 0x0a0125 => ScaleWeightUnit.kilograms,
    0x0a0131 => ScaleWeightUnit.pounds,
    0x0a0139 => ScaleWeightUnit.stone,
    _ => ScaleWeightUnit.unknown,
  };

  /// Whether the scale has finished weighing, or null for an unknown status.
  bool? get isMeasurementComplete => switch (statusCode) {
    0x1770 => true,
    0x0000 => false,
    _ => null,
  };

  /// The status as four uppercase hexadecimal digits.
  String? get statusHex =>
      statusCode == null ? null : '0x${_hex(statusCode!, 4)}';

  /// The unit code as six uppercase hexadecimal digits.
  String? get unitCodeHex =>
      unitCode == null ? null : '0x${_hex(unitCode!, 6)}';

  /// Weight in kilograms. Unknown units retain the legacy kg assumption.
  double get weightKg => switch (weightUnit) {
    ScaleWeightUnit.kilograms => weightValue,
    ScaleWeightUnit.pounds => weightValue * 0.45359237,
    ScaleWeightUnit.stone => weightValue * 6.35029318,
    ScaleWeightUnit.unknown => rawWeight / 100,
  };

  /// Weight in the selected unit. Stone mode uses an estimated decimal value.
  double get weightValue => switch (weightUnit) {
    ScaleWeightUnit.pounds => rawWeight / poundResolution.countsPerPound,
    ScaleWeightUnit.stone => _stoneValue,
    _ => rawWeight / 100,
  };

  /// Weight in pounds.
  double get weightLb => switch (weightUnit) {
    ScaleWeightUnit.kilograms => weightValue / 0.45359237,
    ScaleWeightUnit.pounds => weightValue,
    ScaleWeightUnit.stone => weightValue * 14,
    ScaleWeightUnit.unknown => weightKg / 0.45359237,
  };

  /// Weight formatted as stones and remaining pounds when the scale uses st:lb.
  String? get weightStonePounds {
    if (weightUnit != ScaleWeightUnit.stone) return null;
    final totalPounds = (weightValue * 14).round();
    return '${totalPounds ~/ 14}:${totalPounds % 14}';
  }

  /// The two-byte weight field in uppercase hexadecimal, with leading zeros.
  String get weightHex => '0x${_hex(rawWeight, 4)}';

  /// All manufacturer-data bytes in uppercase hexadecimal, separated by spaces.
  String get manufacturerDataHex => manufacturerData.map(_hex).join(' ');

  double get _stoneValue {
    final decimalDigits = rawWeight.toRadixString(16).padLeft(4, '0');
    final decimalHundredths = int.tryParse(decimalDigits);
    return (decimalHundredths ?? rawWeight) / 100;
  }

  static String _hex(int value, [int width = 2]) =>
      value.toRadixString(16).padLeft(width, '0').toUpperCase();
}

/// Decodes weight fields from BLE manufacturer-data bytes.
final class ScaleDecoder {
  /// Creates a decoder for the scale's packet layout and pound precision.
  const ScaleDecoder({
    this.format = ScalePacketFormat.c0,
    this.poundResolution = PoundResolution.hundredths,
  });

  /// Precision to use when the scale is set to pounds.
  final PoundResolution poundResolution;

  /// The layout accepted by this decoder.
  final ScalePacketFormat format;

  /// Decodes the 13 bytes shown by scanners that list the company ID separately.
  /// The payload begins with the weight and ends with the six address bytes.
  ScaleMeasurement? tryDecodePayload(List<int> bytes) {
    if (format != ScalePacketFormat.c0 || bytes.length != 13) return null;
    if (bytes[4] != 0x0a || bytes[5] != 0x01) return null;
    return _decode(bytes, 0, bytes.length);
  }

  /// Decodes manufacturer data or a length-prefixed advertising record.
  ScaleMeasurement? tryDecode(List<int> bytes) {
    final int? weightOffset = switch (format) {
      ScalePacketFormat.c0 => _c0WeightOffset(bytes),
      ScalePacketFormat.fixedOffset => 11,
    };
    if (weightOffset == null) return null;
    final end = weightOffset == 4 ? bytes.first + 1 : bytes.length;
    return _decode(bytes, weightOffset, end);
  }

  ScaleMeasurement? _decode(List<int> bytes, int weightOffset, int end) {
    if (end < weightOffset + 2) return null;
    if (bytes.any((byte) => byte < 0 || byte > 0xff)) return null;

    final rawWeight = (bytes[weightOffset] << 8) | bytes[weightOffset + 1];
    final int? statusCode =
        format == ScalePacketFormat.c0 && end >= weightOffset + 4
        ? (bytes[weightOffset + 2] << 8) | bytes[weightOffset + 3]
        : null;
    final int? unitCode =
        format == ScalePacketFormat.c0 && end >= weightOffset + 7
        ? (bytes[weightOffset + 4] << 16) |
              (bytes[weightOffset + 5] << 8) |
              bytes[weightOffset + 6]
        : null;
    final deviceAddress =
        format == ScalePacketFormat.c0 && end >= weightOffset + 13
        ? bytes.sublist(end - 6, end).map(_hex).join(':')
        : null;

    return ScaleMeasurement._(
      format: format,
      rawWeight: rawWeight,
      manufacturerData: bytes,
      deviceAddress: deviceAddress,
      statusCode: statusCode,
      unitCode: unitCode,
      poundResolution: poundResolution,
    );
  }

  int? _c0WeightOffset(List<int> bytes) {
    if (bytes.isNotEmpty && bytes[0] == 0xc0) return 2;
    if (bytes.length >= 5 && bytes[0] == 0xff && bytes[1] == 0xc0) {
      return 3;
    }
    if (bytes.length >= 6 && bytes[1] == 0xff && bytes[2] == 0xc0) {
      final recordLength = bytes[0];
      if (recordLength >= 5 && recordLength < bytes.length) return 4;
    }
    return null;
  }

  static String _hex(int value) =>
      value.toRadixString(16).padLeft(2, '0').toUpperCase();
}
