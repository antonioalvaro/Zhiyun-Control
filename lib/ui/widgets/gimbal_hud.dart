import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:weebill_joycon/controller/joycon_models.dart';
import 'package:weebill_joycon/theme/studio_theme.dart';

/// Interactive Pan/Tilt reticle + Roll horizon HUD with touch/mouse drag fallback.
class GimbalHud extends StatefulWidget {
  const GimbalHud({
    super.key,
    required this.output,
    required this.panDeg,
    required this.tiltDeg,
    required this.rollDeg,
    required this.deadzone,
    required this.onTouchStick,
    required this.onTouchRoll,
  });

  final GimbalControlOutput output;
  final double panDeg;
  final double tiltDeg;
  final double rollDeg;
  final double deadzone;
  final void Function(double x, double y, {bool active}) onTouchStick;
  final void Function(double roll) onTouchRoll;

  @override
  State<GimbalHud> createState() => _GimbalHudState();
}

class _GimbalHudState extends State<GimbalHud> {
  double _dragX = 0.0;
  double _dragY = 0.0;
  bool _isDragging = false;

  void _updateDrag(Offset localPosition, double size) {
    final radius = size * 0.42;
    final center = Offset(size / 2, size / 2);
    final delta = localPosition - center;
    final dist = delta.distance;
    final clampedDist = math.min(dist, radius);
    final angle = delta.direction;
    final nx = dist == 0 ? 0.0 : (math.cos(angle) * clampedDist) / radius;
    final ny = dist == 0 ? 0.0 : -(math.sin(angle) * clampedDist) / radius;

    setState(() {
      _dragX = nx.clamp(-1.0, 1.0);
      _dragY = ny.clamp(-1.0, 1.0);
      _isDragging = true;
    });
    widget.onTouchStick(_dragX, _dragY, active: true);
  }

  void _endDrag() {
    setState(() {
      _dragX = 0.0;
      _dragY = 0.0;
      _isDragging = false;
    });
    widget.onTouchStick(0.0, 0.0, active: false);
  }

