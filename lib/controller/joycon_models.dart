import 'package:gamepads/gamepads.dart';
import 'package:weebill_joycon/motion/speed_curve.dart';
import 'package:weebill_joycon/protocol/weebill_protocol.dart';

/// Identifies which single Nintendo Switch Joy-Con is held one-handed.
enum JoyConSide {
  left(label: 'Left Joy-Con (L)'),
  right(label: 'Right Joy-Con (R)');

  const JoyConSide({required this.label});
  final String label;

  /// Detects Left vs Right Joy-Con from the OS gamepad device name.
  static JoyConSide? detectFromName(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('joy-con (l)') ||
        lower.contains('joycon (l)') ||
        lower.contains('joy-con l') ||
        lower.endsWith('(l)')) {
      return JoyConSide.left;
    }
    if (lower.contains('joy-con (r)') ||
        lower.contains('joycon (r)') ||
        lower.contains('joy-con r') ||
        lower.endsWith('(r)')) {
      return JoyConSide.right;
    }
    return null;
  }
}

/// Compensates for OS-specific Joy-Con thumbstick axis orientation.
enum StickRotation {
  deg0(label: '0° (Standard)'),
  deg90Cw(label: '90° CW'),
  deg180(label: '180°'),
  deg90Ccw(label: '90° CCW');

  const StickRotation({required this.label});
  final String label;

  StickRotation next() {
    return values[(index + 1) % values.length];
  }

  (double, double) transform(double x, double y) {
    return switch (this) {
      StickRotation.deg0 => (x, y),
      StickRotation.deg90Cw => (y, -x),
      StickRotation.deg180 => (-x, -y),
      StickRotation.deg90Ccw => (-y, x),
    };
  }
}

/// Speed sensitivity preset for gimbal motion.
enum SpeedTier {
  precision(label: 'Precision', shortLabel: 'PREC'),
  normal(label: 'Normal', shortLabel: 'NORM'),
  fast(label: 'Fast', shortLabel: 'FAST');

  const SpeedTier({required this.label, required this.shortLabel});
  final String label;
  final String shortLabel;

  SpeedTier next() {
    return values[(index + 1) % values.length];
  }
}

/// Actions assignable to single Joy-Con buttons or triggers.
enum GimbalAction {
  modePf(
    label: 'Mode: Pan Follow (PF)',
    shortLabel: 'PF',
    mode: WeebillMode.pf,
  ),
  modeLock(
    label: 'Mode: Lock (L)',
    shortLabel: 'Lock',
    mode: WeebillMode.lock,
  ),
  modeFollow(
    label: 'Mode: Follow (F)',
    shortLabel: 'Follow',
    mode: WeebillMode.follow,
  ),
  modePov(
    label: 'Mode: POV',
    shortLabel: 'POV',
    mode: WeebillMode.pov,
  ),
  modeVortex(
    label: 'Mode: Vortex (V)',
    shortLabel: 'Vortex',
    mode: WeebillMode.vortex,
  ),
  modeGo(
    label: 'Mode: Go (Sport)',
    shortLabel: 'Go',
    mode: WeebillMode.go,
  ),
  recenter(
    label: 'Recenter Gimbal',
    shortLabel: 'Recenter',
  ),
  rollCcw(
    label: 'Roll Left (CCW)',
    shortLabel: 'Roll -',
    isContinuousHold: true,
  ),
  rollCw(
    label: 'Roll Right (CW)',
    shortLabel: 'Roll +',
    isContinuousHold: true,
  ),
  rollModifier(
    label: 'Hold: Stick X Controls Roll',
    shortLabel: 'Roll Mod',
    isContinuousHold: true,
  ),
  precisionHold(
    label: 'Hold: Precision Speed',
    shortLabel: 'Precision',
    isContinuousHold: true,
  ),
  boostHold(
    label: 'Hold: Boost Speed',
    shortLabel: 'Boost',
    isContinuousHold: true,
  ),
  cycleSpeed(
    label: 'Cycle Speed Tier',
    shortLabel: 'Speed',
  ),
  cycleMode(
    label: 'Cycle Gimbal Mode',
    shortLabel: 'Mode +',
  ),
  addKeyframe(
    label: 'Motion: Add Keyframe',
    shortLabel: 'Key+',
  ),
  toggleRecordPath(
    label: 'Motion: Record / Stop Path',
    shortLabel: 'Rec',
  ),
  playStopMotion(
    label: 'Motion: Play / Stop Path',
    shortLabel: 'Play',
  );

