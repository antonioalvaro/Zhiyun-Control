import 'package:flutter_test/flutter_test.dart';
import 'package:weebill_joycon/protocol/crc16_xmodem.dart';

void main() {
  group('crc16Xmodem', () {
    const verifiedVectors = <String, String>{
      'get_software_or_init_02': '243c080018120101020000006f76',
      'get_software_version_04': '243c08001812020104000000169f',
      'query_05': '243c0800181203010500000002ac',
      'tilt_neutral_2048': '243c08001812370101100008b58d',
      'pan_neutral_2048': '243c080018123801021000086ad3',
      'roll_velocity_300': '243c08001812310103102c019e3f',
      'roll_velocity_3796': '243c0800181237010310d40ef8d9',
      'tilt_velocity_3796': '243c0800181232010110d40e9177',
    };

    for (final entry in verifiedVectors.entries) {
      test('matches verified Weebill-S capture: ${entry.key}', () {
        final fullPacket = hexToBytes(entry.value);
        final crcSegment = fullPacket.sublist(4, fullPacket.length - 2);
        final crc = crc16Xmodem(crcSegment);
        final actual = <int>[crc & 0xFF, (crc >> 8) & 0xFF];
        final expected = fullPacket.sublist(fullPacket.length - 2);
        expect(actual, expected);
      });
    }

    test('computes deterministic 16-bit XMODEM checksum on heartbeat body', () {
      final heartbeatPayload = hexToBytes('1815080001805010c2010000');
      final crc = crc16Xmodem(heartbeatPayload);
      expect(crc, inInclusiveRange(0, 0xFFFF));
    });
  });
}
