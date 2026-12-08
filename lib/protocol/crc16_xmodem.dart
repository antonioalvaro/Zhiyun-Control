import 'dart:typed_data';

/// Computes the CRC-16/XMODEM checksum (polynomial 0x1021, initial value 0x0000).
int crc16Xmodem(List<int> bytes, [int initial = 0x0000]) {
  var crc = initial & 0xFFFF;
  for (final byte in bytes) {
    crc ^= (byte & 0xFF) << 8;
    for (var bit = 0; bit < 8; bit++) {
      if ((crc & 0x8000) != 0) {
        crc = ((crc << 1) ^ 0x1021) & 0xFFFF;
      } else {
        crc = (crc << 1) & 0xFFFF;
      }
    }
  }
  return crc;
}

/// Formats a byte list as lowercase hex characters.
String bytesToHex(List<int> bytes, {String separator = ''}) {
  return bytes
      .map((b) => (b & 0xFF).toRadixString(16).padLeft(2, '0'))
      .join(separator);
}

/// Parses a hex string (with or without whitespace/colons) into bytes.
Uint8List hexToBytes(String hex) {
  final cleaned = hex.replaceAll(RegExp(r'[^0-9a-fA-F]'), '');
  if (cleaned.length.isOdd) {
    throw FormatException('Hex string must have an even length: $hex');
  }
  final out = Uint8List(cleaned.length ~/ 2);
  for (var i = 0; i < out.length; i++) {
    out[i] = int.parse(cleaned.substring(i * 2, i * 2 + 2), radix: 16);
  }
  return out;
}
