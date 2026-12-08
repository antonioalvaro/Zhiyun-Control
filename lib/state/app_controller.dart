import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:gamepads/gamepads.dart';
import 'package:weebill_joycon/controller/joycon_mapper.dart';
import 'package:weebill_joycon/controller/joycon_models.dart';
import 'package:weebill_joycon/motion/motion_engine.dart';
import 'package:weebill_joycon/motion/motion_models.dart';
import 'package:weebill_joycon/motion/speed_curve.dart';
import 'package:weebill_joycon/protocol/crc16_xmodem.dart';
import 'package:weebill_joycon/protocol/weebill_protocol.dart';
import 'package:weebill_joycon/services/ble_transport.dart';
import 'package:weebill_joycon/services/gamepad_service.dart';
import 'package:weebill_joycon/services/motion_storage.dart';

/// Single entry in the BLE TX/RX diagnostic log.
class PacketLogEntry {
  const PacketLogEntry({
    required this.timestamp,
    required this.isTx,
    required this.hex,
    required this.summary,
  });

  final DateTime timestamp;
  final bool isTx;
  final String hex;
  final String summary;
}

/// Central application controller uniting Joy-Con input, BLE protocol, and motion paths.
class AppController extends ChangeNotifier {
  AppController({
    WeebillBleTransport? bleTransport,
    GamepadService? gamepadService,
    MotionStorage? motionStorage,
    bool simulationMode = false,
  })  : _simulationMode = simulationMode,
        _gamepadService = gamepadService ?? GamepadService(),
        _motionStorage = motionStorage ?? SharedPreferencesMotionStorage(),
        _processor = JoyConInputProcessor(
          config: JoyConConfig.defaultsFor(JoyConSide.right),
        ) {
    _programs = MotionProgram.starterPresets();
    _selectedProgramId = _programs.first.id;
    _transport = bleTransport ??
        (_simulationMode
            ? SimulatedWeebillTransport()
            : UniversalBleTransport());
    _bindTransport();
    _initGamepads();
    unawaited(_loadSavedPrograms());
  }

  final GamepadService _gamepadService;
  final MotionStorage _motionStorage;
  final WeebillPacketBuilder _builder = WeebillPacketBuilder();
  final WeebillPacketParser _parser = WeebillPacketParser();
  final JoyConInputProcessor _processor;

  late WeebillBleTransport _transport;
  bool _simulationMode;

  StreamSubscription<List<DiscoveredGimbalDevice>>? _scanSub;
  StreamSubscription<BleConnectionStatus>? _connStatusSub;
  StreamSubscription<Uint8List>? _incomingSub;

  StreamSubscription<GamepadConnectionEvent>? _gamepadConnSub;
  StreamSubscription<GamepadConnectionEvent>? _gamepadDisconnSub;
  StreamSubscription<NormalizedGamepadEvent>? _gamepadNormSub;
  StreamSubscription<GamepadEvent>? _gamepadRawSub;

  Timer? _motionTimer;
  Timer? _telemetryTimer;
  Timer? _rawCaptureFallbackTimer;
  Timer? _goToTimer;

  // BLE state
  List<DiscoveredGimbalDevice> _discoveredDevices = <DiscoveredGimbalDevice>[];
  BleConnectionStatus _bleStatus = BleConnectionStatus.disconnected;
  bool _filterWeebillOnly = true;
  String? _bleErrorMessage;

  // Gimbal telemetry state
  WeebillProtocolConfig _protocolConfig = const WeebillProtocolConfig();
  WeebillMode _activeMode = WeebillMode.pf;
  bool _axisLocked = false;
  double? _batteryPercent;
  double? _softwareVersion;
  double _panDeg = 0.0;
  double _tiltDeg = 0.0;
  double _rollDeg = 0.0;
  DateTime? _lastHeartbeatTime;
  int _telemetryTick = 0;

  // Gamepad / Joy-Con state
  List<ConnectedGamepadInfo> _connectedGamepads = <ConnectedGamepadInfo>[];
  String? _activeGamepadId;
  GimbalAction? _listeningForAction;

  // Touch/mouse joystick fallback state
  double _touchX = 0.0;
  double _touchY = 0.0;
  double _touchRoll = 0.0;
  bool _touchActive = false;

  // Motion dispatch state
  GimbalControlOutput _currentOutput = const GimbalControlOutput();
  final Map<WeebillAxis, int> _neutralRepeatsRemaining = <WeebillAxis, int>{
    WeebillAxis.tilt: 0,
    WeebillAxis.roll: 0,
    WeebillAxis.pan: 0,
  };
  bool _writeInFlight = false;
  DateTime? _lastMotionTickAt;

  // Motion programs, recording & playback state
  List<MotionProgram> _programs = <MotionProgram>[];
  String? _selectedProgramId;
  MotionPlayerPhase _playerPhase = MotionPlayerPhase.idle;
  String? _playbackProgramId;
  double _playbackProgress = 0.0;
  double _playbackElapsedSec = 0.0;
  int _activeSegmentIndex = 0;
  bool _isPlaybackHolding = false;
  bool _playbackReverse = false;
  bool _joyConOverrideStopsPlayback = true;
  GimbalPose _preRollStartPose = const GimbalPose();
  GimbalPose _preRollTargetPose = const GimbalPose();
  final Stopwatch _playbackStopwatch = Stopwatch();
  final Stopwatch _preRollStopwatch = Stopwatch();
  MotionPlayerPhase _phaseBeforePause = MotionPlayerPhase.playing;
  WeebillMode? _lastAppliedPlaybackMode;

  bool _isRecordingPath = false;
  final Stopwatch _recordingStopwatch = Stopwatch();
  final List<RecordedMotionSample> _recordedSamples = <RecordedMotionSample>[];
  GimbalPose _recordingStartPose = const GimbalPose();
  GimbalPose _deadReckonPose = const GimbalPose();
  String? _recordingName;
  int _recordingTickCounter = 0;

  // Diagnostic packet log
  final List<PacketLogEntry> _packetLog = <PacketLogEntry>[];
  static const int _maxLogEntries = 120;

  // Getters
  bool get simulationMode => _simulationMode;
  List<DiscoveredGimbalDevice> get discoveredDevices => _discoveredDevices;
  BleConnectionStatus get bleStatus => _bleStatus;
  bool get isBleConnected => _bleStatus == BleConnectionStatus.connected;
  String? get connectedGimbalName => _transport.connectedDeviceName;
  bool get filterWeebillOnly => _filterWeebillOnly;
  String? get bleErrorMessage => _bleErrorMessage;

