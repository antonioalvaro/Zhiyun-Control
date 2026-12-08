import 'dart:math' as math;

import 'package:weebill_joycon/motion/speed_curve.dart';
import 'package:weebill_joycon/protocol/weebill_protocol.dart';

/// Easing curves for keyframe transitions.
enum MotionEasing {
  linear(label: 'Linear'),
  easeInOut(label: 'Ease In/Out'),
  easeInOutCubic(label: 'Cinema Cubic'),
  easeOut(label: 'Ease Out'),
  easeIn(label: 'Ease In');

  const MotionEasing({required this.label});
  final String label;

  double apply(double t) {
    final x = t.clamp(0.0, 1.0);
    return switch (this) {
      MotionEasing.linear => x,
      MotionEasing.easeInOut => 0.5 * (1.0 - math.cos(math.pi * x)),
      MotionEasing.easeInOutCubic => x < 0.5
          ? 4.0 * x * x * x
          : 1.0 - math.pow(-2.0 * x + 2.0, 3) / 2.0,
      MotionEasing.easeOut => 1.0 - math.pow(1.0 - x, 3).toDouble(),
      MotionEasing.easeIn => x * x * x,
    };
  }

  SpeedCurve toSpeedCurve() {
    return switch (this) {
      MotionEasing.linear => SpeedCurve.fromPreset(SpeedCurvePreset.linear),
      MotionEasing.easeInOut =>
        SpeedCurve.fromPreset(SpeedCurvePreset.gentleFeather),
      MotionEasing.easeInOutCubic =>
        SpeedCurve.fromPreset(SpeedCurvePreset.cinemaS),
      MotionEasing.easeOut => SpeedCurve.fromPreset(SpeedCurvePreset.easeOut),
      MotionEasing.easeIn => SpeedCurve.fromPreset(SpeedCurvePreset.easeIn),
    };
  }

  static MotionEasing fromName(String? name) {
    for (final value in values) {
      if (value.name == name) return value;
    }
    return MotionEasing.easeInOutCubic;
  }
}

/// Playback repetition mode for both keyframe sequences and recorded paths.
enum PlaybackRepeatMode {
  once(label: 'Once'),
  loop(label: 'Loop'),
  pingPong(label: 'Ping-Pong');

  const PlaybackRepeatMode({required this.label});
  final String label;

  static PlaybackRepeatMode fromName(String? name) {
    for (final value in values) {
      if (value.name == name) return value;
    }
    return PlaybackRepeatMode.once;
  }
}

/// Whether playback drives absolute angles (0x06–0x08) or velocities (0x01–0x03).
enum MotionDriveMode {
  position(
    label: 'Angles (0x06–08)',
    description: 'Drives exact Pan/Tilt/Roll target angles smoothly.',
  ),
  velocity(
    label: 'Velocity (0x01–03)',
    description: 'Replays continuous joystick velocity commands.',
  );

  const MotionDriveMode({
    required this.label,
    required this.description,
  });

  final String label;
  final String description;

  static MotionDriveMode fromName(String? name) {
    for (final value in values) {
      if (value.name == name) return value;
    }
    return MotionDriveMode.position;
  }
}

/// Distinguishes keyframe sequences from real-time captured joystick paths.
enum MotionProgramKind {
  keyframes,
  recordedPath;

  static MotionProgramKind fromName(String? name) {
    for (final value in values) {
      if (value.name == name) return value;
    }
    return MotionProgramKind.keyframes;
  }
}

/// Current state of the motion playback engine.
enum MotionPlayerPhase {
  idle,
  movingToStart,
  playing,
  paused,
}

/// Three-axis gimbal orientation in degrees.
class GimbalPose {
  const GimbalPose({
    this.panDeg = 0.0,
    this.tiltDeg = 0.0,
    this.rollDeg = 0.0,
  });

  final double panDeg;
  final double tiltDeg;
  final double rollDeg;

