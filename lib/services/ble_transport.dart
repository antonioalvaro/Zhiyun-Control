import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:universal_ble/universal_ble.dart';
import 'package:weebill_joycon/protocol/crc16_xmodem.dart';
import 'package:weebill_joycon/protocol/weebill_protocol.dart';

/// Represents a discovered BLE gimbal peripheral.
class DiscoveredGimbalDevice {
  const DiscoveredGimbalDevice({
    required this.deviceId,
    required this.name,
    this.rssi,
    this.services = const <String>[],
  });

  final String deviceId;
  final String name;
  final int? rssi;
  final List<String> services;

  bool get looksLikeWeebill =>
      name.toUpperCase().contains('WEEBIL') ||
      name.toUpperCase().contains('ZHIYUN') ||
      name.toUpperCase().contains('CRANE') ||
      services.any(
        (s) => s.toLowerCase().contains(WeebillUuids.shortService),
      );
}

/// Current BLE link state.
enum BleConnectionStatus {
  disconnected,
  scanning,
  connecting,
  connected,
}

/// Abstract transport so real BLE and the virtual Weebill-S simulator share one path.
abstract class WeebillBleTransport {
  Stream<List<DiscoveredGimbalDevice>> get scanResultsStream;
  Stream<BleConnectionStatus> get connectionStatusStream;
  Stream<Uint8List> get incomingBytesStream;

  BleConnectionStatus get currentStatus;
  String? get connectedDeviceName;

  Future<bool> ensureReady();
  Future<void> startScan({bool filterWeebillOnly = true});
  Future<void> stopScan();
  Future<void> connect(DiscoveredGimbalDevice device);
  Future<void> disconnect();
  Future<void> writePacket(Uint8List packet);
  Future<void> dispose();
}

/// Real BLE transport backed by `universal_ble` across desktop and mobile.
class UniversalBleTransport implements WeebillBleTransport {
  final StreamController<List<DiscoveredGimbalDevice>> _scanController =
      StreamController<List<DiscoveredGimbalDevice>>.broadcast();
  final StreamController<BleConnectionStatus> _statusController =
      StreamController<BleConnectionStatus>.broadcast();
  final StreamController<Uint8List> _incomingController =
      StreamController<Uint8List>.broadcast();

  final Map<String, DiscoveredGimbalDevice> _discovered =
      <String, DiscoveredGimbalDevice>{};

  StreamSubscription<BleDevice>? _scanSub;
  StreamSubscription<bool>? _connSub;
  StreamSubscription<Uint8List>? _notifySub;

  BleConnectionStatus _status = BleConnectionStatus.disconnected;
  String? _connectedDeviceId;
  String? _connectedDeviceName;
  String _serviceUuid = WeebillUuids.service;
  String _writeCharUuid = WeebillUuids.writeCharacteristic;
  String? _notifyCharUuid = WeebillUuids.notifyCharacteristic;
  bool _writeWithoutResponse = true;

  @override
  Stream<List<DiscoveredGimbalDevice>> get scanResultsStream =>
      _scanController.stream;

  @override
  Stream<BleConnectionStatus> get connectionStatusStream =>
      _statusController.stream;

  @override
  Stream<Uint8List> get incomingBytesStream => _incomingController.stream;

  @override
  BleConnectionStatus get currentStatus => _status;

  @override
  String? get connectedDeviceName => _connectedDeviceName;

  void _setStatus(BleConnectionStatus next) {
    _status = next;
    if (!_statusController.isClosed) {
      _statusController.add(next);
    }
  }

  @override
  Future<bool> ensureReady() async {
    final hasPerms = await UniversalBle.hasPermissions();
    if (!hasPerms) {
      await UniversalBle.requestPermissions();
    }
    final availability = await UniversalBle.getBluetoothAvailabilityState();
    return availability == AvailabilityState.poweredOn;
  }