  WeebillProtocolConfig get protocolConfig => _protocolConfig;
  WeebillMode get activeMode => _activeMode;
  bool get axisLocked => _axisLocked;
  double? get batteryPercent => _batteryPercent;
  double? get softwareVersion => _softwareVersion;
  double get panDeg => _panDeg;
  double get tiltDeg => _tiltDeg;
  double get rollDeg => _rollDeg;
  GimbalPose get currentPose =>
      GimbalPose(panDeg: _panDeg, tiltDeg: _tiltDeg, rollDeg: _rollDeg);
  DateTime? get lastHeartbeatTime => _lastHeartbeatTime;

  List<ConnectedGamepadInfo> get connectedGamepads => _connectedGamepads;
  String? get activeGamepadId => _activeGamepadId;
  ConnectedGamepadInfo? get activeGamepad {
    if (_activeGamepadId == null) return null;
    for (final gp in _connectedGamepads) {
      if (gp.id == _activeGamepadId) return gp;
    }
    return null;
  }

  JoyConConfig get joyConConfig => _processor.config;
  GimbalAction? get listeningForAction => _listeningForAction;
  GimbalControlOutput get currentOutput => _currentOutput;
  (double, double) get unrotatedStick =>
      (_processor.unrotatedStickX, _processor.unrotatedStickY);
  (double, double) get rotatedStick => _processor.rotatedStick;
  double get liveStickMagnitude => _processor.liveStickMagnitude;
  Set<GamepadButton> get pressedButtons => _processor.pressedButtons;
  Set<String> get pressedRawKeys => _processor.pressedRawKeys;
  List<PacketLogEntry> get packetLog =>
      List<PacketLogEntry>.unmodifiable(_packetLog);

  // Motion getters
  List<MotionProgram> get programs =>
      List<MotionProgram>.unmodifiable(_programs);
  String? get selectedProgramId => _selectedProgramId;
  MotionProgram? get selectedProgram {
    if (_programs.isEmpty) return null;
    for (final p in _programs) {
      if (p.id == _selectedProgramId) return p;
    }
    return _programs.first;
  }

  MotionPlayerPhase get playerPhase => _playerPhase;
  bool get isMotionPlaying =>
      _playerPhase == MotionPlayerPhase.playing ||
      _playerPhase == MotionPlayerPhase.movingToStart;
  bool get isMotionPaused => _playerPhase == MotionPlayerPhase.paused;
  double get playbackProgress => _playbackProgress;
  double get playbackElapsedSec => _playbackElapsedSec;
  int get activeSegmentIndex => _activeSegmentIndex;
  bool get isPlaybackHolding => _isPlaybackHolding;
  bool get playbackReverse => _playbackReverse;
  bool get joyConOverrideStopsPlayback => _joyConOverrideStopsPlayback;

  bool get isRecordingPath => _isRecordingPath;
  Duration get recordingElapsed => _recordingStopwatch.elapsed;
  int get recordingSampleCount => _recordedSamples.length;

  Future<void> _loadSavedPrograms() async {
    final loaded = await _motionStorage.loadPrograms();
    if (loaded != null && loaded.isNotEmpty) {
      _programs = loaded;
      if (!_programs.any((p) => p.id == _selectedProgramId)) {
        _selectedProgramId = _programs.first.id;
      }
      notifyListeners();
    }
  }

  void _persistPrograms() {
    unawaited(_motionStorage.savePrograms(_programs));
  }

  void _bindTransport() {
    _scanSub?.cancel();
    _connStatusSub?.cancel();
    _incomingSub?.cancel();

    _bleStatus = _transport.currentStatus;
    _scanSub = _transport.scanResultsStream.listen((devices) {
      _discoveredDevices = devices;
      notifyListeners();
    });
    _connStatusSub = _transport.connectionStatusStream.listen((status) {
      _bleStatus = status;
      if (status == BleConnectionStatus.connected) {
        _startDispatchLoops();
        _queryInitialInfo();
      } else if (status == BleConnectionStatus.disconnected) {
        _stopDispatchLoops();
        _parser.reset();
        _batteryPercent = null;
        _softwareVersion = null;
        _lastHeartbeatTime = null;
      }
      notifyListeners();
    });
    _incomingSub = _transport.incomingBytesStream.listen(_handleIncomingBytes);
  }

  Future<void> _initGamepads() async {
    await refreshGamepads();
    _gamepadConnSub = _gamepadService.onConnected.listen((event) async {
      await refreshGamepads();
      if (_activeGamepadId == null ||
          JoyConSide.detectFromName(event.name) != null) {
        selectGamepad(event.gamepadId);
      }
    });
    _gamepadDisconnSub = _gamepadService.onDisconnected.listen((event) async {
      if (_activeGamepadId == event.gamepadId) {
        _processor.resetState();
        _recomputeOutput();
        await emergencyStop();
      }
      await refreshGamepads();
    });
    _gamepadNormSub = _gamepadService.normalizedEvents.listen(
      _onNormalizedGamepadEvent,
    );
    _gamepadRawSub = _gamepadService.rawEvents.listen(_onRawGamepadEvent);
  }

  Future<void> refreshGamepads() async {
    try {
      final list = await _gamepadService.listConnected();
      _connectedGamepads = list;
      if (list.isEmpty) {
        _activeGamepadId = null;
      } else if (_activeGamepadId == null ||
          !list.any((g) => g.id == _activeGamepadId)) {
        final joycon = list.where((g) => g.isJoyCon).firstOrNull ?? list.first;
        _applySelectedGamepad(joycon);
      }
      notifyListeners();
    } catch (_) {
      // Some platforms throw if no gamepad backend is initialized yet.
    }
  }

  void selectGamepad(String gamepadId) {
    for (final gp in _connectedGamepads) {
      if (gp.id == gamepadId) {
        _applySelectedGamepad(gp);
        notifyListeners();
        return;
      }
    }
  }

  void _applySelectedGamepad(ConnectedGamepadInfo info) {
    _activeGamepadId = info.id;
    _processor.resetState();
    final detected = info.detectedSide;
    if (detected != null && detected != _processor.config.side) {
      _processor.config = JoyConConfig.defaultsFor(detected);
      _restartMotionTimerIfRunning();
    }
  }

