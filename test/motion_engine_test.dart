import 'package:flutter_test/flutter_test.dart';
import 'package:weebill_joycon/motion/motion_engine.dart';
import 'package:weebill_joycon/motion/motion_models.dart';
import 'package:weebill_joycon/protocol/weebill_protocol.dart';

void main() {
  group('MotionEasing & GimbalPose', () {
    test('evaluates easing endpoints and monotonicity', () {
      for (final easing in MotionEasing.values) {
        expect(easing.apply(-0.5), 0.0);
        expect(easing.apply(0.0), 0.0);
        expect(easing.apply(1.0), 1.0);
        expect(easing.apply(1.5), 1.0);
        expect(easing.apply(0.25), lessThanOrEqualTo(easing.apply(0.5)));
        expect(easing.apply(0.5), lessThanOrEqualTo(easing.apply(0.75)));
      }
      expect(MotionEasing.linear.apply(0.35), closeTo(0.35, 1e-9));
      expect(MotionEasing.easeInOutCubic.apply(0.5), closeTo(0.5, 1e-9));
    });

    test('interpolates shortest Pan delta across -180/+180 seam', () {
      expect(GimbalPose.shortestAngleDelta(170.0, -170.0), closeTo(20.0, 1e-9));
      expect(GimbalPose.shortestAngleDelta(-170.0, 170.0), closeTo(-20.0, 1e-9));

      const a = GimbalPose(panDeg: 170.0, tiltDeg: -10.0, rollDeg: 0.0);
      const b = GimbalPose(panDeg: -170.0, tiltDeg: 10.0, rollDeg: 10.0);

      final mid = GimbalPose.lerp(a, b, 0.5);
      expect(mid.panDeg.abs(), closeTo(180.0, 1e-6));
      expect(mid.tiltDeg, closeTo(0.0, 1e-9));
      expect(mid.rollDeg, closeTo(5.0, 1e-9));

      final quarter = GimbalPose.lerp(a, b, 0.25);
      expect(quarter.panDeg, closeTo(175.0, 1e-6));
    });
  });

  group('MotionTrajectoryEvaluator - Keyframes', () {
    MotionProgram buildTwoPointProgram({
      PlaybackRepeatMode repeatMode = PlaybackRepeatMode.once,
      double playbackSpeed = 1.0,
      double holdA = 1.0,
      double transB = 2.0,
      double holdB = 0.5,
      double transReturn = 2.0,
    }) {
      return MotionProgram(
        id: 'test_kf',
        name: 'Test Keyframes',
        kind: MotionProgramKind.keyframes,
        createdAt: DateTime(2026),
        repeatMode: repeatMode,
        playbackSpeed: playbackSpeed,
        keyframes: <MotionKeyframe>[
          MotionKeyframe(
            id: 'a',
            label: 'A',
            pose: const GimbalPose(panDeg: 0.0, tiltDeg: 0.0, rollDeg: 0.0),
            transitionSec: transReturn,
            holdSec: holdA,
            easing: MotionEasing.linear,
          ),
          MotionKeyframe(
            id: 'b',
            label: 'B',
            pose: const GimbalPose(panDeg: 90.0, tiltDeg: 20.0, rollDeg: 0.0),
            transitionSec: transB,
            holdSec: holdB,
            easing: MotionEasing.linear,
          ),
        ],
      );
    }

    test('handles holdSec, transition, and completion in once mode', () {
      final prog = buildTwoPointProgram();
      expect(prog.baseDuration, const Duration(milliseconds: 3500));

      // Inside initial hold [0..1.0)
      final holdEval = MotionTrajectoryEvaluator.evaluateKeyframes(prog, 0.5);
      expect(holdEval.isHolding, isTrue);
      expect(holdEval.panVel, 0.0);
      expect(holdEval.targetPose.panDeg, closeTo(0.0, 1e-6));

      // Halfway through transition A -> B at t = 2.0
      final midEval = MotionTrajectoryEvaluator.evaluateKeyframes(prog, 2.0);
      expect(midEval.isHolding, isFalse);
      expect(midEval.isComplete, isFalse);
      expect(midEval.targetPose.panDeg, closeTo(45.0, 1e-6));
      expect(midEval.targetPose.tiltDeg, closeTo(10.0, 1e-6));
      expect(midEval.panVel, greaterThan(0.0));

      // Completed at t >= 3.5
      final doneEval = MotionTrajectoryEvaluator.evaluateKeyframes(prog, 4.0);
      expect(doneEval.isComplete, isTrue);
      expect(doneEval.progress, 1.0);
      expect(doneEval.panVel, 0.0);
      expect(doneEval.targetPose.panDeg, closeTo(90.0, 1e-6));
    });

    test('propagates per-keyframe gimbalMode as requestedMode', () {
      final prog = MotionProgram(
        id: 'mode_kf',
        name: 'Mode Test',
        kind: MotionProgramKind.keyframes,
        createdAt: DateTime(2026),
        keyframes: <MotionKeyframe>[
          MotionKeyframe(
            id: 'k1',
            label: 'K1',
            pose: const GimbalPose(panDeg: 0.0),
            holdSec: 0.0,
            gimbalMode: WeebillMode.pf,
          ),
          MotionKeyframe(
            id: 'k2',
            label: 'K2',
            pose: const GimbalPose(panDeg: 40.0),
            transitionSec: 2.0,
            holdSec: 0.5,
            gimbalMode: WeebillMode.pov,
          ),
        ],
      );
      final eval = MotionTrajectoryEvaluator.evaluateKeyframes(prog, 1.0);
      expect(eval.requestedMode, WeebillMode.pov);
    });

    test('supports playbackSpeed scaling', () {
      final prog = buildTwoPointProgram(
        playbackSpeed: 2.0,
        holdA: 0.0,
        transB: 4.0,
        holdB: 0.0,
      );
      expect(prog.effectiveDuration, const Duration(milliseconds: 2000));

      // At 2x speed, t = 1.0s corresponds to halfway (base t = 2.0s -> 45 deg)
      final eval = MotionTrajectoryEvaluator.evaluateKeyframes(prog, 1.0);
      expect(eval.targetPose.panDeg, closeTo(45.0, 1e-6));
      expect(eval.isComplete, isFalse);

      final endEval = MotionTrajectoryEvaluator.evaluateKeyframes(prog, 2.0);
      expect(endEval.isComplete, isTrue);
    });

    test('supports reverse playback in once mode', () {
      final prog = buildTwoPointProgram(holdA: 0.0, transB: 4.0, holdB: 0.0);
      final eval = MotionTrajectoryEvaluator.evaluateKeyframes(
        prog,
        1.0,
        reverse: true,
      );
      expect(eval.targetPose.panDeg, closeTo(67.5, 1e-6));
      expect(eval.panVel, lessThan(0.0));
    });

    test('supports loop and pingPong repeat modes', () {
      final loopProg = buildTwoPointProgram(
        repeatMode: PlaybackRepeatMode.loop,
        holdA: 0.0,
        transB: 2.0,
        holdB: 0.0,
        transReturn: 2.0,
      );
      // Loop cycle is 4.0s: 2s forward, 2s return. At t=3.0s -> halfway back (45 deg, negative vel)
      final loopReturn = MotionTrajectoryEvaluator.evaluateKeyframes(loopProg, 3.0);
      expect(loopReturn.isComplete, isFalse);
      expect(loopReturn.targetPose.panDeg, closeTo(45.0, 1e-6));
      expect(loopReturn.panVel, lessThan(0.0));

      final pingProg = buildTwoPointProgram(
        repeatMode: PlaybackRepeatMode.pingPong,
        holdA: 0.0,
        transB: 2.0,
        holdB: 0.0,
      );
      // Cycle is 4.0s: 0->2s forward, 2->4s backward. At t=3.0s -> 45 deg, negative vel
      final pingBack = MotionTrajectoryEvaluator.evaluateKeyframes(pingProg, 3.0);
      expect(pingBack.isComplete, isFalse);
      expect(pingBack.targetPose.panDeg, closeTo(45.0, 1e-6));
      expect(pingBack.panVel, lessThan(0.0));
    });
  });

  group('MotionTrajectoryEvaluator - Recorded Paths & Conversion', () {
    MotionProgram buildRecordedPath({
      PlaybackRepeatMode repeatMode = PlaybackRepeatMode.once,
      double playbackSpeed = 1.0,
    }) {
      return MotionProgram(
        id: 'rec_1',
        name: 'Take 1',
        kind: MotionProgramKind.recordedPath,
        createdAt: DateTime(2026),
        repeatMode: repeatMode,
        playbackSpeed: playbackSpeed,
        startPose: const GimbalPose(),
        samples: const <RecordedMotionSample>[
          RecordedMotionSample(
            elapsedMs: 0,
            panVel: 0.0,
            tiltVel: 0.0,
            rollVel: 0.0,
            pose: GimbalPose(panDeg: 0.0, tiltDeg: 0.0, rollDeg: 0.0),
          ),
          RecordedMotionSample(
            elapsedMs: 1000,
            panVel: 0.4,
            tiltVel: 0.2,
            rollVel: 0.0,
            pose: GimbalPose(panDeg: 20.0, tiltDeg: 10.0, rollDeg: 0.0),
          ),
          RecordedMotionSample(
            elapsedMs: 2000,
            panVel: 0.0,
            tiltVel: 0.0,
            rollVel: 0.0,
            pose: GimbalPose(panDeg: 40.0, tiltDeg: 20.0, rollDeg: 0.0),
          ),
        ],
      );
    }

    test('interpolates recorded velocity and scales by playbackSpeed', () {
      final prog = buildRecordedPath(playbackSpeed: 1.5);
      // At t = 0.5s with 1.5x speed -> local time = 0.75s
      final eval = MotionTrajectoryEvaluator.evaluateRecordedPath(prog, 0.5);
      expect(eval.isComplete, isFalse);
      expect(eval.panVel, closeTo(0.3 * 1.5, 1e-6));
      expect(eval.tiltVel, closeTo(0.15 * 1.5, 1e-6));
      expect(eval.targetPose.panDeg, closeTo(15.0, 1e-6));
    });

    test('negates velocities on reverse and pingPong return pass', () {
      final rev = MotionTrajectoryEvaluator.evaluateRecordedPath(
        buildRecordedPath(),
        0.5,
        reverse: true,
      );
      expect(rev.panVel, lessThan(0.0));
      expect(rev.targetPose.panDeg, closeTo(30.0, 1e-6));

      final ping = MotionTrajectoryEvaluator.evaluateRecordedPath(
        buildRecordedPath(repeatMode: PlaybackRepeatMode.pingPong),
        3.0,
      );
      expect(ping.isComplete, isFalse);
      expect(ping.panVel, closeTo(-0.4, 1e-6));
    });

    test('converts recorded path into keyframes and round-trips JSON', () {
      final recorded = buildRecordedPath();
      final converted = MotionTrajectoryEvaluator.convertRecordedPathToKeyframes(
        recorded,
        maxKeyframes: 3,
      );
      expect(converted.kind, MotionProgramKind.keyframes);
      expect(converted.keyframes.length, 3);
      expect(converted.keyframes.first.pose.panDeg, closeTo(0.0, 1e-6));
      expect(converted.keyframes.last.pose.panDeg, closeTo(40.0, 1e-6));

      final json = converted.toJson();
      final restored = MotionProgram.fromJson(json);
      expect(restored.id, converted.id);
      expect(restored.name, converted.name);
      expect(restored.keyframes.length, 3);
      expect(restored.keyframes[1].pose, converted.keyframes[1].pose);

      final recRestored = MotionProgram.fromJson(recorded.toJson());
      expect(recRestored.kind, MotionProgramKind.recordedPath);
      expect(recRestored.samples.length, 3);
      expect(recRestored.samples[1].panVel, closeTo(0.4, 1e-6));
    });
  });
}