  @override
  Future<void> startScan({bool filterWeebillOnly = true}) async {
    await stopScan();
    _discovered.clear();
    _emitDiscovered();
    _setStatus(BleConnectionStatus.scanning);

    _scanSub = UniversalBle.scanStream.listen((BleDevice device) {
      final displayName = (device.name != null && device.name!.trim().isNotEmpty)
          ? device.name!.trim()
          : 'Unknown (${device.deviceId})';
      final item = DiscoveredGimbalDevice(
        deviceId: device.deviceId,
        name: displayName,
        rssi: device.rssi,
        services: device.services,
      );
      if (filterWeebillOnly && !item.looksLikeWeebill) {
        return;
      }
      _discovered[device.deviceId] = item;
      _emitDiscovered();
    });

    await UniversalBle.startScan(
      scanFilter: filterWeebillOnly
          ? ScanFilter(withServices: <String>[WeebillUuids.service])
          : null,
      skipDuplicates: false,
    );
  }

  void _emitDiscovered() {
    final sorted = _discovered.values.toList()
      ..sort((a, b) {
        if (a.looksLikeWeebill != b.looksLikeWeebill) {
          return a.looksLikeWeebill ? -1 : 1;
        }
        return (b.rssi ?? -120).compareTo(a.rssi ?? -120);
      });
    if (!_scanController.isClosed) {
      _scanController.add(sorted);
    }
  }

  @override
  Future<void> stopScan() async {
    await _scanSub?.cancel();
    _scanSub = null;
    try {
      await UniversalBle.stopScan();
    } catch (_) {
      // Ignore if scan was not running on the platform stack.
    }
    if (_status == BleConnectionStatus.scanning) {
      _setStatus(BleConnectionStatus.disconnected);
    }
  }

  @override
  Future<void> connect(DiscoveredGimbalDevice device) async {
    await stopScan();
    await disconnect();

    _connectedDeviceId = device.deviceId;
    _connectedDeviceName = device.name;
    _setStatus(BleConnectionStatus.connecting);

    _connSub = UniversalBle.connectionStream(device.deviceId).listen(
      (bool isConnected) {
        if (!isConnected && _status == BleConnectionStatus.connected) {
          _handleUnexpectedDisconnect();
        }
      },
    );

    try {
      await UniversalBle.connect(
        device.deviceId,
        timeout: const Duration(seconds: 20),
      );

      final services = await UniversalBle.discoverServices(device.deviceId);
      _resolveCharacteristics(services);

      if (_notifyCharUuid != null) {
        _notifySub = UniversalBle.characteristicValueStream(
          device.deviceId,
          _notifyCharUuid!,
          serviceId: _serviceUuid,
        ).listen((Uint8List bytes) {
          if (!_incomingController.isClosed) {
            _incomingController.add(bytes);
          }
        });

        await UniversalBle.subscribeNotifications(
          device.deviceId,
          _serviceUuid,
          _notifyCharUuid!,
        );
      }

      _setStatus(BleConnectionStatus.connected);
    } catch (e) {
      await disconnect();
      rethrow;
    }
  }

  void _resolveCharacteristics(List<BleService> services) {
    BleService? targetService;
    for (final s in services) {
      final uuid = s.uuid.toLowerCase();
      if (uuid == WeebillUuids.service ||
          uuid.contains(WeebillUuids.shortService)) {
        targetService = s;
        break;
      }
    }

    if (targetService == null) {
      _serviceUuid = WeebillUuids.service;
      _writeCharUuid = WeebillUuids.writeCharacteristic;
      _notifyCharUuid = WeebillUuids.notifyCharacteristic;
      _writeWithoutResponse = true;
      return;
    }

    _serviceUuid = targetService.uuid;

    BleCharacteristic? writeChar;
    BleCharacteristic? notifyChar;
    for (final c in targetService.characteristics) {
      if (c.properties.contains(CharacteristicProperty.writeWithoutResponse)) {
        writeChar ??= c;
      } else if (c.properties.contains(CharacteristicProperty.write)) {
        writeChar ??= c;
      }
      if (c.properties.contains(CharacteristicProperty.notify) ||
          c.properties.contains(CharacteristicProperty.indicate)) {
        notifyChar ??= c;
      }
    }

    _writeCharUuid = writeChar?.uuid ?? WeebillUuids.writeCharacteristic;
    _writeWithoutResponse = writeChar?.properties
            .contains(CharacteristicProperty.writeWithoutResponse) ??
        true;
    _notifyCharUuid = notifyChar?.uuid ?? WeebillUuids.notifyCharacteristic;
  }