  void _onNormalizedGamepadEvent(NormalizedGamepadEvent event) {
    if (_activeGamepadId != null && event.gamepadId != _activeGamepadId) {
      return;
    }

    if (_listeningForAction != null) {
      if (event.button != null && event.value >= 0.5) {
        _rawCaptureFallbackTimer?.cancel();
        _rawCaptureFallbackTimer = null;
        _assignBinding(_listeningForAction!, InputTrigger.button(event.button!));
        return;
      }
      if ((event.axis == GamepadAxis.leftTrigger ||
              event.axis == GamepadAxis.rightTrigger) &&
          event.value >= 0.5) {
        _rawCaptureFallbackTimer?.cancel();
        _rawCaptureFallbackTimer = null;
        _assignBinding(_listeningForAction!, InputTrigger.axis(event.axis!));
        return;
      }
    }

    final actions = _processor.handleNormalizedEvent(event);
    _triggerDiscreteActions(actions);
    _recomputeOutput();
  }

  void _onRawGamepadEvent(GamepadEvent event) {
    if (_activeGamepadId != null && event.gamepadId != _activeGamepadId) {
      return;
    }

    if (_listeningForAction != null &&
        event.type == KeyType.button &&
        event.value >= 0.5) {
      final targetAction = _listeningForAction!;
      _rawCaptureFallbackTimer?.cancel();
      _rawCaptureFallbackTimer = Timer(const Duration(milliseconds: 35), () {
        if (_listeningForAction == targetAction) {
          _assignBinding(targetAction, InputTrigger.raw(event.key));
        }
      });
      return;
    }

    final actions = _processor.handleRawEvent(event);
    _triggerDiscreteActions(actions);
    _recomputeOutput();
  }

  void _triggerDiscreteActions(List<GimbalAction> actions) {
    for (final action in actions) {
      switch (action) {
        case GimbalAction.modePf:
        case GimbalAction.modeLock:
        case GimbalAction.modeFollow:
        case GimbalAction.modePov:
        case GimbalAction.modeVortex:
        case GimbalAction.modeGo:
          final mode = action.mode;
          if (mode != null) {
            unawaited(setGimbalMode(mode));
          }
        case GimbalAction.recenter:
          unawaited(recenterGimbal());
        case GimbalAction.cycleSpeed:
          final nextTier = _processor.config.baseSpeedTier.next();
          updateJoyConConfig(_processor.config.copyWith(baseSpeedTier: nextTier));
        case GimbalAction.cycleMode:
          unawaited(setGimbalMode(_activeMode.next()));
        case GimbalAction.addKeyframe:
          unawaited(captureKeyframeToSelected());
        case GimbalAction.toggleRecordPath:
          unawaited(
            _isRecordingPath ? stopPathRecording() : startPathRecording(),
          );
        case GimbalAction.playStopMotion:
          unawaited(
            (isMotionPlaying || isMotionPaused)
                ? stopMotionPlayback()
                : startMotionPlayback(),
          );
        case GimbalAction.rollCcw:
        case GimbalAction.rollCw:
        case GimbalAction.rollModifier:
        case GimbalAction.precisionHold:
        case GimbalAction.boostHold:
          break;
      }
    }
  }

  void _recomputeOutput() {
    final jcOut = _processor.computeOutput();
    late final GimbalControlOutput manualOutput;
    if (_touchActive) {
      final scale = _processor.config.scaleForTier(jcOut.activeSpeedTier);
      final pan = (_touchX * scale * (_processor.config.invertPan ? -1 : 1))
          .clamp(-1.0, 1.0);
      final tilt = (_touchY * scale * (_processor.config.invertTilt ? -1 : 1))
          .clamp(-1.0, 1.0);
      final roll =
          (_touchRoll * scale * (_processor.config.invertRoll ? -1 : 1)).clamp(
            -1.0,
            1.0,
          );
      manualOutput = GimbalControlOutput(
        pan: jcOut.pan != 0.0 ? jcOut.pan : pan,
        tilt: jcOut.tilt != 0.0 ? jcOut.tilt : tilt,
        roll: jcOut.roll != 0.0 ? jcOut.roll : roll,
        activeSpeedTier: jcOut.activeSpeedTier,
        isRollModifierActive: jcOut.isRollModifierActive,
        isPrecisionHeld: jcOut.isPrecisionHeld,
        isBoostHeld: jcOut.isBoostHeld,
      );
    } else {
      manualOutput = jcOut;
    }

    if (isMotionPlaying && _joyConOverrideStopsPlayback) {
      final manualMag = math.max(
        manualOutput.pan.abs(),
        math.max(manualOutput.tilt.abs(), manualOutput.roll.abs()),
      );
      if (manualMag > 0.35) {
        unawaited(stopMotionPlayback(sendNeutral: false));
      } else {
        return;
      }
    }

    _currentOutput = manualOutput;
    notifyListeners();
  }

  /// Sets the on-screen touch/mouse fallback joystick deflection in [-1.0, 1.0].
  void setTouchStick(double x, double y, {bool active = true}) {
    _touchX = x.clamp(-1.0, 1.0);
    _touchY = y.clamp(-1.0, 1.0);
    _touchActive = active || _touchRoll != 0.0;
    _recomputeOutput();
  }

  /// Sets the on-screen touch/mouse fallback roll velocity in [-1.0, 1.0].
  void setTouchRoll(double roll) {
    _touchRoll = roll.clamp(-1.0, 1.0);
    _touchActive = _touchRoll != 0.0 || _touchX != 0.0 || _touchY != 0.0;
    _recomputeOutput();
  }

  // Simulator & BLE actions
  Future<void> setSimulationMode(bool enabled) async {
    if (_simulationMode == enabled) return;
    _simulationMode = enabled;
    _bleErrorMessage = null;
    await _transport.dispose();
    _discoveredDevices = <DiscoveredGimbalDevice>[];
    _transport = enabled ? SimulatedWeebillTransport() : UniversalBleTransport();
    _bindTransport();
    notifyListeners();
  }

  Future<void> connectDemoGimbal() async {
    await setSimulationMode(true);
    await connectToGimbal(SimulatedWeebillTransport.demoDevice);
  }

  void setFilterWeebillOnly(bool value) {
    _filterWeebillOnly = value;
    notifyListeners();
  }

  Future<void> startScan() async {
    _bleErrorMessage = null;
    notifyListeners();
    try {
      final ready = await _transport.ensureReady();
      if (!ready) {
        _bleErrorMessage =
            'Bluetooth is powered off or unauthorized. Enable Bluetooth and grant permissions.';
        notifyListeners();
        return;
      }
      await _transport.startScan(filterWeebillOnly: _filterWeebillOnly);
    } catch (e) {
      _bleErrorMessage = 'Scan failed: $e';
      notifyListeners();
    }
  }

  Future<void> stopScan() async {
    try {
      await _transport.stopScan();
    } catch (e) {
      _bleErrorMessage = 'Failed to stop scan: $e';
      notifyListeners();
    }
  }

