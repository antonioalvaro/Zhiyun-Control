import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:weebill_joycon/protocol/crc16_xmodem.dart';
import 'package:weebill_joycon/protocol/weebill_protocol.dart';

Uint8List _buildIncomingFrame({
  required int formatHigh,
  required int formatLow,
  required List<int> bodyAfterFormat,
}) {
  final payloadLength = 2 + bodyAfterFormat.length;
  final frame = Uint8List(6 + payloadLength);
  frame[0] = 0x24;
  frame[1] = 0x3E;
  frame[2] = payloadLength & 0xFF;
  frame[3] = (payloadLength >> 8) & 0xFF;
  frame[4] = formatHigh;
  frame[5] = formatLow;
  for (var i = 0; i < bodyAfterFormat.length; i++) {
    frame[6 + i] = bodyAfterFormat[i];
  }
  final crc = crc16Xmodem(frame.sublist(4, 4 + payloadLength));
  frame[4 + payloadLength] = crc & 0xFF;
  frame[5 + payloadLength] = (crc >> 8) & 0xFF;
  return frame;
}

void main() {
  group('WeebillPacketBuilder', () {
    test('increments sequence and wraps 255 -> 1', () {
      final builder = WeebillPacketBuilder(initialSequence: 254);
      final p1 = builder.buildQueryBattery();
      final p2 = builder.buildQueryBattery();
      final p3 = builder.buildQueryBattery();
      expect(p1[6], 254);
      expect(p2[6], 255);
      expect(p3[6], 1);
    });

    test('encodes normalized velocity into 12-bit Weebill range', () {
      expect(WeebillPacketBuilder.encodeAxisVelocity(-1.0), 1);
      expect(WeebillPacketBuilder.encodeAxisVelocity(0.0), 2048);
      expect(WeebillPacketBuilder.encodeAxisVelocity(1.0), 4095);
    });

    test('builds exact wire bytes matching neutral tilt capture', () {
      final builder = WeebillPacketBuilder();
      final pkt = builder.buildAxisVelocity(
        WeebillAxis.tilt,
        0.0,
        sequenceOverride: 0x37,
      );
      expect(bytesToHex(pkt), '243c08001812370101100008b58d');
    });

    test('supports Pan/Roll opcode swap toggle', () {
      final builder = WeebillPacketBuilder();
      final normalPan = builder.buildAxisVelocity(
        WeebillAxis.pan,
        0.5,
        config: const WeebillProtocolConfig(swapPanRollOpcodes: false),
      );
      final normalRoll = builder.buildAxisVelocity(
        WeebillAxis.roll,
        0.5,
        config: const WeebillProtocolConfig(swapPanRollOpcodes: false),
      );
      final swappedPan = builder.buildAxisVelocity(
        WeebillAxis.pan,
        0.5,
        config: const WeebillProtocolConfig(swapPanRollOpcodes: true),
      );
      final swappedRoll = builder.buildAxisVelocity(
        WeebillAxis.roll,
        0.5,
        config: const WeebillProtocolConfig(swapPanRollOpcodes: true),
      );

      expect(WeebillCommandId.panVelocity, 0x02);
      expect(WeebillCommandId.rollVelocity, 0x03);
      expect(normalPan[8], 0x02);
      expect(normalRoll[8], 0x03);
      expect(swappedPan[8], 0x03);
      expect(swappedRoll[8], 0x02);
    });

    test('builds valid Set Mode packets for all 6 modes', () {
      final builder = WeebillPacketBuilder();
      for (final mode in WeebillMode.values) {
        final pkt = builder.buildSetMode(mode);
        expect(pkt.length, 14);
        expect(pkt[8], WeebillCommandId.setMode);
        expect(pkt[9], 0x80);
        expect(pkt[10], mode.id);
        expect(pkt[11], 0x00);
        final crc = crc16Xmodem(pkt.sublist(4, 12));
        expect(pkt[12], crc & 0xFF);
        expect(pkt[13], (crc >> 8) & 0xFF);
      }
    });

    test('builds recenter packets for both recenter methods', () {
      final builder = WeebillPacketBuilder();

      final centerCmds = builder.buildRecenter(
        config: const WeebillProtocolConfig(
          recenterMethod: RecenterMethod.centerPointCommand,
        ),
      );
      expect(centerCmds.length, 1);
      expect(centerCmds.first[8], WeebillCommandId.setCenterPoint);

      final zeroAngleCmds = builder.buildRecenter(
        config: const WeebillProtocolConfig(
          recenterMethod: RecenterMethod.zeroAngles,
        ),
      );
      expect(zeroAngleCmds.length, 3);
      expect(zeroAngleCmds[0][8], WeebillCommandId.getBatteryOrSetTiltPos);
      expect(zeroAngleCmds[1][8], WeebillCommandId.setRollPos);
      expect(zeroAngleCmds[2][8], WeebillCommandId.setPanPos);
      for (final pkt in zeroAngleCmds) {
        expect(pkt[9], 0x10);
        expect(pkt[10], 0x00);
        expect(pkt[11], 0x00);
      }
    });
  });

  group('WeebillPacketParser', () {
    test('decodes captured Weebill-S heartbeat lock mode and unlocked motors', () {
      final parser = WeebillPacketParser();
      final bytes = hexToBytes('243e0c001815080001805010c2010000984b');
      final msgs = parser.addBytes(bytes);
      expect(msgs.length, 1);
      final hb = msgs.first as WeebillHeartbeat;
      expect(hb.crcValid, isTrue);
      expect(hb.mode, WeebillMode.lock);
      expect(hb.axisLocked, isFalse);
    });

    test('detects axis lock when lock byte != 0x80', () {
      final frame = _buildIncomingFrame(
        formatHigh: 0x18,
        formatLow: 0x15,
        bodyAfterFormat: <int>[0x09, 0x00, 0x00, 0x00, 0x50, 0x10, 0xC2, 0x01, 0x00, 0x00],
      );
      final parsed = WeebillPacketParser.parseFrame(frame) as WeebillHeartbeat;
      expect(parsed.crcValid, isTrue);
      expect(parsed.mode, WeebillMode.pf);
      expect(parsed.axisLocked, isTrue);
    });

    test('decodes battery, firmware, and signed axis angles', () {
      final batteryFrame = _buildIncomingFrame(
        formatHigh: 0x18,
        formatLow: 0x12,
        bodyAfterFormat: <int>[0x01, 0x10, WeebillCommandId.getBatteryOrSetTiltPos, 0x00, 0x66, 0x03],
      );
      final fwFrame = _buildIncomingFrame(
        formatHigh: 0x18,
        formatLow: 0x12,
        bodyAfterFormat: <int>[0x02, 0x10, WeebillCommandId.getSoftwareVersion, 0x00, 0xCA, 0x00],
      );
      // 270 degrees -> raw ~ 49151 -> normalized signed -90 deg
      final panRaw = ((270.0 / 360.0) * 65535.0).round();
      final panFrame = _buildIncomingFrame(
        formatHigh: 0x18,
        formatLow: 0x12,
        bodyAfterFormat: <int>[
          0x03,
          0x10,
          WeebillCommandId.getPanPos,
          0x00,
          panRaw & 0xFF,
          (panRaw >> 8) & 0xFF,
        ],
      );

      final batteryMsg =
          WeebillPacketParser.parseFrame(batteryFrame) as WeebillCommandResponse;
      final fwMsg =
          WeebillPacketParser.parseFrame(fwFrame) as WeebillCommandResponse;
      final panMsg =
          WeebillPacketParser.parseFrame(panFrame) as WeebillCommandResponse;

      expect(batteryMsg.crcValid, isTrue);
      expect(batteryMsg.batteryPercent, closeTo(87.0, 0.05));
      expect(fwMsg.softwareVersion, closeTo(2.02, 0.001));
      expect(panMsg.axisDegrees, closeTo(-90.0, 0.1));
    });

    test('handles fragmented and concatenated BLE chunks cleanly', () {
      final parser = WeebillPacketParser();
      final frame1 = _buildIncomingFrame(
        formatHigh: 0x18,
        formatLow: 0x15,
        bodyAfterFormat: <int>[0x01, 0x00, 0x03, 0x80, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00],
      );
      final frame2 = _buildIncomingFrame(
        formatHigh: 0x18,
        formatLow: 0x12,
        bodyAfterFormat: <int>[0x02, 0x10, WeebillCommandId.getSoftwareVersion, 0x00, 0xC8, 0x00],
      );
      final combined = <int>[0xFF, 0xAA, ...frame1, ...frame2];

      final firstHalf = combined.sublist(0, 12);
      final secondHalf = combined.sublist(12);

      expect(parser.addBytes(firstHalf), isEmpty);
      final parsed = parser.addBytes(secondHalf);
      expect(parsed.length, 2);
      expect((parsed[0] as WeebillHeartbeat).mode, WeebillMode.pov);
      expect((parsed[1] as WeebillCommandResponse).softwareVersion, closeTo(2.0, 0.01));
    });
  });
}
