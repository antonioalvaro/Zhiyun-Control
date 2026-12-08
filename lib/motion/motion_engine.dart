import 'dart:math' as math;

import 'package:weebill_joycon/motion/motion_models.dart';
import 'package:weebill_joycon/protocol/weebill_protocol.dart';

/// Instantaneous evaluation result of a [MotionProgram] at a given playback time.
class MotionEvaluation {
  const MotionEvaluation({
    required this.targetPose,
    required this.panVel,
    required this.tiltVel,
    required this.rollVel,
    required this.progress,
    required this.activeSegmentIndex,
    required this.isHolding,
    required this.isComplete,
    this.requestedMode,
  });

  final GimbalPose targetPose;
  final double panVel;
  final double tiltVel;
  final double rollVel;
  final double progress;
  final int activeSegmentIndex;
  final bool isHolding;
  final bool isComplete;
  final WeebillMode? requestedMode;
}

class _KeyframeSample {
  const _KeyframeSample({
    required this.pose,
    required this.segmentIndex,
    required this.isHolding,
    this.requestedMode,
  });

  final GimbalPose pose;
  final int segmentIndex;
  final bool isHolding;
  final WeebillMode? requestedMode;
}

/// Evaluates keyframe sequences and recorded joystick paths over time.
class MotionTrajectoryEvaluator {
  static const double referenceMaxDegPerSec = 95.0;

  static MotionEvaluation evaluateProgram(
    MotionProgram program,
    double elapsedSec, {
    bool reverse = false,
    double maxDegPerSec = referenceMaxDegPerSec,
  }) {
    return switch (program.kind) {
      MotionProgramKind.keyframes => evaluateKeyframes(
          program,
          elapsedSec,
          reverse: reverse,
          maxDegPerSec: maxDegPerSec,
        ),
      MotionProgramKind.recordedPath => evaluateRecordedPath(
          program,
          elapsedSec,
          reverse: reverse,
        ),
    };
  }