  Future<void> connectToGimbal(DiscoveredGimbalDevice device) async {
    _bleErrorMessage = null;
    notifyListeners();
    try {
      await _transport.connect(device);
    } catch (e) {
      _bleErrorMessage = 'Connection failed: $e';
      notifyListeners();
    }
  }

  Future<void> disconnectGimbal() async {
    await emergencyStop();
    await _transport.disconnect();
  }

  void _ensureMotionTimerRunning() {
    if (_motionTimer != null) return;
    _startMotionTimerOnly();
  }

  void _startMotionTimerOnly() {
    _motionTimer?.cancel();
    _lastMotionTickAt = DateTime.now();
    final intervalMs = (1000 / _processor.config.sendRateHz).round().clamp(
      20,
      250,
    );
    _motionTimer = Timer.periodic(
      Duration(milliseconds: intervalMs),
      (_) => _onMotionTick(),
    );
  }

  void _startDispatchLoops() {
    _startMotionTimerOnly();
    _telemetryTimer?.cancel();
    _telemetryTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _onTelemetryTick(),
    );
  }

  void _restartMotionTimerIfRunning() {
    if (_motionTimer == null) return;
    _startMotionTimerOnly();
  }

  void _stopDispatchLoops() {
    _telemetryTimer?.cancel();
    _telemetryTimer = null;
    if (!_isRecordingPath && !isMotionPlaying) {
      _motionTimer?.cancel();
      _motionTimer = null;
      _lastMotionTickAt = null;
    }
    _neutralRepeatsRemaining.updateAll((_, _) => 0);
  }

  Future<void> _onMotionTick() async {
    final now = DateTime.now();
    final rawDt = _lastMotionTickAt == null
        ? (1.0 / _processor.config.sendRateHz)
        : (now.difference(_lastMotionTickAt!).inMicroseconds / 1000000.0);
    _lastMotionTickAt = now;
    final dtSec = rawDt.clamp(0.01, 0.15);

    if (_isRecordingPath) {
      _recordSampleTick(dtSec);
    }

    if (isMotionPlaying) {
      await _stepPlaybackTick();
      return;
    }

    if (!isBleConnected || _writeInFlight) return;
    await _dispatchManualOutput(_currentOutput);
  }

  void _recordSampleTick(double dtSec) {
    final out = _currentOutput;
    _deadReckonPose = GimbalPose(
      panDeg: WeebillPacketBuilder.normalizeSignedDegrees(
        _deadReckonPose.panDeg +
            out.pan * MotionTrajectoryEvaluator.referenceMaxDegPerSec * dtSec,
      ),
      tiltDeg: (_deadReckonPose.tiltDeg +
              out.tilt * MotionTrajectoryEvaluator.referenceMaxDegPerSec * dtSec)
          .clamp(-90.0, 90.0),
      rollDeg: (_deadReckonPose.rollDeg +
              out.roll * MotionTrajectoryEvaluator.referenceMaxDegPerSec * dtSec)
          .clamp(-45.0, 45.0),
    );

    if (!isBleConnected) {
      _panDeg = _deadReckonPose.panDeg;
      _tiltDeg = _deadReckonPose.tiltDeg;
      _rollDeg = _deadReckonPose.rollDeg;
    }

    _recordedSamples.add(
      RecordedMotionSample(
        elapsedMs: _recordingStopwatch.elapsedMilliseconds,
        panVel: out.pan,
        tiltVel: out.tilt,
        rollVel: out.roll,
        pose: _deadReckonPose,
      ),
    );

    _recordingTickCounter++;
    if (isBleConnected && _recordingTickCounter % 10 == 0) {
      unawaited(_queryAxisPositionsQuiet());
    }
    if (_recordingTickCounter % 2 == 0) {
      notifyListeners();
    }
  }

  Future<void> _stepPlaybackTick() async {
    if (_writeInFlight) return;

    if (_playerPhase == MotionPlayerPhase.movingToStart) {
      final preRollElapsedSec = _preRollStopwatch.elapsedMilliseconds / 1000.0;
      const preRollDurationSec = 1.5;
      final t = (preRollElapsedSec / preRollDurationSec).clamp(0.0, 1.0);
      final pose = MotionTrajectoryEvaluator.evaluateTransitionToStart(
        _preRollStartPose,
        _preRollTargetPose,
        t,
      );

      await _dispatchPositionPose(pose);

      if (t >= 1.0) {
        _preRollStopwatch
          ..stop()
          ..reset();
        _playbackStopwatch
          ..reset()
          ..start();
        _playerPhase = MotionPlayerPhase.playing;
        _playbackElapsedSec = 0.0;
      }
      notifyListeners();
      return;
    }

    final prog = _findProgramById(_playbackProgramId) ?? selectedProgram;
    if (prog == null || !prog.isPlayable) {
      await stopMotionPlayback();
      return;
    }

    _playbackElapsedSec = _playbackStopwatch.elapsedMilliseconds / 1000.0;
    final eval = MotionTrajectoryEvaluator.evaluateProgram(
      prog,
      _playbackElapsedSec,
      reverse: _playbackReverse,
    );

    _playbackProgress = eval.progress;
    _activeSegmentIndex = eval.activeSegmentIndex;
    _isPlaybackHolding = eval.isHolding;

    if (eval.requestedMode != null &&
        eval.requestedMode != _lastAppliedPlaybackMode) {
      _lastAppliedPlaybackMode = eval.requestedMode;
      unawaited(setGimbalMode(eval.requestedMode!));
    }

    if (eval.isComplete) {
      _playbackStopwatch
        ..stop()
        ..reset();
      if (prog.driveMode == MotionDriveMode.position) {
        await _dispatchPositionPose(eval.targetPose);
      }
      await _sendNeutralStopBurst();
      _playerPhase = MotionPlayerPhase.idle;
      _playbackProgress = 1.0;
      _isPlaybackHolding = false;
      _currentOutput = GimbalControlOutput(
        activeSpeedTier: _processor.config.baseSpeedTier,
      );
      if (!isBleConnected && !_isRecordingPath) {
        _stopDispatchLoops();
      }
      notifyListeners();
      return;
    }

    if (prog.driveMode == MotionDriveMode.position) {
      await _dispatchPositionPose(eval.targetPose);
    } else {
      await _dispatchManualOutput(
        GimbalControlOutput(
          pan: eval.panVel,
          tilt: eval.tiltVel,
          roll: eval.rollVel,
          activeSpeedTier: _processor.config.baseSpeedTier,
        ),
      );
    }

    _currentOutput = GimbalControlOutput(
      pan: eval.panVel,
      tilt: eval.tiltVel,
      roll: eval.rollVel,
      activeSpeedTier: _processor.config.baseSpeedTier,
    );
    notifyListeners();
  }

  Future<void> _dispatchPositionPose(GimbalPose pose) async {
    if (!isBleConnected || _simulationMode) {
      _panDeg = pose.panDeg;
      _tiltDeg = pose.tiltDeg;
      _rollDeg = pose.rollDeg;
    }
    if (!isBleConnected) return;

    _writeInFlight = true;
    try {
      await _sendPacket(
        _builder.buildSetAxisAngle(WeebillAxis.tilt, pose.tiltDeg),
        'Path Tilt ${pose.tiltDeg.toStringAsFixed(1)}°',
        logMotion: false,
      );
      await _sendPacket(
        _builder.buildSetAxisAngle(WeebillAxis.roll, pose.rollDeg),
        'Path Roll ${pose.rollDeg.toStringAsFixed(1)}°',
        logMotion: false,
      );
      await _sendPacket(
        _builder.buildSetAxisAngle(WeebillAxis.pan, pose.panDeg),
        'Path Pan ${pose.panDeg.toStringAsFixed(1)}°',
        logMotion: false,
      );
    } finally {
      _writeInFlight = false;
    }
  }

  Future<void> _dispatchManualOutput(GimbalControlOutput out) async {
    if (!isBleConnected) return;

    final axisValues = <WeebillAxis, double>{
      WeebillAxis.tilt: out.tilt,
      WeebillAxis.roll: out.roll,
      WeebillAxis.pan: out.pan,
    };

    final packets = <(Uint8List, String)>[];

    for (final entry in axisValues.entries) {
      final axis = entry.key;
      final value = entry.value;
      if (value.abs() > 0.001) {
        final pkt = _builder.buildAxisVelocity(
          axis,
          value,
          config: _protocolConfig,
        );
        packets.add((
          pkt,
          '${axis.name.toUpperCase()} ${(value * 100).round()}%',
        ));
        _neutralRepeatsRemaining[axis] = 2;
      } else {
        final remaining = _neutralRepeatsRemaining[axis] ?? 0;
        if (remaining > 0) {
          final pkt = _builder.buildAxisVelocity(
            axis,
            0.0,
            config: _protocolConfig,
          );
          packets.add((pkt, '${axis.name.toUpperCase()} STOP (2048)'));
          _neutralRepeatsRemaining[axis] = remaining - 1;
        }
      }
    }

    if (packets.isEmpty) return;

    _writeInFlight = true;
    try {
      for (final (pkt, summary) in packets) {
        await _sendPacket(pkt, summary, logMotion: false);
      }
    } finally {
      _writeInFlight = false;
    }
  }

  Future<void> _sendNeutralStopBurst() async {
    _neutralRepeatsRemaining.updateAll((_, _) => 0);
    if (!isBleConnected) return;
    _writeInFlight = true;
    try {
      for (var repeat = 0; repeat < 2; repeat++) {
        for (final pkt in _builder.buildAllNeutral(config: _protocolConfig)) {
          await _sendPacket(pkt, 'Motion Stop Neutral', logMotion: false);
        }
      }
    } finally {
      _writeInFlight = false;
    }
  }

  Future<void> _queryInitialInfo() async {
    await Future<void>.delayed(const Duration(milliseconds: 120));
    if (!isBleConnected) return;
    await _sendPacket(_builder.buildQuerySoftwareVersion(), 'Query Firmware');
    await _sendPacket(_builder.buildQueryBattery(), 'Query Battery');
  }

  Future<void> _queryAxisPositionsQuiet() async {
    if (!isBleConnected) return;
    await _sendPacket(
      _builder.buildQueryAxisPosition(WeebillAxis.tilt),
      'Query Tilt Pos',
      logMotion: false,
    );
    await _sendPacket(
      _builder.buildQueryAxisPosition(WeebillAxis.roll),
      'Query Roll Pos',
      logMotion: false,
    );
    await _sendPacket(
      _builder.buildQueryAxisPosition(WeebillAxis.pan),
      'Query Pan Pos',
      logMotion: false,
    );
  }

  Future<void> _onTelemetryTick() async {
    if (!isBleConnected) return;
    _telemetryTick++;
    if (_telemetryTick % 30 == 0) {
      await _sendPacket(_builder.buildQueryBattery(), 'Query Battery');
    }
    if (_currentOutput.isMoving || isMotionPlaying) return;
    await _queryAxisPositionsQuiet();
  }

  /// Queries fresh axis positions over BLE when connected and returns current pose.
  Future<GimbalPose> captureFreshPose() async {
    if (isBleConnected) {
      await _queryAxisPositionsQuiet();
      await Future<void>.delayed(const Duration(milliseconds: 180));
    }
    return GimbalPose(panDeg: _panDeg, tiltDeg: _tiltDeg, rollDeg: _rollDeg);
  }

  Future<void> setGimbalMode(WeebillMode mode) async {
    _activeMode = mode;
    notifyListeners();
    if (!isBleConnected) return;
    await _sendPacket(_builder.buildSetMode(mode), 'Set Mode ${mode.shortCode}');
  }

  Future<void> recenterGimbal() async {
    if (!isBleConnected) return;
    final packets = _builder.buildRecenter(config: _protocolConfig);
    for (final pkt in packets) {
      await _sendPacket(pkt, 'Recenter (${_protocolConfig.recenterMethod.name})');
    }
  }

  Future<void> emergencyStop() async {
    _goToTimer?.cancel();
    _goToTimer = null;
    if (_isRecordingPath) {
      _recordingStopwatch.stop();
      _isRecordingPath = false;
      _recordedSamples.clear();
    }
    _playbackStopwatch
      ..stop()
      ..reset();
    _preRollStopwatch
      ..stop()
      ..reset();
    _playerPhase = MotionPlayerPhase.idle;
    _playbackProgress = 0.0;
    _playbackElapsedSec = 0.0;
    _isPlaybackHolding = false;

    _processor.resetState();
    _touchX = 0.0;
    _touchY = 0.0;
    _touchRoll = 0.0;
    _touchActive = false;
    _neutralRepeatsRemaining.updateAll((_, _) => 0);
    _currentOutput = GimbalControlOutput(
      activeSpeedTier: _processor.config.baseSpeedTier,
    );
    if (!isBleConnected) {
      _stopDispatchLoops();
    }
    notifyListeners();

    if (!isBleConnected) return;
    final neutrals = _builder.buildAllNeutral(config: _protocolConfig);
    for (final pkt in neutrals) {
      await _sendPacket(pkt, 'Emergency Neutral');
    }
  }

  // Motion Program CRUD & Recording / Playback controls
  MotionProgram? _findProgramById(String? id) {
    if (id == null) return null;
    for (final p in _programs) {
      if (p.id == id) return p;
    }
    return null;
  }

  void _replaceProgram(MotionProgram updated) {
    final idx = _programs.indexWhere((p) => p.id == updated.id);
    if (idx < 0) return;
    _programs = List<MotionProgram>.from(_programs)..[idx] = updated;
    _persistPrograms();
    notifyListeners();
  }

  void selectProgram(String id) {
    if (_selectedProgramId == id) return;
    _selectedProgramId = id;
    notifyListeners();
  }

  MotionProgram createKeyframeProgram({String? name}) {
    final now = DateTime.now();
    final created = MotionProgram(
      id: 'prog_kf_${now.microsecondsSinceEpoch}',
      name: name ?? 'Keyframes ${_programs.length + 1}',
      kind: MotionProgramKind.keyframes,
      createdAt: now,
    );
    _programs = <MotionProgram>[created, ..._programs];
    _selectedProgramId = created.id;
    _persistPrograms();
    notifyListeners();
    return created;
  }

  void deleteProgram(String id) {
    if (_playbackProgramId == id && (isMotionPlaying || isMotionPaused)) {
      unawaited(stopMotionPlayback());
    }
    _programs = _programs.where((p) => p.id != id).toList();
    if (_programs.isEmpty) {
      _programs = MotionProgram.starterPresets();
    }
    if (_selectedProgramId == id) {
      _selectedProgramId = _programs.first.id;
    }
    _persistPrograms();
    notifyListeners();
  }

  void renameProgram(String id, String newName) {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;
    final prog = _findProgramById(id);
    if (prog == null) return;
    _replaceProgram(prog.copyWith(name: trimmed));
  }

  MotionProgram? duplicateProgram(String id) {
    final prog = _findProgramById(id);
    if (prog == null) return null;
    final now = DateTime.now();
    final copy = prog.copyWith(
      id: 'prog_copy_${now.microsecondsSinceEpoch}',
      name: '${prog.name} (Copy)',
      createdAt: now,
    );
    _programs = <MotionProgram>[copy, ..._programs];
    _selectedProgramId = copy.id;
    _persistPrograms();
    notifyListeners();
    return copy;
  }

  void updateProgramSettings(
    String id, {
    PlaybackRepeatMode? repeatMode,
    double? playbackSpeed,
    MotionDriveMode? driveMode,
    bool? returnToStartFirst,
    SpeedCurve? pathSpeedCurve,
  }) {
    final prog = _findProgramById(id);
    if (prog == null) return;
    _replaceProgram(
      prog.copyWith(
        repeatMode: repeatMode,
        playbackSpeed: playbackSpeed,
        driveMode: driveMode,
        returnToStartFirst: returnToStartFirst,
        pathSpeedCurve: pathSpeedCurve,
      ),
    );
  }

  Future<MotionKeyframe> captureKeyframeToSelected({String? label}) async {
    final pose = await captureFreshPose();
    var prog = selectedProgram;
    if (prog == null || prog.kind != MotionProgramKind.keyframes) {
      prog = createKeyframeProgram();
    }
    final nextIndex = prog.keyframes.length + 1;
    final kf = MotionKeyframe(
      id: 'kf_${DateTime.now().microsecondsSinceEpoch}',
      label: label ?? 'Point $nextIndex',
      pose: pose,
      transitionSec: 3.0,
      holdSec: 0.5,
      easing: MotionEasing.easeInOutCubic,
      gimbalMode: _activeMode,
    );
    _replaceProgram(
      prog.copyWith(keyframes: <MotionKeyframe>[...prog.keyframes, kf]),
    );
    return kf;
  }

  void updateKeyframe(
    String programId,
    String keyframeId,
    MotionKeyframe updated,
  ) {
    final prog = _findProgramById(programId);
    if (prog == null) return;
    final next = prog.keyframes
        .map((k) => k.id == keyframeId ? updated : k)
        .toList();
    _replaceProgram(prog.copyWith(keyframes: next));
  }

  void removeKeyframe(String programId, String keyframeId) {
    final prog = _findProgramById(programId);
    if (prog == null) return;
    final next = prog.keyframes.where((k) => k.id != keyframeId).toList();
    _replaceProgram(prog.copyWith(keyframes: next));
  }

  void reorderKeyframes(String programId, int oldIndex, int newIndex) {
    final prog = _findProgramById(programId);
    if (prog == null) return;
    final items = List<MotionKeyframe>.from(prog.keyframes);
    if (oldIndex < 0 || oldIndex >= items.length) return;
    var target = newIndex;
    if (oldIndex < target) target -= 1;
    target = target.clamp(0, items.length - 1);
    final moved = items.removeAt(oldIndex);
    items.insert(target, moved);
    _replaceProgram(prog.copyWith(keyframes: items));
  }

  Future<void> goToKeyframePose(GimbalPose target) async {
    if (isMotionPlaying || isMotionPaused) {
      await stopMotionPlayback(sendNeutral: false);
    }
    _goToTimer?.cancel();
    final start = await captureFreshPose();
    const steps = 20;
    var step = 0;
    _goToTimer = Timer.periodic(const Duration(milliseconds: 50), (timer) {
      step++;
      final progress = (step / steps).clamp(0.0, 1.0);
      final pose = MotionTrajectoryEvaluator.evaluateTransitionToStart(
        start,
        target,
        progress,
      );
      unawaited(_dispatchPositionPose(pose));
      notifyListeners();
      if (step >= steps) {
        timer.cancel();
        _goToTimer = null;
      }
    });
  }

  Future<void> startPathRecording({String? name}) async {
    if (_isRecordingPath) return;
    if (isMotionPlaying || isMotionPaused) {
      await stopMotionPlayback(sendNeutral: false);
    }
    _goToTimer?.cancel();
    _goToTimer = null;

    final startPose = await captureFreshPose();
    _recordingStartPose = startPose;
    _deadReckonPose = startPose;
    _recordingName = name;
    _recordingTickCounter = 0;
    _recordedSamples
      ..clear()
      ..add(
        RecordedMotionSample(
          elapsedMs: 0,
          panVel: _currentOutput.pan,
          tiltVel: _currentOutput.tilt,
          rollVel: _currentOutput.roll,
          pose: startPose,
        ),
      );

    _recordingStopwatch
      ..reset()
      ..start();
    _isRecordingPath = true;
    _ensureMotionTimerRunning();
    notifyListeners();
  }

  Future<MotionProgram?> stopPathRecording() async {
    if (!_isRecordingPath) return null;
    _recordingStopwatch.stop();
    _isRecordingPath = false;

    final elapsedMs = math.max(100, _recordingStopwatch.elapsedMilliseconds);
    _recordedSamples.add(
      RecordedMotionSample(
        elapsedMs: elapsedMs,
        panVel: 0.0,
        tiltVel: 0.0,
        rollVel: 0.0,
        pose: _deadReckonPose,
      ),
    );

    final now = DateTime.now();
    final recorded = MotionProgram(
      id: 'prog_rec_${now.microsecondsSinceEpoch}',
      name: _recordingName ?? 'Recorded Take ${_programs.length + 1}',
      kind: MotionProgramKind.recordedPath,
      createdAt: now,
      samples: List<RecordedMotionSample>.unmodifiable(_recordedSamples),
      startPose: _recordingStartPose,
      driveMode: MotionDriveMode.velocity,
    );
    _recordedSamples.clear();
    _recordingName = null;

    _programs = <MotionProgram>[recorded, ..._programs];
    _selectedProgramId = recorded.id;
    _persistPrograms();
    if (!isBleConnected && !isMotionPlaying) {
      _stopDispatchLoops();
    }
    notifyListeners();
    return recorded;
  }

  MotionProgram? convertSelectedRecordingToKeyframes({int maxKeyframes = 6}) {
    final prog = selectedProgram;
    if (prog == null || prog.kind != MotionProgramKind.recordedPath) {
      return null;
    }
    final converted = MotionTrajectoryEvaluator.convertRecordedPathToKeyframes(
      prog,
      maxKeyframes: maxKeyframes,
    );
    _programs = <MotionProgram>[converted, ..._programs];
    _selectedProgramId = converted.id;
    _persistPrograms();
    notifyListeners();
    return converted;
  }

  Future<void> startMotionPlayback({bool reverse = false}) async {
    if (_isRecordingPath) {
      await stopPathRecording();
    }
    final prog = selectedProgram;
    if (prog == null || !prog.isPlayable) return;
    _goToTimer?.cancel();
    _goToTimer = null;

    _playbackProgramId = prog.id;
    _playbackProgress = 0.0;
    _playbackElapsedSec = 0.0;
    _activeSegmentIndex = 0;
    _isPlaybackHolding = false;
    _playbackReverse = reverse;
    _lastAppliedPlaybackMode = null;

    if (prog.returnToStartFirst) {
      final entryTarget = reverse
          ? (prog.kind == MotionProgramKind.keyframes
              ? prog.keyframes.last.pose
              : prog.samples.last.pose)
          : prog.entryPose;
      if (entryTarget != null) {
        final current = await captureFreshPose();
        final panDiff =
            GimbalPose.shortestAngleDelta(current.panDeg, entryTarget.panDeg).abs();
        final tiltDiff = (current.tiltDeg - entryTarget.tiltDeg).abs();
        final rollDiff = (current.rollDeg - entryTarget.rollDeg).abs();
        if (panDiff > 1.5 || tiltDiff > 1.5 || rollDiff > 1.5) {
          _preRollStartPose = current;
          _preRollTargetPose = entryTarget;
          _playbackStopwatch
            ..stop()
            ..reset();
          _preRollStopwatch
            ..reset()
            ..start();
          _playerPhase = MotionPlayerPhase.movingToStart;
          _ensureMotionTimerRunning();
          notifyListeners();
          return;
        }
      }
    }

    _preRollStopwatch
      ..stop()
      ..reset();
    _playbackStopwatch
      ..reset()
      ..start();
    _playerPhase = MotionPlayerPhase.playing;
    _ensureMotionTimerRunning();
    notifyListeners();
  }

  void pauseMotionPlayback() {
    if (!isMotionPlaying) return;
    _phaseBeforePause = _playerPhase;
    _playbackStopwatch.stop();
    _preRollStopwatch.stop();
    _playerPhase = MotionPlayerPhase.paused;
    unawaited(_sendNeutralStopBurst());
    _currentOutput = GimbalControlOutput(
      activeSpeedTier: _processor.config.baseSpeedTier,
    );
    notifyListeners();
  }

  void resumeMotionPlayback() {
    if (_playerPhase != MotionPlayerPhase.paused) return;
    _playerPhase = _phaseBeforePause;
    if (_playerPhase == MotionPlayerPhase.movingToStart) {
      _preRollStopwatch.start();
    } else {
      _playbackStopwatch.start();
    }
    _ensureMotionTimerRunning();
    notifyListeners();
  }

  Future<void> stopMotionPlayback({bool sendNeutral = true}) async {
    if (_playerPhase == MotionPlayerPhase.idle) return;
    _playbackStopwatch
      ..stop()
      ..reset();
    _preRollStopwatch
      ..stop()
      ..reset();
    _playerPhase = MotionPlayerPhase.idle;
    _playbackProgress = 0.0;
    _playbackElapsedSec = 0.0;
    _activeSegmentIndex = 0;
    _isPlaybackHolding = false;
    _lastAppliedPlaybackMode = null;
    if (sendNeutral) {
      await _sendNeutralStopBurst();
    }
    _currentOutput = GimbalControlOutput(
      activeSpeedTier: _processor.config.baseSpeedTier,
    );
    if (!isBleConnected && !_isRecordingPath) {
      _stopDispatchLoops();
    }
    notifyListeners();
  }

  void setJoyConOverrideStopsPlayback(bool value) {
    _joyConOverrideStopsPlayback = value;
    notifyListeners();
  }

  String exportSelectedProgramJson() {
    final prog = selectedProgram;
    if (prog == null) return '';
    return const JsonEncoder.withIndent('  ').convert(prog.toJson());
  }

  Future<bool> importProgramFromJson(String rawJson) async {
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map<dynamic, dynamic>) return false;
      final parsed = MotionProgram.fromJson(Map<String, dynamic>.from(decoded));
      final unique = parsed.copyWith(
        id: 'prog_imp_${DateTime.now().microsecondsSinceEpoch}',
      );
      _programs = <MotionProgram>[unique, ..._programs];
      _selectedProgramId = unique.id;
      _persistPrograms();
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _sendPacket(
    Uint8List packet,
    String summary, {
    bool logMotion = true,
  }) async {
    if (!isBleConnected) return;
    try {
      await _transport.writePacket(packet);
      if (logMotion) {
        _appendLog(
          PacketLogEntry(
            timestamp: DateTime.now(),
            isTx: true,
            hex: bytesToHex(packet, separator: ' '),
            summary: summary,
          ),
        );
      }
    } catch (e) {
      _bleErrorMessage = 'Write error: $e';
      notifyListeners();
    }
  }

  void _handleIncomingBytes(Uint8List chunk) {
    final messages = _parser.addBytes(chunk);
    var updated = false;
    for (final msg in messages) {
      switch (msg) {
        case WeebillHeartbeat():
          if (msg.mode != null) {
            _activeMode = msg.mode!;
          }
          _axisLocked = msg.axisLocked;
          _lastHeartbeatTime = DateTime.now();
          updated = true;
        case WeebillCommandResponse():
          if (msg.commandId == WeebillCommandId.getSoftwareVersion &&
              msg.softwareVersion != null) {
            _softwareVersion = msg.softwareVersion;
            _appendLog(
              PacketLogEntry(
                timestamp: DateTime.now(),
                isTx: false,
                hex: bytesToHex(msg.rawBytes, separator: ' '),
                summary: 'FW v${_softwareVersion!.toStringAsFixed(2)}',
              ),
            );
            updated = true;
          } else if (msg.commandId == WeebillCommandId.getBatteryOrSetTiltPos &&
              msg.batteryPercent != null) {
            _batteryPercent = msg.batteryPercent;
            _appendLog(
              PacketLogEntry(
                timestamp: DateTime.now(),
                isTx: false,
                hex: bytesToHex(msg.rawBytes, separator: ' '),
                summary: 'Battery ${_batteryPercent!.round()}%',
              ),
            );
            updated = true;
          } else if (msg.commandId == WeebillCommandId.getTiltPos &&
              msg.axisDegrees != null) {
            _tiltDeg = msg.axisDegrees!;
            if (_isRecordingPath) {
              _deadReckonPose = _deadReckonPose.copyWith(tiltDeg: _tiltDeg);
            }
            updated = true;
          } else if (msg.commandId == WeebillCommandId.getRollPos &&
              msg.axisDegrees != null) {
            _rollDeg = msg.axisDegrees!;
            if (_isRecordingPath) {
              _deadReckonPose = _deadReckonPose.copyWith(rollDeg: _rollDeg);
            }
            updated = true;
          } else if (msg.commandId == WeebillCommandId.getPanPos &&
              msg.axisDegrees != null) {
            _panDeg = msg.axisDegrees!;
            if (_isRecordingPath) {
              _deadReckonPose = _deadReckonPose.copyWith(panDeg: _panDeg);
            }
            updated = true;
          }
      }
    }
    if (updated) {
      notifyListeners();
    }
  }

  void _appendLog(PacketLogEntry entry) {
    _packetLog.insert(0, entry);
    if (_packetLog.length > _maxLogEntries) {
      _packetLog.removeRange(_maxLogEntries, _packetLog.length);
    }
  }

  void clearPacketLog() {
    _packetLog.clear();
    notifyListeners();
  }

  // Config & calibration actions
  void setJoyConSide(JoyConSide side, {bool resetBindingsToDefaults = true}) {
    if (resetBindingsToDefaults) {
      _processor.config = JoyConConfig.defaultsFor(side).copyWith(
        stickRotation: _processor.config.stickRotation,
        deadzone: _processor.config.deadzone,
        responseCurve: _processor.config.responseCurve,
        precisionScale: _processor.config.precisionScale,
        normalScale: _processor.config.normalScale,
        fastScale: _processor.config.fastScale,
        buttonRollSpeed: _processor.config.buttonRollSpeed,
        invertPan: _processor.config.invertPan,
        invertTilt: _processor.config.invertTilt,
        invertRoll: _processor.config.invertRoll,
        sendRateHz: _processor.config.sendRateHz,
      );
    } else {
      _processor.config = _processor.config.copyWith(side: side);
    }
    _recomputeOutput();
  }

  void rotateStickNext() {
    updateJoyConConfig(
      _processor.config.copyWith(
        stickRotation: _processor.config.stickRotation.next(),
      ),
    );
  }

  StickRotation calibrateStickUpFromCurrent() {
    final (rx, ry) = unrotatedStick;
    final suggested = JoyConInputProcessor.suggestRotationForUpPush(rx, ry);
    updateJoyConConfig(_processor.config.copyWith(stickRotation: suggested));
    return suggested;
  }

  void setBaseSpeedTier(SpeedTier tier) {
    updateJoyConConfig(_processor.config.copyWith(baseSpeedTier: tier));
  }

  void updateJoyConConfig(JoyConConfig config) {
    final sendRateChanged = config.sendRateHz != _processor.config.sendRateHz;
    _processor.config = config;
    if (sendRateChanged) {
      _restartMotionTimerIfRunning();
    }
    _recomputeOutput();
  }

  void resetBindingsToDefaults(JoyConSide side) {
    final defaults = JoyConConfig.defaultsFor(side);
    updateJoyConConfig(
      _processor.config.copyWith(side: side, bindings: defaults.bindings),
    );
  }

  void startListeningForBinding(GimbalAction action) {
    _rawCaptureFallbackTimer?.cancel();
    _rawCaptureFallbackTimer = null;
    _listeningForAction = action;
    notifyListeners();
  }

  void cancelBindingCapture() {
    _rawCaptureFallbackTimer?.cancel();
    _rawCaptureFallbackTimer = null;
    _listeningForAction = null;
    notifyListeners();
  }

  void clearBinding(GimbalAction action) {
    final updated = Map<GimbalAction, InputTrigger>.from(
      _processor.config.bindings,
    )..remove(action);
    updateJoyConConfig(_processor.config.copyWith(bindings: updated));
  }

  void _assignBinding(GimbalAction action, InputTrigger trigger) {
    final updated = Map<GimbalAction, InputTrigger>.from(
      _processor.config.bindings,
    );
    updated.removeWhere((_, existing) => existing == trigger);
    updated[action] = trigger;
    _listeningForAction = null;
    updateJoyConConfig(_processor.config.copyWith(bindings: updated));
  }

  void updateProtocolConfig(WeebillProtocolConfig config) {
    _protocolConfig = config;
    notifyListeners();
  }

  @override
  void dispose() {
    _goToTimer?.cancel();
    _motionTimer?.cancel();
    _telemetryTimer?.cancel();
    _rawCaptureFallbackTimer?.cancel();
    _recordingStopwatch.stop();
    _playbackStopwatch.stop();
    _preRollStopwatch.stop();
    _scanSub?.cancel();
    _connStatusSub?.cancel();
    _incomingSub?.cancel();
    _gamepadConnSub?.cancel();
    _gamepadDisconnSub?.cancel();
    _gamepadNormSub?.cancel();
    _gamepadRawSub?.cancel();
    unawaited(_transport.dispose());
    super.dispose();
  }
}
