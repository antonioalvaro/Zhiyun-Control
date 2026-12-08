import 'dart:typed_data';

import 'package:weebill_joycon/protocol/crc16_xmodem.dart';

/// BLE GATT UUIDs exposed by Zhiyun Weebill-S / Crane gimbals.
abstract final class WeebillUuids {
  static const String service = '0000fee9-0000-1000-8000-00805f9b34fb';
  static const String shortService = 'fee9';
  static const String writeCharacteristic =
      'd44bc439-abfd-45a2-b575-925416129600';
  static const String notifyCharacteristic =
      'd44bc439-abfd-45a2-b575-925416129601';
}

/// Stabilization operating modes supported by the Weebill-S protocol.
enum WeebillMode {
  pf(id: 0x00, shortCode: 'PF', label: 'Pan Follow'),
  lock(id: 0x01, shortCode: 'L', label: 'Lock'),
  follow(id: 0x02, shortCode: 'F', label: 'Follow'),
  pov(id: 0x03, shortCode: 'POV', label: 'POV'),
  go(id: 0x04, shortCode: 'GO', label: 'Go'),
  vortex(id: 0x05, shortCode: 'V', label: 'Vortex');

  const WeebillMode({
    required this.id,
    required this.shortCode,
    required this.label,
  });

  final int id;
  final String shortCode;
  final String label;

  static WeebillMode? fromId(int id) {
    for (final mode in values) {
      if (mode.id == id) return mode;
    }
    return null;
  }

  WeebillMode next() {
    final nextIndex = (index + 1) % values.length;
    return values[nextIndex];
  }
}

/// Controlled gimbal axes.
enum WeebillAxis {
  tilt,
  roll,
  pan,
}

/// Recenter strategy for firmware differences.
enum RecenterMethod {
  centerPointCommand,
  zeroAngles,
}

/// Known Zhiyun Weebill-S BLE command identifiers.
abstract final class WeebillCommandId {
  static const int tiltVelocity = 0x01;
  static const int panVelocity = 0x02;
  static const int rollVelocity = 0x03;

  static const int getSoftwareVersion = 0x04;
  static const int getBatteryOrSetTiltPos = 0x06;
  static const int setRollPos = 0x07;
  static const int setPanPos = 0x08;

  static const int pressButton = 0x20;
  static const int setCenterPoint = 0x21;
  static const int getTiltPos = 0x22;
  static const int getRollPos = 0x23;
  static const int getPanPos = 0x24;
  static const int setMode = 0x27;
  static const int getCameraBrand = 0x68;
}

/// Protocol tuning options for firmware quirks across Weebill revisions.
class WeebillProtocolConfig {
  const WeebillProtocolConfig({
    this.swapPanRollOpcodes = false,
    this.recenterMethod = RecenterMethod.centerPointCommand,
  });

  /// Swaps velocity command IDs 0x02 and 0x03 when firmware maps Pan/Roll inverted.
  final bool swapPanRollOpcodes;
  final RecenterMethod recenterMethod;

  int velocityCommandFor(WeebillAxis axis) {
    return switch (axis) {
      WeebillAxis.tilt => WeebillCommandId.tiltVelocity,
      WeebillAxis.roll => swapPanRollOpcodes
          ? WeebillCommandId.panVelocity
          : WeebillCommandId.rollVelocity,
      WeebillAxis.pan => swapPanRollOpcodes
          ? WeebillCommandId.rollVelocity
          : WeebillCommandId.panVelocity,
    };
  }

  WeebillProtocolConfig copyWith({
    bool? swapPanRollOpcodes,
    RecenterMethod? recenterMethod,
  }) {
    return WeebillProtocolConfig(
      swapPanRollOpcodes: swapPanRollOpcodes ?? this.swapPanRollOpcodes,
      recenterMethod: recenterMethod ?? this.recenterMethod,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is WeebillProtocolConfig &&
        other.swapPanRollOpcodes == swapPanRollOpcodes &&
        other.recenterMethod == recenterMethod;
  }

  @override
  int get hashCode => Object.hash(swapPanRollOpcodes, recenterMethod);
}

/// Encodes valid CRC-16/XMODEM framed commands for the Weebill-S gimbal.
class WeebillPacketBuilder {
  WeebillPacketBuilder({int initialSequence = 1})
      : _sequence = ((initialSequence - 1) % 255) + 1;

