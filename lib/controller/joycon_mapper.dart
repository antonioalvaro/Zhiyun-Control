import 'dart:math' as math;

import 'package:gamepads/gamepads.dart';
import 'package:weebill_joycon/controller/joycon_models.dart';

/// Processes raw and normalized single Joy-Con events into smoothed gimbal velocities
/// and rising-edge discrete actions.
class JoyConInputProcessor {
  JoyConInputProcessor({JoyConConfig? config})
      : config = config ?? JoyConConfig.defaultsFor(JoyConSide.right);

  JoyConConfig config;

  double _leftStickX = 0.0;
  double _leftStickY = 0.0;
  double _rightStickX = 0.0;
  double _rightStickY = 0.0;
  double _leftTriggerAnalog = 0.0;
  double _rightTriggerAnalog = 0.0;

  final Set<GamepadButton> _pressedButtons = <GamepadButton>{};
  final Set<String> _pressedRawKeys = <String>{};

  /// Unrotated dominant stick X in [-1.0, 1.0].
  double get unrotatedStickX => _selectDominantStick().$1;

  /// Unrotated dominant stick Y in [-1.0, 1.0].
  double get unrotatedStickY => _selectDominantStick().$2;

  /// Rotated stick X/Y in [-1.0, 1.0] after applying [JoyConConfig.stickRotation].
  (double, double) get rotatedStick {
    final (rawX, rawY) = _selectDominantStick();
    return config.stickRotation.transform(rawX, rawY);
  }

  /// Rescaled post-deadzone thumbstick magnitude in [0.0, 1.0].
  double get liveStickMagnitude {
    final (rotX, rotY) = rotatedStick;
    final mag = math.sqrt(rotX * rotX + rotY * rotY);
    if (mag <= config.deadzone || mag == 0.0) {
      return 0.0;
    }
    return ((math.min(1.0, mag) - config.deadzone) / (1.0 - config.deadzone))
        .clamp(0.0, 1.0);
  }

  Set<GamepadButton> get pressedButtons =>
      Set<GamepadButton>.unmodifiable(_pressedButtons);

  Set<String> get pressedRawKeys => Set<String>.unmodifiable(_pressedRawKeys);

  void resetState() {
    _leftStickX = 0.0;
    _leftStickY = 0.0;
    _rightStickX = 0.0;
    _rightStickY = 0.0;
    _leftTriggerAnalog = 0.0;
    _rightTriggerAnalog = 0.0;
    _pressedButtons.clear();
    _pressedRawKeys.clear();
  }

  /// Suggests the [StickRotation] that maps a physical UP stick push to (0, +1).
  static StickRotation suggestRotationForUpPush(double rawX, double rawY) {
    if (rawX.abs() < 0.25 && rawY.abs() < 0.25) {
      return StickRotation.deg0;
    }
    if (rawY.abs() >= rawX.abs()) {
      return rawY >= 0 ? StickRotation.deg0 : StickRotation.deg180;
    }
    return rawX < 0 ? StickRotation.deg90Cw : StickRotation.deg90Ccw;
  }

  /// Feeds a normalized gamepad event and returns any newly triggered discrete actions.
  List<GimbalAction> handleNormalizedEvent(NormalizedGamepadEvent event) {
    final triggered = <GimbalAction>[];

    if (event.axis != null) {
      switch (event.axis!) {
        case GamepadAxis.leftStickX:
          _leftStickX = event.value.clamp(-1.0, 1.0);
        case GamepadAxis.leftStickY:
          _leftStickY = event.value.clamp(-1.0, 1.0);
        case GamepadAxis.rightStickX:
          _rightStickX = event.value.clamp(-1.0, 1.0);
        case GamepadAxis.rightStickY:
          _rightStickY = event.value.clamp(-1.0, 1.0);
        case GamepadAxis.leftTrigger:
          final prev = _leftTriggerAnalog;
          _leftTriggerAnalog = event.value.clamp(0.0, 1.0);
          _handleAnalogTriggerEdge(
            axis: GamepadAxis.leftTrigger,
            digitalButton: GamepadButton.leftTrigger,
            previous: prev,
            current: _leftTriggerAnalog,
            triggered: triggered,
          );
        case GamepadAxis.rightTrigger:
          final prev = _rightTriggerAnalog;
          _rightTriggerAnalog = event.value.clamp(0.0, 1.0);
          _handleAnalogTriggerEdge(
            axis: GamepadAxis.rightTrigger,
            digitalButton: GamepadButton.rightTrigger,
            previous: prev,
            current: _rightTriggerAnalog,
            triggered: triggered,
          );
      }
      return triggered;
    }

    final button = event.button;
    if (button != null) {
      final isPressed = event.value >= 0.5;
      final wasPressed = _pressedButtons.contains(button);
      if (isPressed && !wasPressed) {
        _pressedButtons.add(button);
        triggered.addAll(_discreteActionsForButton(button));
      } else if (!isPressed && wasPressed) {
        _pressedButtons.remove(button);
      }
    }

    return triggered;
  }

  /// Feeds a raw [GamepadEvent] for unmapped/platform-specific keys (e.g., SL/SR).
  List<GimbalAction> handleRawEvent(GamepadEvent event) {
    if (event.type != KeyType.button) return const <GimbalAction>[];
    final key = event.key;
    final isPressed = event.value >= 0.5;
    final wasPressed = _pressedRawKeys.contains(key);
    final triggered = <GimbalAction>[];

    if (isPressed && !wasPressed) {
      _pressedRawKeys.add(key);
      for (final entry in config.bindings.entries) {
        if (entry.value.rawKey == key && !entry.key.isContinuousHold) {
          triggered.add(entry.key);
        }
      }
    } else if (!isPressed && wasPressed) {
      _pressedRawKeys.remove(key);
    }

    return triggered;
  }

