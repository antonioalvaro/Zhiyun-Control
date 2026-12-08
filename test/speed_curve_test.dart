import 'package:flutter_test/flutter_test.dart';
import 'package:gamepads/gamepads.dart';
import 'package:weebill_joycon/controller/joycon_mapper.dart';
import 'package:weebill_joycon/controller/joycon_models.dart';
import 'package:weebill_joycon/motion/motion_engine.dart';
import 'package:weebill_joycon/motion/motion_models.dart';
import 'package:weebill_joycon/motion/speed_curve.dart';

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
  group('SpeedCurve solver & presets', () {
    test('evaluates endpoints for all presets and symmetry for S-curves', () {
      for (final preset in SpeedCurvePreset.values) {
        final curve = SpeedCurve.fromPreset(preset);
        expect(curve.evaluate(0.0), closeTo(0.0, 1e-6));
        expect(curve.evaluate(1.0), closeTo(1.0, 1e-6));
      }

      expect(
        SpeedCurve.fromPreset(SpeedCurvePreset.easeInOut).evaluate(0.5),
        closeTo(0.5, 1e-4),
      );
      expect(
        SpeedCurve.fromPreset(SpeedCurvePreset.cinemaS).evaluate(0.5),
        closeTo(0.5, 1e-4),
      );
      expect(
        SpeedCurve.fromPreset(SpeedCurvePreset.overshoot).evaluate(0.65),
        greaterThan(1.0),
      );
    });

    test('converges cleanly on vertical-tangent corner Bezier curves', () {
      final verticalStart = SpeedCurve.cubicBezier(0.0, 0.0, 0.0, 1.0);
      final verticalEnd = SpeedCurve.cubicBezier(1.0, 0.0, 1.0, 1.0);

      for (var i = 0; i <= 20; i++) {
        final x = i / 20.0;
        final yA = verticalStart.evaluate(x);
        final yB = verticalEnd.evaluate(x);
        final sA = verticalStart.speedAt(x);
        final sB = verticalEnd.speedAt(x);
        expect(yA.isFinite, isTrue);
        expect(yB.isFinite, isTrue);
        expect(sA.isFinite, isTrue);
        expect(sB.isFinite, isTrue);
      }
      expect(verticalStart.evaluate(0.0), 0.0);
      expect(verticalStart.evaluate(1.0), 1.0);
      expect(verticalEnd.evaluate(0.0), 0.0);
      expect(verticalEnd.evaluate(1.0), 1.0);
    });

    test('computes accurate instantaneous speedAt slopes', () {
      expect(SpeedCurve.linear.speedAt(0.0), closeTo(1.0, 1e-6));
      expect(SpeedCurve.linear.speedAt(0.5), closeTo(1.0, 1e-6));
      expect(SpeedCurve.linear.speedAt(1.0), closeTo(1.0, 1e-6));

      final easeInOut = SpeedCurve.fromPreset(SpeedCurvePreset.easeInOut);
      expect(easeInOut.speedAt(0.5), greaterThan(1.2));
      expect(easeInOut.speedAt(0.02), lessThan(0.3));
      expect(easeInOut.speedAt(0.98), lessThan(0.3));
    });

    test('serializes SpeedCurve and converts legacy MotionEasing', () {
      final custom = SpeedCurve.cubicBezier(0.22, 0.61, 0.36, 1.00);
      final restored = SpeedCurve.fromJson(custom.toJson());
      expect(restored, custom);
      expect(restored.preset, SpeedCurvePreset.custom);

      expect(
        MotionEasing.linear.toSpeedCurve(),
        SpeedCurve.fromPreset(SpeedCurvePreset.linear),
      );
      expect(
        MotionEasing.easeInOutCubic.toSpeedCurve(),
        SpeedCurve.fromPreset(SpeedCurvePreset.cinemaS),
      );
    });
  });

  group('MotionTrajectoryEvaluator with SpeedCurve', () {
    test('evaluates custom Bezier and clamps overshoot tilt/roll safely', () {
      final prog = MotionProgram(
        id: 'bezier_kf',
        name: 'Overshoot Test',
        kind: MotionProgramKind.keyframes,
        createdAt: DateTime(2026),
        keyframes: <MotionKeyframe>[
          MotionKeyframe(
            id: 'a',
            label: 'A',
            pose: const GimbalPose(panDeg: 0.0, tiltDeg: 0.0, rollDeg: 0.0),
            holdSec: 0.0,
          ),
          MotionKeyframe(
            id: 'b',
            label: 'B',
            pose: const GimbalPose(panDeg: 40.0, tiltDeg: 85.0, rollDeg: 42.0),
            transitionSec: 2.0,
            holdSec: 0.0,
            speedCurve: SpeedCurve.fromPreset(SpeedCurvePreset.overshoot),
          ),
        ],
      );

      final eval = MotionTrajectoryEvaluator.evaluateKeyframes(prog, 1.3);
      expect(eval.targetPose.panDeg, greaterThan(40.0));
      expect(eval.targetPose.tiltDeg, lessThanOrEqualTo(90.0));
      expect(eval.targetPose.rollDeg, lessThanOrEqualTo(45.0));
    });

    test('time-remaps recorded paths via pathSpeedCurve', () {
      final prog = MotionProgram(
        id: 'rec_ramp',
        name: 'Ramped Take',
        kind: MotionProgramKind.recordedPath,
        createdAt: DateTime(2026),
        pathSpeedCurve: SpeedCurve.fromPreset(SpeedCurvePreset.easeIn),
        samples: const <RecordedMotionSample>[
          RecordedMotionSample(
            elapsedMs: 0,
            panVel: 0.5,
            tiltVel: 0.0,
            rollVel: 0.0,
            pose: GimbalPose(panDeg: 0.0),
          ),
          RecordedMotionSample(
            elapsedMs: 2000,
            panVel: 0.5,
            tiltVel: 0.0,
            rollVel: 0.0,
            pose: GimbalPose(panDeg: 60.0),
          ),
        ],
      );

      // Ease-in progresses slower than linear at t = 0.5s (normT = 0.25)
      final earlyEval = MotionTrajectoryEvaluator.evaluateRecordedPath(prog, 0.5);
      expect(earlyEval.targetPose.panDeg, lessThan(15.0));
      expect(earlyEval.panVel, lessThan(0.5));
    });
  });

  group('JoyConInputProcessor with stickSpeedCurve', () {
    test('shapes thumbstick deflection using custom Bezier curve', () {
      final precisionExpo = SpeedCurve.stickPresets[2].curve; // Precision Expo
      final processor = JoyConInputProcessor(
        config: JoyConConfig.defaultsFor(JoyConSide.right).copyWith(
          deadzone: 0.0,
          normalScale: 1.0,
          stickSpeedCurve: precisionExpo,
        ),
      );

      processor.handleNormalizedEvent(_normAxis(GamepadAxis.rightStickX, 0.5));
      expect(processor.liveStickMagnitude, closeTo(0.5, 1e-6));
      final midOut = processor.computeOutput().pan;
      expect(midOut, greaterThan(0.0));
      expect(midOut, lessThan(0.35));

      processor.handleNormalizedEvent(_normAxis(GamepadAxis.rightStickX, 1.0));
      expect(processor.computeOutput().pan, closeTo(1.0, 1e-6));
    });
  });
}