  const GimbalAction({
    required this.label,
    required this.shortLabel,
    this.isContinuousHold = false,
    this.mode,
  });

  final String label;
  final String shortLabel;
  final bool isContinuousHold;
  final WeebillMode? mode;
}

/// Normalized or raw hardware trigger bound to a [GimbalAction].
class InputTrigger {
  const InputTrigger.button(GamepadButton this.button)
      : triggerAxis = null,
        rawKey = null;

  const InputTrigger.axis(GamepadAxis this.triggerAxis)
      : button = null,
        rawKey = null;

  const InputTrigger.raw(String this.rawKey)
      : button = null,
        triggerAxis = null;

  final GamepadButton? button;
  final GamepadAxis? triggerAxis;
  final String? rawKey;

  String labelForSide(JoyConSide side) {
    if (rawKey != null) return 'Raw: $rawKey';
    if (triggerAxis != null) {
      return switch (triggerAxis!) {
        GamepadAxis.leftTrigger =>
          side == JoyConSide.left ? 'ZL (Analog)' : 'ZL Axis',
        GamepadAxis.rightTrigger =>
          side == JoyConSide.right ? 'ZR (Analog)' : 'ZR Axis',
        _ => triggerAxis!.name,
      };
    }
    if (button == null) return 'Unbound';
    if (side == JoyConSide.left) {
      return switch (button!) {
        GamepadButton.dpadUp => '▲ Up',
        GamepadButton.dpadDown => '▼ Down',
        GamepadButton.dpadLeft => '◀ Left',
        GamepadButton.dpadRight => '▶ Right',
        GamepadButton.leftBumper => 'L',
        GamepadButton.leftTrigger => 'ZL',
        GamepadButton.back => '- (Minus)',
        GamepadButton.leftStick => 'L3 (Stick Press)',
        GamepadButton.home => 'Capture',
        GamepadButton.rightBumper => 'SL / RB',
        GamepadButton.rightTrigger => 'SR / RT',
        _ => button!.name,
      };
    }
    return switch (button!) {
      GamepadButton.a => 'B (Bottom)',
      GamepadButton.b => 'A (Right)',
      GamepadButton.x => 'Y (Left)',
      GamepadButton.y => 'X (Top)',
      GamepadButton.rightBumper => 'R',
      GamepadButton.rightTrigger => 'ZR',
      GamepadButton.start => '+ (Plus)',
      GamepadButton.rightStick => 'R3 (Stick Press)',
      GamepadButton.home => 'Home',
      GamepadButton.leftBumper => 'SL / LB',
      GamepadButton.leftTrigger => 'SR / LT',
      _ => button!.name,
    };
  }

  @override
  bool operator ==(Object other) {
    return other is InputTrigger &&
        other.button == button &&
        other.triggerAxis == triggerAxis &&
        other.rawKey == rawKey;
  }

  @override
  int get hashCode => Object.hash(button, triggerAxis, rawKey);
}

/// User configuration for single Joy-Con ergonomics and gimbal response.
class JoyConConfig {
  const JoyConConfig({
    this.side = JoyConSide.right,
    this.stickRotation = StickRotation.deg0,
    this.baseSpeedTier = SpeedTier.normal,
    this.deadzone = 0.12,
    this.responseCurve = 1.8,
    this.stickSpeedCurve,
    this.precisionScale = 0.35,
    this.normalScale = 0.70,
    this.fastScale = 1.00,
    this.buttonRollSpeed = 0.65,
    this.invertPan = false,
    this.invertTilt = false,
    this.invertRoll = false,
    this.sendRateHz = 20,
    required this.bindings,
  });

  final JoyConSide side;
  final StickRotation stickRotation;
  final SpeedTier baseSpeedTier;
  final double deadzone;
  final double responseCurve;
  final SpeedCurve? stickSpeedCurve;
  final double precisionScale;
  final double normalScale;
  final double fastScale;
  final double buttonRollSpeed;
  final bool invertPan;
  final bool invertTilt;
  final bool invertRoll;
  final int sendRateHz;
  final Map<GimbalAction, InputTrigger> bindings;