  static const int outgoingMagic0 = 0x24;
  static const int outgoingMagic1 = 0x3C;
  static const int incomingMagic0 = 0x24;
  static const int incomingMagic1 = 0x3E;
  static const int commandFormatHigh = 0x18;
  static const int commandFormatLow = 0x12;
  static const int heartbeatFormatHigh = 0x18;
  static const int heartbeatFormatLow = 0x15;
  static const int directionAppToGimbal = 0x01;
  static const int directionGimbalToApp = 0x10;
  static const int neutralVelocity = 2048;

  static const List<int> noArgument = <int>[0x00, 0x00, 0x00];

  int _sequence;

  /// Current sequence value that will be assigned to the next outgoing packet.
  int get nextSequence => _sequence;

  int _takeSequence() {
    final current = _sequence;
    _sequence = _sequence >= 255 ? 1 : _sequence + 1;
    return current;
  }

  /// Maps normalized axis input [-1.0, 1.0] to Weebill 12-bit velocity [1..4095],
  /// with 0.0 mapping exactly to neutral (2048 / 0x0800).
  static int encodeAxisVelocity(double normalized) {
    final clamped = normalized.clamp(-1.0, 1.0);
    if (clamped == 0.0) {
      return neutralVelocity;
    }
    return (neutralVelocity + (clamped * 2047).round()).clamp(0, 4095);
  }

  /// Normalizes raw degree measurements [0..360) into signed [-180..180].
  static double normalizeSignedDegrees(double degrees) {
    var d = degrees % 360.0;
    if (d < 0) d += 360.0;
    if (d > 180.0) d -= 360.0;
    return d;
  }

  /// Builds an arbitrary command frame with optional fixed sequence override.
  Uint8List buildCommand(
    int commandId,
    List<int> data, {
    int? sequenceOverride,
  }) {
    final seq = sequenceOverride != null
        ? (((sequenceOverride - 1) % 255) + 1)
        : _takeSequence();
    final payloadLength = 5 + data.length;
    final frame = Uint8List(6 + payloadLength);
    frame[0] = outgoingMagic0;
    frame[1] = outgoingMagic1;
    frame[2] = payloadLength & 0xFF;
    frame[3] = (payloadLength >> 8) & 0xFF;
    frame[4] = commandFormatHigh;
    frame[5] = commandFormatLow;
    frame[6] = seq & 0xFF;
    frame[7] = directionAppToGimbal;
    frame[8] = commandId & 0xFF;
    for (var i = 0; i < data.length; i++) {
      frame[9 + i] = data[i] & 0xFF;
    }

    final crc = crc16Xmodem(frame.sublist(4, 4 + payloadLength));
    frame[4 + payloadLength] = crc & 0xFF;
    frame[5 + payloadLength] = (crc >> 8) & 0xFF;
    return frame;
  }

  /// Builds a velocity packet for a single gimbal axis.
  Uint8List buildAxisVelocity(
    WeebillAxis axis,
    double normalized, {
    WeebillProtocolConfig config = const WeebillProtocolConfig(),
    int? sequenceOverride,
  }) {
    final raw = encodeAxisVelocity(normalized);
    return buildCommand(
      config.velocityCommandFor(axis),
      <int>[0x10, raw & 0xFF, (raw >> 8) & 0xFF],
      sequenceOverride: sequenceOverride,
    );
  }

  /// Builds neutral stop packets for Tilt, Roll, and Pan.
  List<Uint8List> buildAllNeutral({
    WeebillProtocolConfig config = const WeebillProtocolConfig(),
  }) {
    return <Uint8List>[
      buildAxisVelocity(WeebillAxis.tilt, 0.0, config: config),
      buildAxisVelocity(WeebillAxis.roll, 0.0, config: config),
      buildAxisVelocity(WeebillAxis.pan, 0.0, config: config),
    ];
  }

  /// Builds a Set Mode command (0x27 [0x80, modeId, 0x00]).
  Uint8List buildSetMode(WeebillMode mode, {int? sequenceOverride}) {
    return buildCommand(
      WeebillCommandId.setMode,
      <int>[0x80, mode.id, 0x00],
      sequenceOverride: sequenceOverride,
    );
  }