  @override
  Widget build(BuildContext context) {
    final out = widget.output;
    final displayX = _isDragging
        ? _dragX
        : (out.isRollModifierActive ? out.roll : out.pan);
    final displayY = _isDragging ? _dragY : out.tilt;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.control_camera, color: StudioColors.amber, size: 18),
                const SizedBox(width: 8),
                const Text(
                  'GIMBAL RETICLE',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.1,
                    color: StudioColors.textSecondary,
                  ),
                ),
                const Spacer(),
                if (out.isRollModifierActive)
                  const _HudBadge(
                    label: 'ROLL MOD',
                    color: StudioColors.cyan,
                  ),
                if (out.isRollModifierActive) const SizedBox(width: 6),
                _HudBadge(
                  label: out.activeSpeedTier.shortLabel,
                  color: out.isPrecisionHeld
                      ? StudioColors.cyan
                      : (out.isBoostHeld ? StudioColors.red : StudioColors.amber),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Center(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final size = math.min(constraints.maxWidth, 260.0);
                  return SizedBox(
                    width: size,
                    height: size,
                    child: GestureDetector(
                      onPanStart: (d) => _updateDrag(d.localPosition, size),
                      onPanUpdate: (d) => _updateDrag(d.localPosition, size),
                      onPanEnd: (_) => _endDrag(),
                      onPanCancel: _endDrag,
                      child: CustomPaint(
                        painter: _ReticlePainter(
                          x: displayX,
                          y: displayY,
                          rollVelocity: out.roll,
                          rollDeg: widget.rollDeg,
                          deadzone: widget.deadzone,
                          isRollMode: out.isRollModifierActive,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _AxisReadout(
                    label: 'PAN',
                    degrees: widget.panDeg,
                    velocity: out.pan,
                    accent: StudioColors.amber,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _AxisReadout(
                    label: 'TILT',
                    degrees: widget.tiltDeg,
                    velocity: out.tilt,
                    accent: StudioColors.amber,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _AxisReadout(
                    label: 'ROLL',
                    degrees: widget.rollDeg,
                    velocity: out.roll,
                    accent: StudioColors.cyan,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _TouchRollButton(
                  icon: Icons.rotate_left,
                  label: 'Roll -',
                  onHoldStart: () => widget.onTouchRoll(-0.7),
                  onHoldEnd: () => widget.onTouchRoll(0.0),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Drag reticle to pan/tilt without a Joy-Con',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      color: StudioColors.textSecondary.withValues(alpha: 0.85),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                _TouchRollButton(
                  icon: Icons.rotate_right,
                  label: 'Roll +',
                  onHoldStart: () => widget.onTouchRoll(0.7),
                  onHoldEnd: () => widget.onTouchRoll(0.0),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _HudBadge extends StatelessWidget {
  const _HudBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _AxisReadout extends StatelessWidget {
  const _AxisReadout({
    required this.label,
    required this.degrees,
    required this.velocity,
    required this.accent,
  });

  final String label;
  final double degrees;
  final double velocity;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final pct = (velocity * 100).round();
    final isActive = pct != 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: StudioColors.surfaceElevated,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isActive ? accent.withValues(alpha: 0.6) : StudioColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: StudioColors.textSecondary,
                ),
              ),
              Text(
                '${pct >= 0 ? '+' : ''}$pct%',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: isActive ? accent : StudioColors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            '${degrees.toStringAsFixed(1)}°',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _TouchRollButton extends StatelessWidget {
  const _TouchRollButton({
    required this.icon,
    required this.label,
    required this.onHoldStart,
    required this.onHoldEnd,
  });

  final IconData icon;
  final String label;
  final VoidCallback onHoldStart;
  final VoidCallback onHoldEnd;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => onHoldStart(),
      onTapUp: (_) => onHoldEnd(),
      onTapCancel: onHoldEnd,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: StudioColors.surfaceElevated,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: StudioColors.borderStrong),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: StudioColors.cyan),
            const SizedBox(width: 4),
            Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReticlePainter extends CustomPainter {
  const _ReticlePainter({
    required this.x,
    required this.y,
    required this.rollVelocity,
    required this.rollDeg,
    required this.deadzone,
    required this.isRollMode,
  });

  final double x;
  final double y;
  final double rollVelocity;
  final double rollDeg;
  final double deadzone;
  final bool isRollMode;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerRadius = size.width * 0.44;
    final activeColor = isRollMode ? StudioColors.cyan : StudioColors.amber;

    final bgPaint = Paint()..color = StudioColors.surfaceElevated;
    canvas.drawCircle(center, outerRadius, bgPaint);

    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = StudioColors.borderStrong;
    canvas.drawCircle(center, outerRadius, ringPaint);
    canvas.drawCircle(center, outerRadius * 0.55, ringPaint);

    // Deadzone ring
    final deadzonePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = StudioColors.textSecondary.withValues(alpha: 0.35);
    canvas.drawCircle(center, outerRadius * deadzone.clamp(0.05, 0.4), deadzonePaint);

    // Crosshairs
    final crossPaint = Paint()
      ..strokeWidth = 1
      ..color = StudioColors.borderStrong;
    canvas.drawLine(
      Offset(center.dx - outerRadius, center.dy),
      Offset(center.dx + outerRadius, center.dy),
      crossPaint,
    );
    canvas.drawLine(
      Offset(center.dx, center.dy - outerRadius),
      Offset(center.dx, center.dy + outerRadius),
      crossPaint,
    );

    // Live horizon line showing current gimbal Roll angle
    final rad = -rollDeg * math.pi / 180.0;
    final horizonHalf = outerRadius * 0.36;
    final hx = math.cos(rad) * horizonHalf;
    final hy = math.sin(rad) * horizonHalf;
    final horizonPaint = Paint()
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..color = StudioColors.cyan.withValues(alpha: 0.55);
    canvas.drawLine(
      Offset(center.dx - hx, center.dy - hy),
      Offset(center.dx + hx, center.dy + hy),
      horizonPaint,
    );

    // Outer roll velocity arc
    if (rollVelocity.abs() > 0.01) {
      final arcPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..color = StudioColors.cyan;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: outerRadius + 6),
        -math.pi / 2,
        rollVelocity * (math.pi / 2),
        false,
        arcPaint,
      );
    }

    // Active stick dot
    final dotOffset = Offset(
      center.dx + (x * outerRadius),
      center.dy - (y * outerRadius),
    );
    final vectorPaint = Paint()
      ..strokeWidth = 2.2
      ..color = activeColor.withValues(alpha: 0.7);
    canvas.drawLine(center, dotOffset, vectorPaint);

    final glowPaint = Paint()..color = activeColor.withValues(alpha: 0.24);
    canvas.drawCircle(dotOffset, 15, glowPaint);

    final dotPaint = Paint()..color = activeColor;
    canvas.drawCircle(dotOffset, 7.5, dotPaint);
  }

  @override
  bool shouldRepaint(covariant _ReticlePainter oldDelegate) {
    return oldDelegate.x != x ||
        oldDelegate.y != y ||
        oldDelegate.rollVelocity != rollVelocity ||
        oldDelegate.rollDeg != rollDeg ||
        oldDelegate.deadzone != deadzone ||
        oldDelegate.isRollMode != isRollMode;
  }
}