  /// Evaluates a keyframe sequence with easing, holds, repeat modes, and reverse.
  static MotionEvaluation evaluateKeyframes(
    MotionProgram program,
    double elapsedSec, {
    bool reverse = false,
    double maxDegPerSec = referenceMaxDegPerSec,
  }) {
    final kfs = program.keyframes;
    if (kfs.isEmpty) {
      return const MotionEvaluation(
        targetPose: GimbalPose(),
        panVel: 0.0,
        tiltVel: 0.0,
        rollVel: 0.0,
        progress: 0.0,
        activeSegmentIndex: 0,
        isHolding: false,
        isComplete: true,
      );
    }

    if (kfs.length == 1) {
      return MotionEvaluation(
        targetPose: kfs.first.pose,
        panVel: 0.0,
        tiltVel: 0.0,
        rollVel: 0.0,
        progress: 1.0,
        activeSegmentIndex: 0,
        isHolding: true,
        isComplete: program.repeatMode == PlaybackRepeatMode.once,
        requestedMode: kfs.first.gimbalMode,
      );
    }

    final baseSec = program.baseDuration.inMilliseconds / 1000.0;
    final scaledElapsed = math.max(0.0, elapsedSec) * program.playbackSpeed;

    late final double localTime;
    late final double directionSign;
    late final bool isComplete;
    late final double progress;
    final includeLoopReturn = program.repeatMode == PlaybackRepeatMode.loop;

    switch (program.repeatMode) {
      case PlaybackRepeatMode.once:
        if (scaledElapsed >= baseSec) {
          localTime = reverse ? 0.0 : baseSec;
          directionSign = 0.0;
          isComplete = true;
          progress = 1.0;
        } else {
          localTime = reverse ? (baseSec - scaledElapsed) : scaledElapsed;
          directionSign = reverse ? -1.0 : 1.0;
          isComplete = false;
          progress =
              baseSec > 0.0 ? (scaledElapsed / baseSec).clamp(0.0, 1.0) : 1.0;
        }
      case PlaybackRepeatMode.loop:
        final cycleSec = baseSec + kfs.first.transitionSec;
        final mod = cycleSec > 0.0 ? (scaledElapsed % cycleSec) : 0.0;
        localTime = reverse ? (cycleSec - mod) : mod;
        directionSign = reverse ? -1.0 : 1.0;
        isComplete = false;
        progress = cycleSec > 0.0 ? (mod / cycleSec).clamp(0.0, 1.0) : 0.0;
      case PlaybackRepeatMode.pingPong:
        final cycleSec = baseSec * 2.0;
        final mod = cycleSec > 0.0 ? (scaledElapsed % cycleSec) : 0.0;
        var tForward = mod <= baseSec ? mod : (cycleSec - mod);
        var passSign = mod <= baseSec ? 1.0 : -1.0;
        if (reverse) {
          tForward = baseSec - tForward;
          passSign = -passSign;
        }
        localTime = tForward;
        directionSign = passSign;
        isComplete = false;
        progress = cycleSec > 0.0 ? (mod / cycleSec).clamp(0.0, 1.0) : 0.0;
    }

    final sample0 = _sampleKeyframesAt(
      kfs,
      localTime,
      includeLoopReturn: includeLoopReturn,
    );

    if (isComplete || sample0.isHolding || directionSign == 0.0) {
      return MotionEvaluation(
        targetPose: sample0.pose,
        panVel: 0.0,
        tiltVel: 0.0,
        rollVel: 0.0,
        progress: progress,
        activeSegmentIndex: sample0.segmentIndex,
        isHolding: sample0.isHolding,
        isComplete: isComplete,
        requestedMode: sample0.requestedMode,
      );
    }

    const dt = 0.02;
    final maxTime = includeLoopReturn ? (baseSec + kfs.first.transitionSec) : baseSec;
    final tNext = localTime + dt;
    late final GimbalPose pA;
    late final GimbalPose pB;
    late final double effectiveDt;
    if (tNext <= maxTime) {
      pA = sample0.pose;
      pB = _sampleKeyframesAt(
        kfs,
        tNext,
        includeLoopReturn: includeLoopReturn,
      ).pose;
      effectiveDt = dt;
    } else {
      final tPrev = math.max(0.0, localTime - dt);
      pA = _sampleKeyframesAt(
        kfs,
        tPrev,
        includeLoopReturn: includeLoopReturn,
      ).pose;
      pB = sample0.pose;
      effectiveDt = math.max(0.001, localTime - tPrev);
    }

    final speedFactor = program.playbackSpeed * directionSign / maxDegPerSec;
    final panDegPerSec =
        GimbalPose.shortestAngleDelta(pA.panDeg, pB.panDeg) / effectiveDt;
    final tiltDegPerSec = (pB.tiltDeg - pA.tiltDeg) / effectiveDt;
    final rollDegPerSec = (pB.rollDeg - pA.rollDeg) / effectiveDt;

    return MotionEvaluation(
      targetPose: sample0.pose,
      panVel: (panDegPerSec * speedFactor).clamp(-1.0, 1.0),
      tiltVel: (tiltDegPerSec * speedFactor).clamp(-1.0, 1.0),
      rollVel: (rollDegPerSec * speedFactor).clamp(-1.0, 1.0),
      progress: progress,
      activeSegmentIndex: sample0.segmentIndex,
      isHolding: false,
      isComplete: false,
      requestedMode: sample0.requestedMode,
    );
  }

  static _KeyframeSample _sampleKeyframesAt(
    List<MotionKeyframe> kfs,
    double t, {
    required bool includeLoopReturn,
  }) {
    var cursor = 0.0;
    final clampedT = math.max(0.0, t);

    // Initial keyframe dwell
    final firstHold = kfs.first.holdSec;
    if (firstHold > 0.0 && clampedT < cursor + firstHold) {
      return _KeyframeSample(
        pose: kfs.first.pose,
        segmentIndex: 0,
        isHolding: true,
        requestedMode: kfs.first.gimbalMode,
      );
    }
    cursor += firstHold;

    for (var i = 1; i < kfs.length; i++) {
      final prev = kfs[i - 1];
      final curr = kfs[i];

      if (clampedT < cursor + curr.transitionSec) {
        final rawLocal = ((clampedT - cursor) / curr.transitionSec).clamp(
          0.0,
          1.0,
        );
        final eased = curr.speedCurve.evaluate(rawLocal);
        return _KeyframeSample(
          pose: GimbalPose.lerp(prev.pose, curr.pose, eased),
          segmentIndex: i,
          isHolding: false,
          requestedMode: curr.gimbalMode,
        );
      }
      cursor += curr.transitionSec;

      if (curr.holdSec > 0.0 && clampedT < cursor + curr.holdSec) {
        return _KeyframeSample(
          pose: curr.pose,
          segmentIndex: i,
          isHolding: true,
          requestedMode: curr.gimbalMode,
        );
      }
      cursor += curr.holdSec;
    }

    if (includeLoopReturn) {
      final wrapTrans = kfs.first.transitionSec;
      if (clampedT < cursor + wrapTrans) {
        final rawLocal = ((clampedT - cursor) / wrapTrans).clamp(0.0, 1.0);
        final eased = kfs.first.speedCurve.evaluate(rawLocal);
        return _KeyframeSample(
          pose: GimbalPose.lerp(kfs.last.pose, kfs.first.pose, eased),
          segmentIndex: 0,
          isHolding: false,
          requestedMode: kfs.first.gimbalMode,
        );
      }
      return _KeyframeSample(
        pose: kfs.first.pose,
        segmentIndex: 0,
        isHolding: true,
        requestedMode: kfs.first.gimbalMode,
      );
    }

    return _KeyframeSample(
      pose: kfs.last.pose,
      segmentIndex: kfs.length - 1,
      isHolding: true,
      requestedMode: kfs.last.gimbalMode,
    );
  }