  factory JoyConConfig.defaultsFor(JoyConSide side) {
    if (side == JoyConSide.left) {
      return const JoyConConfig(
        side: JoyConSide.left,
        bindings: <GimbalAction, InputTrigger>{
          GimbalAction.modePf: InputTrigger.button(GamepadButton.dpadUp),
          GimbalAction.modeFollow: InputTrigger.button(GamepadButton.dpadRight),
          GimbalAction.modeLock: InputTrigger.button(GamepadButton.dpadDown),
          GimbalAction.modePov: InputTrigger.button(GamepadButton.dpadLeft),
          GimbalAction.recenter: InputTrigger.button(GamepadButton.leftStick),
          GimbalAction.cycleSpeed: InputTrigger.button(GamepadButton.back),
          GimbalAction.modeVortex: InputTrigger.button(GamepadButton.home),
          GimbalAction.rollModifier: InputTrigger.button(GamepadButton.leftBumper),
          GimbalAction.precisionHold: InputTrigger.button(GamepadButton.leftTrigger),
        },
      );
    }
    return const JoyConConfig(
      side: JoyConSide.right,
      bindings: <GimbalAction, InputTrigger>{
        GimbalAction.modePf: InputTrigger.button(GamepadButton.y),
        GimbalAction.modeFollow: InputTrigger.button(GamepadButton.b),
        GimbalAction.modeLock: InputTrigger.button(GamepadButton.a),
        GimbalAction.modePov: InputTrigger.button(GamepadButton.x),
        GimbalAction.recenter: InputTrigger.button(GamepadButton.rightStick),
        GimbalAction.cycleSpeed: InputTrigger.button(GamepadButton.start),
        GimbalAction.modeVortex: InputTrigger.button(GamepadButton.home),
        GimbalAction.rollModifier: InputTrigger.button(GamepadButton.rightBumper),
        GimbalAction.precisionHold: InputTrigger.button(GamepadButton.rightTrigger),
      },
    );
  }

  double scaleForTier(SpeedTier tier) {
    return switch (tier) {
      SpeedTier.precision => precisionScale,
      SpeedTier.normal => normalScale,
      SpeedTier.fast => fastScale,
    };
  }

  JoyConConfig copyWith({
    JoyConSide? side,
    StickRotation? stickRotation,
    SpeedTier? baseSpeedTier,
    double? deadzone,
    double? responseCurve,
    SpeedCurve? stickSpeedCurve,
    bool clearStickSpeedCurve = false,
    double? precisionScale,
    double? normalScale,
    double? fastScale,
    double? buttonRollSpeed,
    bool? invertPan,
    bool? invertTilt,
    bool? invertRoll,
    int? sendRateHz,
    Map<GimbalAction, InputTrigger>? bindings,
  }) {
    return JoyConConfig(
      side: side ?? this.side,
      stickRotation: stickRotation ?? this.stickRotation,
      baseSpeedTier: baseSpeedTier ?? this.baseSpeedTier,
      deadzone: deadzone ?? this.deadzone,
      responseCurve: responseCurve ?? this.responseCurve,
      stickSpeedCurve: clearStickSpeedCurve
          ? null
          : (stickSpeedCurve ?? this.stickSpeedCurve),
      precisionScale: precisionScale ?? this.precisionScale,
      normalScale: normalScale ?? this.normalScale,
      fastScale: fastScale ?? this.fastScale,
      buttonRollSpeed: buttonRollSpeed ?? this.buttonRollSpeed,
      invertPan: invertPan ?? this.invertPan,
      invertTilt: invertTilt ?? this.invertTilt,
      invertRoll: invertRoll ?? this.invertRoll,
      sendRateHz: sendRateHz ?? this.sendRateHz,
      bindings: bindings ?? this.bindings,
    );
  }
}

/// Real-time processed gimbal axis velocities and active modifier state.
class GimbalControlOutput {
  const GimbalControlOutput({
    this.pan = 0.0,
    this.tilt = 0.0,
    this.roll = 0.0,
    this.activeSpeedTier = SpeedTier.normal,
    this.isRollModifierActive = false,
    this.isPrecisionHeld = false,
    this.isBoostHeld = false,
  });

  final double pan;
  final double tilt;
  final double roll;
  final SpeedTier activeSpeedTier;
  final bool isRollModifierActive;
  final bool isPrecisionHeld;
  final bool isBoostHeld;

  bool get isMoving => pan != 0.0 || tilt != 0.0 || roll != 0.0;
}