  /// Shortest signed angular delta in [-180, 180] from [fromDeg] to [toDeg].
  static double shortestAngleDelta(double fromDeg, double toDeg) {
    var delta = (toDeg - fromDeg) % 360.0;
    if (delta > 180.0) delta -= 360.0;
    if (delta < -180.0) delta += 360.0;
    return delta;
  }

  /// Linearly interpolates between [a] and [b], taking shortest path across Pan wrap.
  static GimbalPose lerp(GimbalPose a, GimbalPose b, double t) {
    final pan = WeebillPacketBuilder.normalizeSignedDegrees(
      a.panDeg + shortestAngleDelta(a.panDeg, b.panDeg) * t,
    );
    final tilt = (a.tiltDeg + (b.tiltDeg - a.tiltDeg) * t).clamp(-90.0, 90.0);
    final roll = (a.rollDeg + (b.rollDeg - a.rollDeg) * t).clamp(-45.0, 45.0);
    return GimbalPose(panDeg: pan, tiltDeg: tilt, rollDeg: roll);
  }

  GimbalPose copyWith({
    double? panDeg,
    double? tiltDeg,
    double? rollDeg,
  }) {
    return GimbalPose(
      panDeg: panDeg ?? this.panDeg,
      tiltDeg: tiltDeg ?? this.tiltDeg,
      rollDeg: rollDeg ?? this.rollDeg,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'panDeg': panDeg,
        'tiltDeg': tiltDeg,
        'rollDeg': rollDeg,
      };

  factory GimbalPose.fromJson(Map<String, dynamic> json) {
    return GimbalPose(
      panDeg: (json['panDeg'] as num?)?.toDouble() ?? 0.0,
      tiltDeg: (json['tiltDeg'] as num?)?.toDouble() ?? 0.0,
      rollDeg: (json['rollDeg'] as num?)?.toDouble() ?? 0.0,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is GimbalPose &&
        other.panDeg == panDeg &&
        other.tiltDeg == tiltDeg &&
        other.rollDeg == rollDeg;
  }

  @override
  int get hashCode => Object.hash(panDeg, tiltDeg, rollDeg);
}

/// Single keyframe waypoint in a [MotionProgram].
class MotionKeyframe {
  MotionKeyframe({
    required this.id,
    required this.label,
    required this.pose,
    double transitionSec = 3.0,
    double holdSec = 0.5,
    this.easing = MotionEasing.easeInOutCubic,
    SpeedCurve? speedCurve,
    this.gimbalMode,
  })  : transitionSec = transitionSec.clamp(0.2, 120.0),
        holdSec = holdSec.clamp(0.0, 60.0),
        speedCurve = speedCurve ?? easing.toSpeedCurve();

  final String id;
  final String label;
  final GimbalPose pose;
  final double transitionSec;
  final double holdSec;
  final MotionEasing easing;
  final SpeedCurve speedCurve;
  final WeebillMode? gimbalMode;

  MotionKeyframe copyWith({
    String? id,
    String? label,
    GimbalPose? pose,
    double? transitionSec,
    double? holdSec,
    MotionEasing? easing,
    SpeedCurve? speedCurve,
    WeebillMode? gimbalMode,
    bool clearGimbalMode = false,
  }) {
    return MotionKeyframe(
      id: id ?? this.id,
      label: label ?? this.label,
      pose: pose ?? this.pose,
      transitionSec: transitionSec ?? this.transitionSec,
      holdSec: holdSec ?? this.holdSec,
      easing: easing ?? this.easing,
      speedCurve:
          speedCurve ?? (easing != null ? easing.toSpeedCurve() : this.speedCurve),
      gimbalMode: clearGimbalMode ? null : (gimbalMode ?? this.gimbalMode),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'label': label,
        'pose': pose.toJson(),
        'transitionSec': transitionSec,
        'holdSec': holdSec,
        'easing': easing.name,
        'speedCurve': speedCurve.toJson(),
        if (gimbalMode != null) 'gimbalMode': gimbalMode!.id,
      };

  factory MotionKeyframe.fromJson(Map<String, dynamic> json) {
    final modeId = (json['gimbalMode'] as num?)?.toInt();
    final parsedEasing = MotionEasing.fromName(json['easing'] as String?);
    final rawCurve = json['speedCurve'];
    final parsedCurve = rawCurve is Map<dynamic, dynamic>
        ? SpeedCurve.fromJson(Map<String, dynamic>.from(rawCurve))
        : parsedEasing.toSpeedCurve();
    return MotionKeyframe(
      id: json['id'] as String? ?? 'kf',
      label: json['label'] as String? ?? 'Keyframe',
      pose: GimbalPose.fromJson(
        Map<String, dynamic>.from(
          json['pose'] as Map<dynamic, dynamic>? ?? const <String, dynamic>{},
        ),
      ),
      transitionSec: (json['transitionSec'] as num?)?.toDouble() ?? 3.0,
      holdSec: (json['holdSec'] as num?)?.toDouble() ?? 0.5,
      easing: parsedEasing,
      speedCurve: parsedCurve,
      gimbalMode: modeId != null ? WeebillMode.fromId(modeId) : null,
    );
  }
}

/// Time-stamped sample captured during live Joy-Con path recording.
class RecordedMotionSample {
  const RecordedMotionSample({
    required this.elapsedMs,
    required this.panVel,
    required this.tiltVel,
    required this.rollVel,
    required this.pose,
  });

  final int elapsedMs;
  final double panVel;
  final double tiltVel;
  final double rollVel;
  final GimbalPose pose;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'elapsedMs': elapsedMs,
        'panVel': panVel,
        'tiltVel': tiltVel,
        'rollVel': rollVel,
        'pose': pose.toJson(),
      };

  factory RecordedMotionSample.fromJson(Map<String, dynamic> json) {
    return RecordedMotionSample(
      elapsedMs: (json['elapsedMs'] as num?)?.toInt() ?? 0,
      panVel: (json['panVel'] as num?)?.toDouble() ?? 0.0,
      tiltVel: (json['tiltVel'] as num?)?.toDouble() ?? 0.0,
      rollVel: (json['rollVel'] as num?)?.toDouble() ?? 0.0,
      pose: GimbalPose.fromJson(
        Map<String, dynamic>.from(
          json['pose'] as Map<dynamic, dynamic>? ?? const <String, dynamic>{},
        ),
      ),
    );
  }
}

/// Saved motion program representing either a keyframe sequence or a recorded path.
class MotionProgram {
  MotionProgram({
    required this.id,
    required this.name,
    required this.kind,
    required this.createdAt,
    this.keyframes = const <MotionKeyframe>[],
    this.samples = const <RecordedMotionSample>[],
    this.startPose = const GimbalPose(),
    this.repeatMode = PlaybackRepeatMode.once,
    double playbackSpeed = 1.0,
    MotionDriveMode? driveMode,
    this.returnToStartFirst = true,
    this.pathSpeedCurve = SpeedCurve.linear,
  })  : playbackSpeed = playbackSpeed.clamp(0.25, 2.0),
        driveMode = driveMode ??
            (kind == MotionProgramKind.keyframes
                ? MotionDriveMode.position
                : MotionDriveMode.velocity);

  final String id;
  final String name;
  final MotionProgramKind kind;
  final DateTime createdAt;
  final List<MotionKeyframe> keyframes;
  final List<RecordedMotionSample> samples;
  final GimbalPose startPose;
  final PlaybackRepeatMode repeatMode;
  final double playbackSpeed;
  final MotionDriveMode driveMode;
  final bool returnToStartFirst;
  final SpeedCurve pathSpeedCurve;

  bool get isPlayable => switch (kind) {
        MotionProgramKind.keyframes => keyframes.length >= 2,
        MotionProgramKind.recordedPath => samples.length >= 2,
      };

  Duration get baseDuration {
    if (kind == MotionProgramKind.recordedPath) {
      if (samples.isEmpty) return Duration.zero;
      return Duration(milliseconds: math.max(0, samples.last.elapsedMs));
    }
    if (keyframes.isEmpty) return Duration.zero;
    var totalSec = keyframes.first.holdSec;
    for (var i = 1; i < keyframes.length; i++) {
      totalSec += keyframes[i].transitionSec + keyframes[i].holdSec;
    }
    return Duration(milliseconds: (totalSec * 1000.0).round());
  }

  Duration get effectiveDuration {
    final baseMs = baseDuration.inMilliseconds;
    if (baseMs <= 0) return Duration.zero;
    return Duration(milliseconds: (baseMs / playbackSpeed).round());
  }

  GimbalPose? get entryPose {
    if (kind == MotionProgramKind.keyframes) {
      return keyframes.isEmpty ? null : keyframes.first.pose;
    }
    return samples.isEmpty ? startPose : samples.first.pose;
  }

  MotionProgram copyWith({
    String? id,
    String? name,
    MotionProgramKind? kind,
    DateTime? createdAt,
    List<MotionKeyframe>? keyframes,
    List<RecordedMotionSample>? samples,
    GimbalPose? startPose,
    PlaybackRepeatMode? repeatMode,
    double? playbackSpeed,
    MotionDriveMode? driveMode,
    bool? returnToStartFirst,
    SpeedCurve? pathSpeedCurve,
  }) {
    return MotionProgram(
      id: id ?? this.id,
      name: name ?? this.name,
      kind: kind ?? this.kind,
      createdAt: createdAt ?? this.createdAt,
      keyframes: keyframes ?? this.keyframes,
      samples: samples ?? this.samples,
      startPose: startPose ?? this.startPose,
      repeatMode: repeatMode ?? this.repeatMode,
      playbackSpeed: playbackSpeed ?? this.playbackSpeed,
      driveMode: driveMode ?? this.driveMode,
      returnToStartFirst: returnToStartFirst ?? this.returnToStartFirst,
      pathSpeedCurve: pathSpeedCurve ?? this.pathSpeedCurve,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'kind': kind.name,
        'createdAt': createdAt.toIso8601String(),
        'keyframes': keyframes.map((k) => k.toJson()).toList(),
        'samples': samples.map((s) => s.toJson()).toList(),
        'startPose': startPose.toJson(),
        'repeatMode': repeatMode.name,
        'playbackSpeed': playbackSpeed,
        'driveMode': driveMode.name,
        'returnToStartFirst': returnToStartFirst,
        'pathSpeedCurve': pathSpeedCurve.toJson(),
      };

  factory MotionProgram.fromJson(Map<String, dynamic> json) {
    final kind = MotionProgramKind.fromName(json['kind'] as String?);
    final rawKeyframes = json['keyframes'] as List<dynamic>? ?? const <dynamic>[];
    final rawSamples = json['samples'] as List<dynamic>? ?? const <dynamic>[];
    final rawPathCurve = json['pathSpeedCurve'];
    return MotionProgram(
      id: json['id'] as String? ?? 'prog',
      name: json['name'] as String? ?? 'Untitled Motion',
      kind: kind,
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      keyframes: rawKeyframes
          .whereType<Map<dynamic, dynamic>>()
          .map((e) => MotionKeyframe.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      samples: rawSamples
          .whereType<Map<dynamic, dynamic>>()
          .map((e) => RecordedMotionSample.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      startPose: GimbalPose.fromJson(
        Map<String, dynamic>.from(
          json['startPose'] as Map<dynamic, dynamic>? ?? const <String, dynamic>{},
        ),
      ),
      repeatMode: PlaybackRepeatMode.fromName(json['repeatMode'] as String?),
      playbackSpeed: (json['playbackSpeed'] as num?)?.toDouble() ?? 1.0,
      driveMode: MotionDriveMode.fromName(json['driveMode'] as String?),
      returnToStartFirst: json['returnToStartFirst'] as bool? ?? true,
      pathSpeedCurve: rawPathCurve is Map<dynamic, dynamic>
          ? SpeedCurve.fromJson(Map<String, dynamic>.from(rawPathCurve))
          : SpeedCurve.linear,
    );
  }

  /// Default cinematic presets ready to preview right away.
  static List<MotionProgram> starterPresets() {
    final now = DateTime.now();
    return <MotionProgram>[
      MotionProgram(
        id: 'preset_slow_pan_reveal',
        name: 'Slow Pan Reveal',
        kind: MotionProgramKind.keyframes,
        createdAt: now,
        keyframes: <MotionKeyframe>[
          MotionKeyframe(
            id: 'kf_pan_a',
            label: 'Start Left',
            pose: const GimbalPose(panDeg: -35.0, tiltDeg: 0.0, rollDeg: 0.0),
            transitionSec: 3.5,
            holdSec: 0.5,
            easing: MotionEasing.easeInOutCubic,
            speedCurve: SpeedCurve.fromPreset(SpeedCurvePreset.cinemaS),
          ),
          MotionKeyframe(
            id: 'kf_pan_b',
            label: 'End Right',
            pose: const GimbalPose(panDeg: 35.0, tiltDeg: 0.0, rollDeg: 0.0),
            transitionSec: 4.5,
            holdSec: 0.5,
            easing: MotionEasing.easeInOutCubic,
            speedCurve: SpeedCurve.fromPreset(SpeedCurvePreset.cinemaS),
          ),
        ],
      ),
      MotionProgram(
        id: 'preset_tilt_hero',
        name: 'Tilt-Up Hero Reveal',
        kind: MotionProgramKind.keyframes,
        createdAt: now,
        keyframes: <MotionKeyframe>[
          MotionKeyframe(
            id: 'kf_hero_a',
            label: 'Low Floor',
            pose: const GimbalPose(panDeg: 0.0, tiltDeg: -25.0, rollDeg: 0.0),
            transitionSec: 3.0,
            holdSec: 0.6,
            easing: MotionEasing.easeInOutCubic,
            speedCurve: SpeedCurve.fromPreset(SpeedCurvePreset.cinemaS),
          ),
          MotionKeyframe(
            id: 'kf_hero_b',
            label: 'Subject Eye-Line',
            pose: const GimbalPose(panDeg: 10.0, tiltDeg: 12.0, rollDeg: 0.0),
            transitionSec: 4.0,
            holdSec: 0.8,
            easing: MotionEasing.easeOut,
            speedCurve: SpeedCurve.fromPreset(SpeedCurvePreset.easeOut),
          ),
        ],
      ),
      MotionProgram(
        id: 'preset_parallax_sweep',
        name: '3-Point Parallax Sweep',
        kind: MotionProgramKind.keyframes,
        createdAt: now,
        keyframes: <MotionKeyframe>[
          MotionKeyframe(
            id: 'kf_par_a',
            label: 'Point A',
            pose: const GimbalPose(panDeg: -40.0, tiltDeg: -10.0, rollDeg: -6.0),
            transitionSec: 3.0,
            holdSec: 0.4,
            easing: MotionEasing.easeInOutCubic,
            speedCurve: SpeedCurve.fromPreset(SpeedCurvePreset.cinemaS),
          ),
          MotionKeyframe(
            id: 'kf_par_b',
            label: 'Center Apex',
            pose: const GimbalPose(panDeg: 0.0, tiltDeg: 8.0, rollDeg: 0.0),
            transitionSec: 3.2,
            holdSec: 0.3,
            easing: MotionEasing.easeInOut,
            speedCurve: SpeedCurve.fromPreset(SpeedCurvePreset.expoRamp),
          ),
          MotionKeyframe(
            id: 'kf_par_c',
            label: 'Point C',
            pose: const GimbalPose(panDeg: 40.0, tiltDeg: -6.0, rollDeg: 6.0),
            transitionSec: 3.2,
            holdSec: 0.4,
            easing: MotionEasing.easeInOutCubic,
            speedCurve: SpeedCurve.fromPreset(SpeedCurvePreset.cinemaS),
          ),
        ],
      ),
    ];
  }
}