  /// Evaluates a live-recorded joystick path using binary search + linear interpolation.
  static MotionEvaluation evaluateRecordedPath(
    MotionProgram program,
    double elapsedSec, {
    bool reverse = false,
  }) {
    final samples = program.samples;
    if (samples.isEmpty) {
      return MotionEvaluation(
        targetPose: program.startPose,
        panVel: 0.0,
        tiltVel: 0.0,
        rollVel: 0.0,
        progress: 0.0,
        activeSegmentIndex: 0,
        isHolding: false,
        isComplete: true,
      );
    }

    if (samples.length == 1) {
      return MotionEvaluation(
        targetPose: samples.first.pose,
        panVel: 0.0,
        tiltVel: 0.0,
        rollVel: 0.0,
        progress: 1.0,
        activeSegmentIndex: 0,
        isHolding: true,
        isComplete: program.repeatMode == PlaybackRepeatMode.once,
      );
    }

    final baseSec = samples.last.elapsedMs / 1000.0;
    final scaledElapsed = math.max(0.0, elapsedSec) * program.playbackSpeed;

    late final double localTimeSec;
    late final double directionSign;
    late final bool isComplete;
    late final double progress;

    switch (program.repeatMode) {
      case PlaybackRepeatMode.once:
        if (scaledElapsed >= baseSec) {
          localTimeSec = reverse ? 0.0 : baseSec;
          directionSign = 0.0;
          isComplete = true;
          progress = 1.0;
        } else {
          localTimeSec = reverse ? (baseSec - scaledElapsed) : scaledElapsed;
          directionSign = reverse ? -1.0 : 1.0;
          isComplete = false;
          progress =
              baseSec > 0.0 ? (scaledElapsed / baseSec).clamp(0.0, 1.0) : 1.0;
        }
      case PlaybackRepeatMode.loop:
        final mod = baseSec > 0.0 ? (scaledElapsed % baseSec) : 0.0;
        localTimeSec = reverse ? (baseSec - mod) : mod;
        directionSign = reverse ? -1.0 : 1.0;
        isComplete = false;
        progress = baseSec > 0.0 ? (mod / baseSec).clamp(0.0, 1.0) : 0.0;
      case PlaybackRepeatMode.pingPong:
        final cycleSec = baseSec * 2.0;
        final mod = cycleSec > 0.0 ? (scaledElapsed % cycleSec) : 0.0;
        var tForward = mod <= baseSec ? mod : (cycleSec - mod);
        var passSign = mod <= baseSec ? 1.0 : -1.0;
        if (reverse) {
          tForward = baseSec - tForward;
          passSign = -passSign;
        }
        localTimeSec = tForward;
        directionSign = passSign;
        isComplete = false;
        progress = cycleSec > 0.0 ? (mod / cycleSec).clamp(0.0, 1.0) : 0.0;
    }

    final normT = baseSec > 0.0 ? (localTimeSec / baseSec).clamp(0.0, 1.0) : 0.0;
    final remappedNorm = program.pathSpeedCurve.evaluate(normT).clamp(0.0, 1.0);
    final targetMs = (remappedNorm * samples.last.elapsedMs).clamp(
      0.0,
      samples.last.elapsedMs.toDouble(),
    );

    // Binary search for largest index with elapsedMs <= targetMs.
    var lo = 0;
    var hi = samples.length - 1;
    while (lo < hi) {
      final mid = (lo + hi + 1) >> 1;
      if (samples[mid].elapsedMs <= targetMs) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }

    final idx0 = lo;
    final idx1 = math.min(idx0 + 1, samples.length - 1);
    final s0 = samples[idx0];
    final s1 = samples[idx1];
    final spanMs = (s1.elapsedMs - s0.elapsedMs).toDouble();
    final t = spanMs > 0.0 ? ((targetMs - s0.elapsedMs) / spanMs).clamp(0.0, 1.0) : 0.0;

    final pose = GimbalPose.lerp(s0.pose, s1.pose, t);
    if (isComplete || directionSign == 0.0) {
      return MotionEvaluation(
        targetPose: pose,
        panVel: 0.0,
        tiltVel: 0.0,
        rollVel: 0.0,
        progress: progress,
        activeSegmentIndex: idx0,
        isHolding: false,
        isComplete: isComplete,
      );
    }

    final curveSpeed = program.pathSpeedCurve.speedAt(normT);
    final scale = program.playbackSpeed * curveSpeed * directionSign;
    final panVel = ((s0.panVel + (s1.panVel - s0.panVel) * t) * scale).clamp(-1.0, 1.0);
    final tiltVel =
        ((s0.tiltVel + (s1.tiltVel - s0.tiltVel) * t) * scale).clamp(-1.0, 1.0);
    final rollVel =
        ((s0.rollVel + (s1.rollVel - s0.rollVel) * t) * scale).clamp(-1.0, 1.0);

    return MotionEvaluation(
      targetPose: pose,
      panVel: panVel,
      tiltVel: tiltVel,
      rollVel: rollVel,
      progress: progress,
      activeSegmentIndex: idx0,
      isHolding: false,
      isComplete: false,
    );
  }