  /// Builds an exact-angle positioning packet for [axis] in degrees.
  Uint8List buildSetAxisAngle(
    WeebillAxis axis,
    double degrees, {
    int? sequenceOverride,
  }) {
    var wrapped = degrees % 360.0;
    if (wrapped < 0) wrapped += 360.0;
    final raw = ((wrapped / 360.0) * 65535.0).round().clamp(0, 65535);
    final cmdId = switch (axis) {
      WeebillAxis.tilt => WeebillCommandId.getBatteryOrSetTiltPos,
      WeebillAxis.roll => WeebillCommandId.setRollPos,
      WeebillAxis.pan => WeebillCommandId.setPanPos,
    };
    return buildCommand(
      cmdId,
      <int>[0x10, raw & 0xFF, (raw >> 8) & 0xFF],
      sequenceOverride: sequenceOverride,
    );
  }

  /// Builds the recenter packet sequence matching [config.recenterMethod].
  List<Uint8List> buildRecenter({
    WeebillProtocolConfig config = const WeebillProtocolConfig(),
  }) {
    return switch (config.recenterMethod) {
      RecenterMethod.centerPointCommand => <Uint8List>[
          buildCommand(WeebillCommandId.setCenterPoint, noArgument),
        ],
      RecenterMethod.zeroAngles => <Uint8List>[
          buildSetAxisAngle(WeebillAxis.tilt, 0.0),
          buildSetAxisAngle(WeebillAxis.roll, 0.0),
          buildSetAxisAngle(WeebillAxis.pan, 0.0),
        ],
    };
  }

  Uint8List buildQueryBattery() =>
      buildCommand(WeebillCommandId.getBatteryOrSetTiltPos, noArgument);

  Uint8List buildQuerySoftwareVersion() =>
      buildCommand(WeebillCommandId.getSoftwareVersion, noArgument);

  Uint8List buildQueryAxisPosition(WeebillAxis axis) {
    final cmdId = switch (axis) {
      WeebillAxis.tilt => WeebillCommandId.getTiltPos,
      WeebillAxis.roll => WeebillCommandId.getRollPos,
      WeebillAxis.pan => WeebillCommandId.getPanPos,
    };
    return buildCommand(cmdId, noArgument);
  }

  Uint8List buildCameraTrigger() =>
      buildCommand(WeebillCommandId.pressButton, const <int>[0xC0, 0x3C, 0x00]);
}

/// Base class for decoded incoming BLE packets from the Weebill-S.
sealed class WeebillIncomingMessage {
  const WeebillIncomingMessage({
    required this.rawBytes,
    required this.crcValid,
  });

  final Uint8List rawBytes;
  final bool crcValid;
}

/// Periodic heartbeat packet (format 0x1815) reporting mode and axis lock.
final class WeebillHeartbeat extends WeebillIncomingMessage {
  const WeebillHeartbeat({
    required super.rawBytes,
    required super.crcValid,
    required this.sequence,
    required this.modeId,
    required this.lockByte,
    required this.mode,
    required this.axisLocked,
  });

  final int sequence;
  final int modeId;
  final int lockByte;
  final WeebillMode? mode;
  final bool axisLocked;
}

/// Response packet (format 0x1812) to an app query or command.
final class WeebillCommandResponse extends WeebillIncomingMessage {
  const WeebillCommandResponse({
    required super.rawBytes,
    required super.crcValid,
    required this.sequence,
    required this.direction,
    required this.commandId,
    required this.argument,
  });

  final int sequence;
  final int direction;
  final int commandId;
  final Uint8List argument;

  int? get _uint16AtOffset1 {
    if (argument.length < 3) return null;
    return argument[1] | (argument[2] << 8);
  }

  /// Battery percentage when [commandId] is 0x06.
  double? get batteryPercent {
    if (commandId != WeebillCommandId.getBatteryOrSetTiltPos) return null;
    final raw = _uint16AtOffset1;
    if (raw == null) return null;
    return (raw / 10.0).clamp(0.0, 100.0);
  }

  /// Firmware version when [commandId] is 0x04.
  double? get softwareVersion {
    if (commandId != WeebillCommandId.getSoftwareVersion) return null;
    final raw = _uint16AtOffset1;
    if (raw == null) return null;
    return raw / 100.0;
  }

