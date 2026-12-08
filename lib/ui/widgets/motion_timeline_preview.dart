import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:weebill_joycon/motion/motion_engine.dart';
import 'package:weebill_joycon/motion/motion_models.dart';
import 'package:weebill_joycon/theme/studio_theme.dart';

/// Custom-painted 3-axis trajectory graph (Pan/Tilt/Roll) with live playhead.
class MotionTimelinePreview extends StatelessWidget {
  const MotionTimelinePreview({
    super.key,
    required this.program,
    required this.playbackProgress,
    required this.isPlaying,
    this.showSpeedProfile = true,
  });

  final MotionProgram program;
  final double playbackProgress;
  final bool isPlaying;
  final bool showSpeedProfile;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 146,
          decoration: BoxDecoration(
            color: StudioColors.background,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: StudioColors.border),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          child: CustomPaint(
            painter: _TimelinePainter(
              program: program,
              playbackProgress: playbackProgress,
              isPlaying: isPlaying,
              showSpeedProfile: showSpeedProfile,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 14,
          runSpacing: 4,
          children: [
            const _LegendDot(color: StudioColors.amber, label: 'Pan'),
            const _LegendDot(color: StudioColors.cyan, label: 'Tilt'),
            const _LegendDot(color: StudioColors.green, label: 'Roll'),
            if (showSpeedProfile)
              _LegendDot(
                color: StudioColors.textPrimary.withValues(alpha: 0.45),
                label: 'Speed Envelope',
              ),
          ],
        ),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            color: StudioColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _TimelinePainter extends CustomPainter {
  const _TimelinePainter({
    required this.program,
    required this.playbackProgress,
    required this.isPlaying,
    required this.showSpeedProfile,
  });

  final MotionProgram program;
  final double playbackProgress;
  final bool isPlaying;
  final bool showSpeedProfile;

  @override
  void paint(Canvas canvas, Size size) {
    final centerY = size.height / 2;
    final zeroLinePaint = Paint()
      ..color = StudioColors.borderStrong
      ..strokeWidth = 1.0;
    canvas.drawLine(Offset(0, centerY), Offset(size.width, centerY), zeroLinePaint);

    // Subtle horizontal +/- grid lines
    final gridPaint = Paint()
      ..color = StudioColors.border
      ..strokeWidth = 0.8;
    canvas.drawLine(
      Offset(0, size.height * 0.2),
      Offset(size.width, size.height * 0.2),
      gridPaint,
    );
    canvas.drawLine(
      Offset(0, size.height * 0.8),
      Offset(size.width, size.height * 0.8),
      gridPaint,
    );

    if (!program.isPlayable) {
      return;
    }

    final baseSec = math.max(0.1, program.baseDuration.inMilliseconds / 1000.0);
    final previewProgram = program.copyWith(
      repeatMode: PlaybackRepeatMode.once,
      playbackSpeed: 1.0,
    );

    const sampleCount = 90;
    final panPoints = <Offset>[];
    final tiltPoints = <Offset>[];
    final rollPoints = <Offset>[];

    var maxAbsDeg = 35.0;
    final evals = <MotionEvaluation>[];
    for (var i = 0; i <= sampleCount; i++) {
      final t = (i / sampleCount) * baseSec;
      final eval = MotionTrajectoryEvaluator.evaluateProgram(previewProgram, t);
      evals.add(eval);
      maxAbsDeg = math.max(maxAbsDeg, eval.targetPose.panDeg.abs());
      maxAbsDeg = math.max(maxAbsDeg, eval.targetPose.tiltDeg.abs());
      maxAbsDeg = math.max(maxAbsDeg, eval.targetPose.rollDeg.abs());
    }

    double mapY(double deg) {
      final norm = (deg / maxAbsDeg).clamp(-1.0, 1.0);
      return centerY - norm * (size.height * 0.42);
    }

    for (var i = 0; i <= sampleCount; i++) {
      final x = (i / sampleCount) * size.width;
      final pose = evals[i].targetPose;
      panPoints.add(Offset(x, mapY(pose.panDeg)));
      tiltPoints.add(Offset(x, mapY(pose.tiltDeg)));
      rollPoints.add(Offset(x, mapY(pose.rollDeg)));
    }

    if (showSpeedProfile) {
      var peakSpeed = 0.05;
      final speeds = <double>[];
      for (final ev in evals) {
        final s = math.sqrt(
          ev.panVel * ev.panVel +
              ev.tiltVel * ev.tiltVel +
              ev.rollVel * ev.rollVel,
        );
        speeds.add(s);
        if (s > peakSpeed) peakSpeed = s;
      }
      final fillPath = Path()..moveTo(0, size.height);
      final strokePath = Path();
      for (var i = 0; i <= sampleCount; i++) {
        final x = (i / sampleCount) * size.width;
        final normS = (speeds[i] / peakSpeed).clamp(0.0, 1.0);
        final y = size.height - normS * (size.height * 0.85);
        fillPath.lineTo(x, y);
        if (i == 0) {
          strokePath.moveTo(x, y);
        } else {
          strokePath.lineTo(x, y);
        }
      }
      fillPath
        ..lineTo(size.width, size.height)
        ..close();
      canvas.drawPath(
        fillPath,
        Paint()..color = StudioColors.textPrimary.withValues(alpha: 0.08),
      );
      canvas.drawPath(
        strokePath,
        Paint()
          ..color = StudioColors.textPrimary.withValues(alpha: 0.28)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1,
      );
    }

    _drawSeries(canvas, panPoints, StudioColors.amber);
    _drawSeries(canvas, tiltPoints, StudioColors.cyan);
    _drawSeries(canvas, rollPoints, StudioColors.green);

    // Draw keyframe dots along the Pan trajectory
    if (program.kind == MotionProgramKind.keyframes &&
        program.keyframes.length >= 2) {
      var cursorSec = program.keyframes.first.holdSec;
      _drawKeyframeMarker(
        canvas,
        0.0,
        mapY(program.keyframes.first.pose.panDeg),
      );
      for (var i = 1; i < program.keyframes.length; i++) {
        cursorSec += program.keyframes[i].transitionSec;
        final x = ((cursorSec / baseSec) * size.width).clamp(0.0, size.width);
        _drawKeyframeMarker(
          canvas,
          x,
          mapY(program.keyframes[i].pose.panDeg),
        );
        cursorSec += program.keyframes[i].holdSec;
      }
    }

    // Playhead line
    if (isPlaying || playbackProgress > 0.0) {
      final px = (playbackProgress.clamp(0.0, 1.0)) * size.width;
      final playheadPaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.9)
        ..strokeWidth = 1.6;
      canvas.drawLine(Offset(px, 0), Offset(px, size.height), playheadPaint);
    }
  }

  void _drawSeries(Canvas canvas, List<Offset> points, Color color) {
    if (points.length < 2) return;
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      path.lineTo(points[i].dx, points[i].dy);
    }
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, paint);
  }

  void _drawKeyframeMarker(Canvas canvas, double x, double y) {
    final fill = Paint()..color = StudioColors.textPrimary;
    final border = Paint()
      ..color = StudioColors.amber
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    canvas.drawCircle(Offset(x, y), 4.0, fill);
    canvas.drawCircle(Offset(x, y), 4.0, border);
  }

  @override
  bool shouldRepaint(covariant _TimelinePainter oldDelegate) {
    return oldDelegate.program != program ||
        oldDelegate.playbackProgress != playbackProgress ||
        oldDelegate.isPlaying != isPlaying ||
        oldDelegate.showSpeedProfile != showSpeedProfile;
  }
}