  /// Smooth cubic pre-roll interpolation from current pose to start pose.
  static GimbalPose evaluateTransitionToStart(
    GimbalPose from,
    GimbalPose to,
    double progress,
  ) {
    final eased = MotionEasing.easeInOutCubic.apply(progress.clamp(0.0, 1.0));
    return GimbalPose.lerp(from, to, eased);
  }

  /// Downsamples a recorded velocity path into editable evenly-spaced keyframes.
  static MotionProgram convertRecordedPathToKeyframes(
    MotionProgram recorded, {
    int maxKeyframes = 6,
    String? name,
  }) {
    final samples = recorded.samples;
    final targetCount = maxKeyframes.clamp(2, 24);
    final keyframes = <MotionKeyframe>[];

    if (samples.length < 2) {
      final fallbackPose =
          samples.isEmpty ? recorded.startPose : samples.first.pose;
      keyframes.addAll(<MotionKeyframe>[
        MotionKeyframe(
          id: 'kf_conv_0',
          label: 'Start',
          pose: fallbackPose,
          transitionSec: 2.0,
          holdSec: 0.3,
        ),
        MotionKeyframe(
          id: 'kf_conv_1',
          label: 'End',
          pose: fallbackPose,
          transitionSec: 2.0,
          holdSec: 0.3,
        ),
      ]);
    } else {
      final totalSec = math.max(0.5, samples.last.elapsedMs / 1000.0);
      final count = math.min(targetCount, samples.length);
      final perSegSec = (totalSec / (count - 1)).clamp(0.3, 60.0);

      for (var i = 0; i < count; i++) {
        final sampleIndex = i == count - 1
            ? samples.length - 1
            : ((i / (count - 1)) * (samples.length - 1)).round();
        final sample = samples[sampleIndex];
        keyframes.add(
          MotionKeyframe(
            id: 'kf_conv_${DateTime.now().microsecondsSinceEpoch}_$i',
            label: i == 0
                ? 'Start'
                : (i == count - 1 ? 'End' : 'Point ${i + 1}'),
            pose: sample.pose,
            transitionSec: perSegSec,
            holdSec: i == 0 || i == count - 1 ? 0.3 : 0.0,
            easing: MotionEasing.easeInOutCubic,
          ),
        );
      }
    }

    return MotionProgram(
      id: 'prog_kf_${DateTime.now().microsecondsSinceEpoch}',
      name: name ?? '${recorded.name} (Keyframes)',
      kind: MotionProgramKind.keyframes,
      createdAt: DateTime.now(),
      keyframes: keyframes,
      repeatMode: recorded.repeatMode,
      playbackSpeed: recorded.playbackSpeed,
      driveMode: MotionDriveMode.position,
      returnToStartFirst: recorded.returnToStartFirst,
    );
  }
}