  void _handleAnalogTriggerEdge({
    required GamepadAxis axis,
    required GamepadButton digitalButton,
    required double previous,
    required double current,
    required List<GimbalAction> triggered,
  }) {
    final wasHigh = previous >= 0.5;
    final isHigh = current >= 0.5;
    if (!wasHigh && isHigh) {
      for (final entry in config.bindings.entries) {
        if (entry.key.isContinuousHold) continue;
        final matchesAxis = entry.value.triggerAxis == axis;
        final matchesFallbackButton =
            entry.value.button == digitalButton &&
            !_pressedButtons.contains(digitalButton);
        if (matchesAxis || matchesFallbackButton) {
          triggered.add(entry.key);
        }
      }
    }
  }

  List<GimbalAction> _discreteActionsForButton(GamepadButton button) {
    final matches = <GimbalAction>[];
    for (final entry in config.bindings.entries) {
      if (entry.value.button == button && !entry.key.isContinuousHold) {
        matches.add(entry.key);
      }
    }
    return matches;
  }

  bool isActionHeld(GimbalAction action) {
    final trigger = config.bindings[action];
    if (trigger == null) return false;

    if (trigger.button != null) {
      if (_pressedButtons.contains(trigger.button)) return true;
      // Fallback: some OS drivers emit analog trigger axes instead of digital buttons.
      if (trigger.button == GamepadButton.leftTrigger &&
          _leftTriggerAnalog >= 0.5) {
        return true;
      }
      if (trigger.button == GamepadButton.rightTrigger &&
          _rightTriggerAnalog >= 0.5) {
        return true;
      }
    }

    if (trigger.triggerAxis == GamepadAxis.leftTrigger &&
        _leftTriggerAnalog >= 0.5) {
      return true;
    }
    if (trigger.triggerAxis == GamepadAxis.rightTrigger &&
        _rightTriggerAnalog >= 0.5) {
      return true;
    }

    if (trigger.rawKey != null && _pressedRawKeys.contains(trigger.rawKey)) {
      return true;
    }

    return false;
  }

  /// Computes current smoothed Pan, Tilt, and Roll outputs in [-1.0, 1.0].
  GimbalControlOutput computeOutput() {
    final isPrecisionHeld = isActionHeld(GimbalAction.precisionHold);
    final isBoostHeld = isActionHeld(GimbalAction.boostHold);
    final isRollMod = isActionHeld(GimbalAction.rollModifier);

    final effectiveTier = isPrecisionHeld
        ? SpeedTier.precision
        : (isBoostHeld ? SpeedTier.fast : config.baseSpeedTier);
    final speedScale = config.scaleForTier(effectiveTier);

    final (rawX, rawY) = _selectDominantStick();
    final (rotX, rotY) = config.stickRotation.transform(rawX, rawY);
    final (shapedX, shapedY) = _applyDeadzoneAndCurve(rotX, rotY);

    var pan = isRollMod ? 0.0 : shapedX * speedScale;
    var tilt = shapedY * speedScale;
    var roll = isRollMod ? shapedX * speedScale : 0.0;

    if (isActionHeld(GimbalAction.rollCcw)) {
      roll -= config.buttonRollSpeed * speedScale;
    }
    if (isActionHeld(GimbalAction.rollCw)) {
      roll += config.buttonRollSpeed * speedScale;
    }

    if (config.invertPan) pan = -pan;
    if (config.invertTilt) tilt = -tilt;
    if (config.invertRoll) roll = -roll;

    return GimbalControlOutput(
      pan: pan.clamp(-1.0, 1.0),
      tilt: tilt.clamp(-1.0, 1.0),
      roll: roll.clamp(-1.0, 1.0),
      activeSpeedTier: effectiveTier,
      isRollModifierActive: isRollMod,
      isPrecisionHeld: isPrecisionHeld,
      isBoostHeld: isBoostHeld,
    );
  }

  (double, double) _selectDominantStick() {
    final leftMag = _leftStickX * _leftStickX + _leftStickY * _leftStickY;
    final rightMag = _rightStickX * _rightStickX + _rightStickY * _rightStickY;
    if (rightMag > leftMag) {
      return (_rightStickX, _rightStickY);
    }
    return (_leftStickX, _leftStickY);
  }

  (double, double) _applyDeadzoneAndCurve(double x, double y) {
    final mag = math.sqrt(x * x + y * y);
    if (mag <= config.deadzone || mag == 0.0) {
      return (0.0, 0.0);
    }
    final clampedMag = math.min(1.0, mag);
    final rescaled =
        ((clampedMag - config.deadzone) / (1.0 - config.deadzone)).clamp(
          0.0,
          1.0,
        );
    final curved = config.stickSpeedCurve != null
        ? config.stickSpeedCurve!.evaluate(rescaled).clamp(0.0, 1.0)
        : math.pow(rescaled, config.responseCurve).toDouble();
    final scale = curved / mag;
    return (
      (x * scale).clamp(-1.0, 1.0),
      (y * scale).clamp(-1.0, 1.0),
    );
  }
}