  void _handleUnexpectedDisconnect() {
    _notifySub?.cancel();
    _notifySub = null;
    _connectedDeviceId = null;
    _connectedDeviceName = null;
    _setStatus(BleConnectionStatus.disconnected);
  }

  @override
  Future<void> disconnect() async {
    final deviceId = _connectedDeviceId;
    await _notifySub?.cancel();
    _notifySub = null;
    await _connSub?.cancel();
    _connSub = null;

    if (deviceId != null) {
      if (_notifyCharUuid != null) {
        try {
          await UniversalBle.unsubscribe(
            deviceId,
            _serviceUuid,
            _notifyCharUuid!,
          );
        } catch (_) {}
      }
      try {
        await UniversalBle.disconnect(deviceId);
      } catch (_) {}
    }

    _connectedDeviceId = null;
    _connectedDeviceName = null;
    _setStatus(BleConnectionStatus.disconnected);
  }

  @override
  Future<void> writePacket(Uint8List packet) async {
    final deviceId = _connectedDeviceId;
    if (deviceId == null || _status != BleConnectionStatus.connected) {
      throw StateError('Cannot write BLE packet while disconnected.');
    }
    await UniversalBle.write(
      deviceId,
      _serviceUuid,
      _writeCharUuid,
      packet,
      withoutResponse: _writeWithoutResponse,
    );
  }

  @override
  Future<void> dispose() async {
    await stopScan();
    await disconnect();
    await _scanController.close();
    await _statusController.close();
    await _incomingController.close();
  }
}

/// Virtual Weebill-S gimbal simulator for testing Joy-Con inputs without hardware.
class SimulatedWeebillTransport implements WeebillBleTransport {
  static const DiscoveredGimbalDevice demoDevice = DiscoveredGimbalDevice(
    deviceId: 'sim-weebill-s',
    name: 'WEEBILL S_DEMO',
    rssi: -42,
    services: <String>[WeebillUuids.service],
  );

  final StreamController<List<DiscoveredGimbalDevice>> _scanController =
      StreamController<List<DiscoveredGimbalDevice>>.broadcast();
  final StreamController<BleConnectionStatus> _statusController =
      StreamController<BleConnectionStatus>.broadcast();
  final StreamController<Uint8List> _incomingController =
      StreamController<Uint8List>.broadcast();

  BleConnectionStatus _status = BleConnectionStatus.disconnected;
  String? _connectedName;
  Timer? _physicsTimer;
  Timer? _heartbeatTimer;

  WeebillMode _mode = WeebillMode.pf;
  double _panDeg = 0.0;
  double _tiltDeg = 0.0;
  double _rollDeg = 0.0;
  double _panVel = 0.0;
  double _tiltVel = 0.0;
  double _rollVel = 0.0;
  bool _recentering = false;
  int _txSeq = 1;

  @override
  Stream<List<DiscoveredGimbalDevice>> get scanResultsStream =>
      _scanController.stream;

  @override
  Stream<BleConnectionStatus> get connectionStatusStream =>
      _statusController.stream;

  @override
  Stream<Uint8List> get incomingBytesStream => _incomingController.stream;

  @override
  BleConnectionStatus get currentStatus => _status;

  @override
  String? get connectedDeviceName => _connectedName;

  void _setStatus(BleConnectionStatus next) {
    _status = next;
    if (!_statusController.isClosed) {
      _statusController.add(next);
    }
  }

  @override
  Future<bool> ensureReady() async => true;

  @override
  Future<void> startScan({bool filterWeebillOnly = true}) async {
    _setStatus(BleConnectionStatus.scanning);
    await Future<void>.delayed(const Duration(milliseconds: 120));
    if (!_scanController.isClosed) {
      _scanController.add(const <DiscoveredGimbalDevice>[demoDevice]);
    }
  }

  @override
  Future<void> stopScan() async {
    if (_status == BleConnectionStatus.scanning) {
      _setStatus(BleConnectionStatus.disconnected);
    }
  }