  /// Normalized axis position in [-180.0, 180.0] degrees for 0x22..0x24.
  double? get axisDegrees {
    if (commandId != WeebillCommandId.getTiltPos &&
        commandId != WeebillCommandId.getRollPos &&
        commandId != WeebillCommandId.getPanPos) {
      return null;
    }
    final raw = _uint16AtOffset1;
    if (raw == null) return null;
    final deg = (raw / 65535.0) * 360.0;
    return WeebillPacketBuilder.normalizeSignedDegrees(deg);
  }
}

/// Stateful stream parser handling fragmented or concatenated Weebill-S packets.
class WeebillPacketParser {
  final List<int> _buffer = <int>[];

  /// Clears buffered partial bytes.
  void reset() => _buffer.clear();

  /// Appends incoming BLE notification bytes and returns all complete frames.
  List<WeebillIncomingMessage> addBytes(List<int> chunk) {
    if (chunk.isEmpty) return const <WeebillIncomingMessage>[];
    _buffer.addAll(chunk);

    final messages = <WeebillIncomingMessage>[];

    while (true) {
      final headerIndex = _findMagicIndex();
      if (headerIndex < 0) {
        // Keep a trailing 0x24 in case magic bytes split across notifications.
        if (_buffer.isNotEmpty && _buffer.last == WeebillPacketBuilder.incomingMagic0) {
          _buffer
            ..clear()
            ..add(WeebillPacketBuilder.incomingMagic0);
        } else {
          _buffer.clear();
        }
        break;
      }

      if (headerIndex > 0) {
        _buffer.removeRange(0, headerIndex);
      }

      if (_buffer.length < 4) {
        break;
      }

      final payloadLength = _buffer[2] | (_buffer[3] << 8);
      if (payloadLength < 4 || payloadLength > 256) {
        // Invalid frame length; drop the false magic byte and resynchronize.
        _buffer.removeAt(0);
        continue;
      }

      final totalLength = 4 + payloadLength + 2;
      if (_buffer.length < totalLength) {
        break;
      }

      final frameBytes = Uint8List.fromList(_buffer.sublist(0, totalLength));
      _buffer.removeRange(0, totalLength);

      final parsed = parseFrame(frameBytes);
      if (parsed != null) {
        messages.add(parsed);
      }
    }

    return messages;
  }

  int _findMagicIndex() {
    for (var i = 0; i < _buffer.length - 1; i++) {
      final b0 = _buffer[i];
      final b1 = _buffer[i + 1];
      if ((b0 == WeebillPacketBuilder.incomingMagic0 &&
              b1 == WeebillPacketBuilder.incomingMagic1) ||
          (b0 == WeebillPacketBuilder.outgoingMagic0 &&
              b1 == WeebillPacketBuilder.outgoingMagic1)) {
        return i;
      }
    }
    return -1;
  }

  /// Parses a single complete packet frame.
  static WeebillIncomingMessage? parseFrame(Uint8List frame) {
    if (frame.length < 10) return null;
    final payloadLength = frame[2] | (frame[3] << 8);
    if (frame.length != 4 + payloadLength + 2) return null;

    final expectedCrc = frame[4 + payloadLength] | (frame[5 + payloadLength] << 8);
    final actualCrc = crc16Xmodem(frame.sublist(4, 4 + payloadLength));
    final crcValid = expectedCrc == actualCrc;

    final formatHigh = frame[4];
    final formatLow = frame[5];

    if (formatHigh == WeebillPacketBuilder.heartbeatFormatHigh &&
        formatLow == WeebillPacketBuilder.heartbeatFormatLow &&
        frame.length >= 12) {
      final sequence = frame[6];
      final modeId = frame[8];
      final lockByte = frame[9];
      return WeebillHeartbeat(
        rawBytes: frame,
        crcValid: crcValid,
        sequence: sequence,
        modeId: modeId,
        lockByte: lockByte,
        mode: WeebillMode.fromId(modeId),
        axisLocked: lockByte != 0x80,
      );
    }

    if (formatHigh == WeebillPacketBuilder.commandFormatHigh &&
        formatLow == WeebillPacketBuilder.commandFormatLow &&
        frame.length >= 11) {
      final sequence = frame[6];
      final direction = frame[7];
      final commandId = frame[8];
      final argument = Uint8List.fromList(frame.sublist(9, 4 + payloadLength));
      return WeebillCommandResponse(
        rawBytes: frame,
        crcValid: crcValid,
        sequence: sequence,
        direction: direction,
        commandId: commandId,
        argument: argument,
      );
    }

    return null;
  }
}
