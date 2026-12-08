import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:gamepads/gamepads.dart';
import 'package:weebill_joycon/controller/joycon_mapper.dart';
import 'package:weebill_joycon/controller/joycon_models.dart';

GamepadEvent _rawButton(String key, double value) {
  return GamepadEvent(
    gamepadId: 'jc-1',
    timestamp: 1000,
    type: KeyType.button,
    key: key,
    value: value,
  );
}

NormalizedGamepadEvent _normButton(GamepadButton button, double value) {
  return NormalizedGamepadEvent(
    gamepadId: 'jc-1',
    timestamp: 1000,
    button: button,
    value: value,
    rawEvent: _rawButton(button.name, value),
  );
}

NormalizedGamepadEvent _normAxis(GamepadAxis axis, double value) {
  return NormalizedGamepadEvent(
    gamepadId: 'jc-1',
    timestamp: 1000,
    axis: axis,
    value: value,
    rawEvent: GamepadEvent(
      gamepadId: 'jc-1',
      timestamp: 1000,
      type: KeyType.analog,
      key: axis.name,
      value: value,
    ),
  );
}

void main() {
  group('JoyConSide & StickRotation', () {
    test('auto-detects Left and Right Joy-Cons from OS names', () {
      expect(JoyConSide.detectFromName('Joy-Con (L)'), JoyConSide.left);
      expect(JoyConSide.detectFromName('Nintendo Joy-Con (R)'), JoyConSide.right);
      expect(JoyConSide.detectFromName('Xbox Wireless Controller'), isNull);
    });

    test('transforms all 4 stick rotations and suggests rotation for UP push', () {
      expect(StickRotation.deg0.transform(0.0, 1.0), (0.0, 1.0));
      expect(StickRotation.deg90Cw.transform(-1.0, 0.0), (0.0, 1.0));
      expect(StickRotation.deg180.transform(0.0, -1.0), (0.0, 1.0));
      expect(StickRotation.deg90Ccw.transform(1.0, 0.0), (0.0, 1.0));

      expect(
        JoyConInputProcessor.suggestRotationForUpPush(0.0, 0.9),
        StickRotation.deg0,
      );
      expect(
        JoyConInputProcessor.suggestRotationForUpPush(-0.9, 0.0),
        StickRotation.deg90Cw,
      );
      expect(
        JoyConInputProcessor.suggestRotationForUpPush(0.0, -0.9),
        StickRotation.deg180,
      );
      expect(
        JoyConInputProcessor.suggestRotationForUpPush(0.9, 0.0),
        StickRotation.deg90Ccw,
      );
    });
  });

  group('JoyConInputProcessor', () {
    test('applies deadzone, exponential curve, and speed tier scaling', () {
      final processor = JoyConInputProcessor(
        config: JoyConConfig.defaultsFor(JoyConSide.right).copyWith(
          deadzone: 0.12,
          responseCurve: 2.0,
          normalScale: 0.70,
          precisionScale: 0.35,
          fastScale: 1.0,
        ),
      );

      // Inside deadzone -> 0
      processor.handleNormalizedEvent(_normAxis(GamepadAxis.rightStickX, 0.08));
      expect(processor.computeOutput().pan, 0.0);

      // Full deflection in Normal tier -> 0.70
      processor.handleNormalizedEvent(_normAxis(GamepadAxis.rightStickX, 1.0));
      expect(processor.computeOutput().pan, closeTo(0.70, 0.001));

      // Halfway outside deadzone ((0.56 - 0.12)/(1 - 0.12) = 0.5, 0.5^2 = 0.25) -> 0.25 * 0.70
      processor.handleNormalizedEvent(_normAxis(GamepadAxis.rightStickX, 0.56));
      expect(processor.computeOutput().pan, closeTo(0.175, 0.005));

      // Precision hold (ZR) scales down to 0.35 at full stick
      processor.handleNormalizedEvent(_normAxis(GamepadAxis.rightStickX, 1.0));
      processor.handleNormalizedEvent(
        _normButton(GamepadButton.rightTrigger, 1.0),
      );
      final precOut = processor.computeOutput();
      expect(precOut.isPrecisionHeld, isTrue);
      expect(precOut.activeSpeedTier, SpeedTier.precision);
      expect(precOut.pan, closeTo(0.35, 0.001));
    });

    test('supports Boost hold overriding speed tier', () {
      final base = JoyConConfig.defaultsFor(JoyConSide.right);
      final bindings = Map<GimbalAction, InputTrigger>.from(base.bindings)
        ..[GimbalAction.boostHold] = const InputTrigger.button(
          GamepadButton.leftBumper,
        );
      final processor = JoyConInputProcessor(
        config: base.copyWith(bindings: bindings, normalScale: 0.6, fastScale: 1.0),
      );

      processor.handleNormalizedEvent(_normAxis(GamepadAxis.rightStickY, 1.0));
      expect(processor.computeOutput().tilt, closeTo(0.6, 0.001));

      processor.handleNormalizedEvent(_normButton(GamepadButton.leftBumper, 1.0));
      final boosted = processor.computeOutput();
      expect(boosted.isBoostHeld, isTrue);
      expect(boosted.tilt, closeTo(1.0, 0.001));
    });

    test('routes Stick X to Roll and mutes Pan when Roll Modifier is held', () {
      final processor = JoyConInputProcessor(
        config: JoyConConfig.defaultsFor(JoyConSide.left).copyWith(
          normalScale: 0.70,
        ),
      );

      processor.handleNormalizedEvent(_normAxis(GamepadAxis.leftStickX, 1.0));
      processor.handleNormalizedEvent(_normAxis(GamepadAxis.leftStickY, 0.5));
      processor.handleNormalizedEvent(_normButton(GamepadButton.leftBumper, 1.0));

      final out = processor.computeOutput();
      expect(out.isRollModifierActive, isTrue);
      expect(out.pan, 0.0);
      expect(out.roll, closeTo(0.70 / math.sqrt(1.25), 0.001));
      expect(out.tilt, closeTo(0.35 / math.sqrt(1.25), 0.001));

      processor.handleNormalizedEvent(_normAxis(GamepadAxis.leftStickY, 0.0));
      final pureXOut = processor.computeOutput();
      expect(pureXOut.pan, 0.0);
      expect(pureXOut.roll, closeTo(0.70, 0.001));
    });

    test('supports direct Roll CCW and CW button holds', () {
      final base = JoyConConfig.defaultsFor(JoyConSide.right);
      final bindings = Map<GimbalAction, InputTrigger>.from(base.bindings)
        ..[GimbalAction.rollCcw] = const InputTrigger.button(GamepadButton.dpadLeft)
        ..[GimbalAction.rollCw] = const InputTrigger.button(GamepadButton.dpadRight);
      final processor = JoyConInputProcessor(
        config: base.copyWith(
          bindings: bindings,
          normalScale: 0.80,
          buttonRollSpeed: 0.50,
        ),
      );

      processor.handleNormalizedEvent(_normButton(GamepadButton.dpadLeft, 1.0));
      expect(processor.computeOutput().roll, closeTo(-0.40, 0.001));

      processor.handleNormalizedEvent(_normButton(GamepadButton.dpadLeft, 0.0));
      processor.handleNormalizedEvent(_normButton(GamepadButton.dpadRight, 1.0));
      expect(processor.computeOutput().roll, closeTo(0.40, 0.001));
    });

    test('fires discrete mode/recenter actions only on rising edge', () {
      final processor = JoyConInputProcessor(
        config: JoyConConfig.defaultsFor(JoyConSide.right),
      );

      expect(
        processor.handleNormalizedEvent(_normButton(GamepadButton.y, 1.0)),
        <GimbalAction>[GimbalAction.modePf],
      );
      // Repeated high event while held does not re-fire
      expect(
        processor.handleNormalizedEvent(_normButton(GamepadButton.y, 1.0)),
        isEmpty,
      );
      // Release then press again fires again
      expect(
        processor.handleNormalizedEvent(_normButton(GamepadButton.y, 0.0)),
        isEmpty,
      );
      expect(
        processor.handleNormalizedEvent(_normButton(GamepadButton.y, 1.0)),
        <GimbalAction>[GimbalAction.modePf],
      );
    });

    test('supports custom raw-key bindings for unmapped OS buttons', () {
      final base = JoyConConfig.defaultsFor(JoyConSide.left);
      final bindings = Map<GimbalAction, InputTrigger>.from(base.bindings)
        ..[GimbalAction.recenter] = const InputTrigger.raw('KEY_SL');
      final processor = JoyConInputProcessor(
        config: base.copyWith(bindings: bindings),
      );

      expect(
        processor.handleRawEvent(_rawButton('KEY_SL', 1.0)),
        <GimbalAction>[GimbalAction.recenter],
      );
      expect(
        processor.handleRawEvent(_rawButton('KEY_SL', 1.0)),
        isEmpty,
      );
    });
  });
}