  @override
  Future<void> connect(DiscoveredGimbalDevice device) async {
    _setStatus(BleConnectionStatus.connecting);
    await Future<void>.delayed(const Duration(milliseconds: 150));
    _connectedName = device.name;
    _mode = WeebillMode.pf;
    _panDeg = 0.0;
    _tiltDeg = 0.0;
    _rollDeg = 0.0;
    _panVel = 0.0;
    _tiltVel = 0.0;
    _rollVel = 0.0;
    _recentering = false;
    _setStatus(BleConnectionStatus.connected);

    _physicsTimer?.cancel();
    _physicsTimer = Timer.periodic(
      const Duration(milliseconds: 50),
      (_) => _stepPhysics(0.05),
    );

    _heartbeatTimer?.cancel();
    _emitHeartbeat();
    _heartbeatTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _emitHeartbeat(),
    );
  }

  void _stepPhysics(double dt) {
    if (_status != BleConnectionStatus.connected) return;
    if (_recentering) {
      const rate = 6.0;
      _panDeg += (0.0 - _panDeg) * math.min(1.0, rate * dt);
      _tiltDeg += (0.0 - _tiltDeg) * math.min(1.0, rate * dt);
      _rollDeg += (0.0 - _rollDeg) * math.min(1.0, rate * dt);
      if (_panDeg.abs() < 0.2 &&
          _tiltDeg.abs() < 0.2 &&
          _rollDeg.abs() < 0.2) {
        _panDeg = 0.0;
        _tiltDeg = 0.0;
        _rollDeg = 0.0;
        _recentering = false;
      }
      return;
    }

    const maxDegPerSec = 95.0;
    _panDeg = WeebillPacketBuilder.normalizeSignedDegrees(
      _panDeg + _panVel * maxDegPerSec * dt,
    );
    _tiltDeg = (_tiltDeg + _tiltVel * maxDegPerSec * dt).clamp(-90.0, 90.0);
    _rollDeg = (_rollDeg + _rollVel * maxDegPerSec * dt).clamp(-45.0, 45.0);
  }

  @override
  Future<void> disconnect() async {
    _physicsTimer?.cancel();
    _physicsTimer = null;
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _connectedName = null;
    _setStatus(BleConnectionStatus.disconnected);
  }

  @override
  Future<void> writePacket(Uint8List packet) async {
    if (_status != BleConnectionStatus.connected) return;
    if (packet.length < 10 ||
        packet[0] != WeebillPacketBuilder.outgoingMagic0 ||
        packet[1] != WeebillPacketBuilder.outgoingMagic1) {
      return;
    }

    final payloadLength = packet[2] | (packet[3] << 8);
    if (packet.length != 4 + payloadLength + 2) return;

    final expectedCrc =
        packet[4 + payloadLength] | (packet[5 + payloadLength] << 8);
    final actualCrc = crc16Xmodem(packet.sublist(4, 4 + payloadLength));
    if (expectedCrc != actualCrc) {
      return;
    }

    final seq = packet[6];
    final cmd = packet[8];
    final arg = packet.sublist(9, 4 + payloadLength);

    switch (cmd) {
      case WeebillCommandId.tiltVelocity:
        if (arg.length >= 3) {
          final raw = arg[1] | (arg[2] << 8);
          _tiltVel = (raw - 2048) / 2047.0;
          if (_tiltVel.abs() > 0.01) _recentering = false;
        }
      case WeebillCommandId.rollVelocity:
        if (arg.length >= 3) {
          final raw = arg[1] | (arg[2] << 8);
          _rollVel = (raw - 2048) / 2047.0;
          if (_rollVel.abs() > 0.01) _recentering = false;
        }
      case WeebillCommandId.panVelocity:
        if (arg.length >= 3) {
          final raw = arg[1] | (arg[2] << 8);
          _panVel = (raw - 2048) / 2047.0;
          if (_panVel.abs() > 0.01) _recentering = false;
        }
      case WeebillCommandId.setMode:
        if (arg.length >= 2 && arg[0] == 0x80) {
          _mode = WeebillMode.fromId(arg[1]) ?? _mode;
          _emitHeartbeat();
        }
      case WeebillCommandId.setCenterPoint:
        _recentering = true;
      case WeebillCommandId.setRollPos:
        if (arg.length >= 3 && arg[0] == 0x10) {
          final raw = arg[1] | (arg[2] << 8);
          _rollDeg = WeebillPacketBuilder.normalizeSignedDegrees(
            (raw / 65535.0) * 360.0,
          );
          _rollVel = 0.0;
          _recentering = false;
        }
      case WeebillCommandId.setPanPos:
        if (arg.length >= 3 && arg[0] == 0x10) {
          final raw = arg[1] | (arg[2] << 8);
          _panDeg = WeebillPacketBuilder.normalizeSignedDegrees(
            (raw / 65535.0) * 360.0,
          );
          _panVel = 0.0;
          _recentering = false;
        }
      case WeebillCommandId.getSoftwareVersion:
        _emitResponse(seq, cmd, 202);
      case WeebillCommandId.getBatteryOrSetTiltPos:
        if (arg.isNotEmpty && arg[0] == 0x10 && arg.length >= 3) {
          final raw = arg[1] | (arg[2] << 8);
          _tiltDeg = WeebillPacketBuilder.normalizeSignedDegrees(
            (raw / 65535.0) * 360.0,
          );
          _tiltVel = 0.0;
          _recentering = false;
        } else {
          _emitResponse(seq, cmd, 870);
        }
      case WeebillCommandId.getTiltPos:
        _emitResponse(seq, cmd, _degreesToRaw(_tiltDeg));
      case WeebillCommandId.getRollPos:
        _emitResponse(seq, cmd, _degreesToRaw(_rollDeg));
      case WeebillCommandId.getPanPos:
        _emitResponse(seq, cmd, _degreesToRaw(_panDeg));
    }
  }

  int _degreesToRaw(double degrees) {
    var wrapped = degrees % 360.0;
    if (wrapped < 0) wrapped += 360.0;
    return ((wrapped / 360.0) * 65535.0).round().clamp(0, 65535);
  }

  void _emitResponse(int seq, int cmd, int uint16Value) {
    final frame = Uint8List(14);
    frame[0] = WeebillPacketBuilder.incomingMagic0;
    frame[1] = WeebillPacketBuilder.incomingMagic1;
    frame[2] = 0x08;
    frame[3] = 0x00;
    frame[4] = WeebillPacketBuilder.commandFormatHigh;
    frame[5] = WeebillPacketBuilder.commandFormatLow;
    frame[6] = seq & 0xFF;
    frame[7] = WeebillPacketBuilder.directionGimbalToApp;
    frame[8] = cmd & 0xFF;
    frame[9] = 0x00;
    frame[10] = uint16Value & 0xFF;
    frame[11] = (uint16Value >> 8) & 0xFF;
    final crc = crc16Xmodem(frame.sublist(4, 12));
    frame[12] = crc & 0xFF;
    frame[13] = (crc >> 8) & 0xFF;
    if (!_incomingController.isClosed) {
      _incomingController.add(frame);
    }
  }

  void _emitHeartbeat() {
    if (_status != BleConnectionStatus.connected || _incomingController.isClosed) {
      return;
    }
    final frame = Uint8List(18);
    frame[0] = WeebillPacketBuilder.incomingMagic0;
    frame[1] = WeebillPacketBuilder.incomingMagic1;
    frame[2] = 0x0C;
    frame[3] = 0x00;
    frame[4] = WeebillPacketBuilder.heartbeatFormatHigh;
    frame[5] = WeebillPacketBuilder.heartbeatFormatLow;
    frame[6] = _txSeq++ & 0xFF;
    frame[7] = 0x00;
    frame[8] = _mode.id;
    frame[9] = 0x80; // 0x80 = motors unlocked / active
    frame[10] = 0x50;
    frame[11] = 0x10;
    frame[12] = 0xC2;
    frame[13] = 0x01;
    frame[14] = 0x00;
    frame[15] = 0x00;
    final crc = crc16Xmodem(frame.sublist(4, 16));
    frame[16] = crc & 0xFF;
    frame[17] = (crc >> 8) & 0xFF;
    _incomingController.add(frame);
  }

  @override
  Future<void> dispose() async {
    await disconnect();
    await _scanController.close();
    await _statusController.close();
    await _incomingController.close();
  }
}
