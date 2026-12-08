import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:weebill_joycon/motion/speed_curve.dart';
import 'package:weebill_joycon/theme/studio_theme.dart';

/// Compact sparkline preview + preset name pill for a [SpeedCurve].
class SpeedCurveBadge extends StatelessWidget {
  const SpeedCurveBadge({
    super.key,
    required this.curve,
  });

  final SpeedCurve curve;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: StudioColors.background,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: StudioColors.borderStrong),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 44,
            height: 24,
            child: CustomPaint(
              painter: _SparklinePainter(curve: curve),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            curve.displayName,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: StudioColors.amber,
            ),
          ),
        ],
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  const _SparklinePainter({required this.curve});

  final SpeedCurve curve;

  @override
  void paint(Canvas canvas, Size size) {
    final minY = math.min(0.0, math.min(curve.y1, curve.y2));
    final maxY = math.max(1.0, math.max(curve.y1, curve.y2));
    final spanY = math.max(1.0, maxY - minY);

    double mapY(double y) {
      final norm = (y - minY) / spanY;
      return size.height - 2 - norm * (size.height - 4);
    }

    final refPaint = Paint()
      ..color = StudioColors.borderStrong
      ..strokeWidth = 0.8;
    canvas.drawLine(
      Offset(0, mapY(0.0)),
      Offset(size.width, mapY(0.0)),
      refPaint,
    );
    canvas.drawLine(
      Offset(0, mapY(1.0)),
      Offset(size.width, mapY(1.0)),
      refPaint,
    );

    final path = Path();
    const steps = 28;
    for (var i = 0; i <= steps; i++) {
      final x = i / steps;
      final y = curve.evaluate(x);
      final pt = Offset(x * size.width, mapY(y));
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    final curvePaint = Paint()
      ..color = StudioColors.amber
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(path, curvePaint);
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter oldDelegate) =>
      oldDelegate.curve != curve;
}

/// Interactive draggable Cubic Bézier editor with optional speed-profile overlay.
class BezierCurveEditor extends StatefulWidget {
  const BezierCurveEditor({
    super.key,
    required this.curve,
    required this.onChanged,
    this.allowOvershoot = true,
    this.showSpeedOverlay = true,
    this.liveInputX,
    this.presetChoices,
  });

  final SpeedCurve curve;
  final ValueChanged<SpeedCurve> onChanged;
  final bool allowOvershoot;
  final bool showSpeedOverlay;
  final double? liveInputX;
  final List<({String label, SpeedCurve curve})>? presetChoices;

  @override
  State<BezierCurveEditor> createState() => _BezierCurveEditorState();
}

class _BezierCurveEditorState extends State<BezierCurveEditor> {
  static const double _padding = 18.0;
  int? _activeHandle;

  double get _minY => widget.allowOvershoot ? -0.35 : 0.0;
  double get _maxY => widget.allowOvershoot ? 1.35 : 1.0;

  Offset _toCanvas(double x, double y, Size size) {
    final plotW = size.width - 2 * _padding;
    final plotH = size.height - 2 * _padding;
    final cx = _padding + x * plotW;
    final normY = (y - _minY) / (_maxY - _minY);
    final cy = _padding + (1.0 - normY) * plotH;
    return Offset(cx, cy);
  }

  (double, double) _fromCanvas(Offset pos, Size size) {
    final plotW = math.max(1.0, size.width - 2 * _padding);
    final plotH = math.max(1.0, size.height - 2 * _padding);
    final nx = ((pos.dx - _padding) / plotW).clamp(0.0, 1.0);
    final normY = 1.0 - ((pos.dy - _padding) / plotH);
    final ny = (_minY + normY * (_maxY - _minY)).clamp(_minY, _maxY);
    return (nx, ny);
  }

  void _onPanStart(DragStartDetails details, Size size) {
    final p1 = _toCanvas(widget.curve.x1, widget.curve.y1, size);
    final p2 = _toCanvas(widget.curve.x2, widget.curve.y2, size);
    final d1 = (details.localPosition - p1).distance;
    final d2 = (details.localPosition - p2).distance;
    if (d1 <= d2 && d1 <= 46.0) {
      setState(() => _activeHandle = 1);
    } else if (d2 < d1 && d2 <= 46.0) {
      setState(() => _activeHandle = 2);
    } else {
      setState(() => _activeHandle = null);
    }
  }

  void _onPanUpdate(DragUpdateDetails details, Size size) {
    if (_activeHandle == null) return;
    final (nx, ny) = _fromCanvas(details.localPosition, size);
    if (_activeHandle == 1) {
      widget.onChanged(widget.curve.copyWith(x1: nx, y1: ny));
    } else {
      widget.onChanged(widget.curve.copyWith(x2: nx, y2: ny));
    }
  }

  void _onPanEnd() {
    if (_activeHandle != null) {
      setState(() => _activeHandle = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final curve = widget.curve;
    final presets = widget.presetChoices ??
        SpeedCurvePreset.values
            .where((p) => p != SpeedCurvePreset.custom)
            .map((p) => (label: p.label, curve: SpeedCurve.fromPreset(p)))
            .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth.isFinite
                ? constraints.maxWidth
                : 320.0;
            const height = 220.0;
            final size = Size(width, height);

            return Container(
              height: height,
              decoration: BoxDecoration(
                color: StudioColors.background,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: StudioColors.borderStrong),
              ),
              child: GestureDetector(
                onPanStart: (d) => _onPanStart(d, size),
                onPanUpdate: (d) => _onPanUpdate(d, size),
                onPanEnd: (_) => _onPanEnd(),
                onPanCancel: _onPanEnd,
                child: CustomPaint(
                  size: size,
                  painter: _BezierEditorPainter(
                    curve: curve,
                    minY: _minY,
                    maxY: _maxY,
                    padding: _padding,
                    showSpeedOverlay: widget.showSpeedOverlay,
                    liveInputX: widget.liveInputX,
                    activeHandle: _activeHandle,
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Text(
                curve.cssLabel,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12,
                  color: StudioColors.cyan,
                ),
              ),
            ),
            Text(
              curve.displayName,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: StudioColors.amber,
              ),
            ),
          ],
        ),
        if (widget.showSpeedOverlay) ...[
          const SizedBox(height: 4),
          const Text(
            'Amber = Position Curve   ·   Cyan Fill = Speed Ramp   ·   Drag P1 / P2',
            style: TextStyle(fontSize: 11, color: StudioColors.textSecondary),
          ),
        ],
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: presets.map((item) {
            final selected = curve == item.curve;
            return ChoiceChip(
              selected: selected,
              showCheckmark: false,
              label: Text(item.label, style: const TextStyle(fontSize: 11)),
              selectedColor: StudioColors.amber.withValues(alpha: 0.18),
              backgroundColor: StudioColors.surfaceElevated,
              side: BorderSide(
                color: selected
                    ? StudioColors.amber
                    : StudioColors.borderStrong,
              ),
              onSelected: (_) => widget.onChanged(item.curve),
            );
          }).toList(),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _CompactHandleSlider(
                label: 'P1 X: ${curve.x1.toStringAsFixed(2)}',
                value: curve.x1,
                min: 0.0,
                max: 1.0,
                color: StudioColors.amber,
                onChanged: (v) => widget.onChanged(curve.copyWith(x1: v)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _CompactHandleSlider(
                label: 'P1 Y: ${curve.y1.toStringAsFixed(2)}',
                value: curve.y1.clamp(_minY, _maxY),
                min: _minY,
                max: _maxY,
                color: StudioColors.amber,
                onChanged: (v) => widget.onChanged(curve.copyWith(y1: v)),
              ),
            ),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: _CompactHandleSlider(
                label: 'P2 X: ${curve.x2.toStringAsFixed(2)}',
                value: curve.x2,
                min: 0.0,
                max: 1.0,
                color: StudioColors.cyan,
                onChanged: (v) => widget.onChanged(curve.copyWith(x2: v)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _CompactHandleSlider(
                label: 'P2 Y: ${curve.y2.clamp(_minY, _maxY).toStringAsFixed(2)}',
                value: curve.y2.clamp(_minY, _maxY),
                min: _minY,
                max: _maxY,
                color: StudioColors.cyan,
                onChanged: (v) => widget.onChanged(curve.copyWith(y2: v)),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _CompactHandleSlider extends StatelessWidget {
  const _CompactHandleSlider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.color,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final Color color;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: color,
            thumbColor: color,
            overlayColor: color.withValues(alpha: 0.16),
          ),
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

class _BezierEditorPainter extends CustomPainter {
  const _BezierEditorPainter({
    required this.curve,
    required this.minY,
    required this.maxY,
    required this.padding,
    required this.showSpeedOverlay,
    required this.liveInputX,
    required this.activeHandle,
  });

  final SpeedCurve curve;
  final double minY;
  final double maxY;
  final double padding;
  final bool showSpeedOverlay;
  final double? liveInputX;
  final int? activeHandle;

  Offset _toCanvas(double x, double y, Size size) {
    final plotW = size.width - 2 * padding;
    final plotH = size.height - 2 * padding;
    final cx = padding + x * plotW;
    final normY = (y - minY) / (maxY - minY);
    final cy = padding + (1.0 - normY) * plotH;
    return Offset(cx, cy);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = StudioColors.border
      ..strokeWidth = 0.8;

    for (var i = 0; i <= 4; i++) {
      final f = i / 4.0;
      final vx = _toCanvas(f, minY, size).dx;
      canvas.drawLine(
        Offset(vx, padding),
        Offset(vx, size.height - padding),
        gridPaint,
      );
      final hy = _toCanvas(0.0, f, size).dy;
      canvas.drawLine(
        Offset(padding, hy),
        Offset(size.width - padding, hy),
        gridPaint,
      );
    }

    // Reference y=0 and y=1 lines
    final refPaint = Paint()
      ..color = StudioColors.borderStrong
      ..strokeWidth = 1.1;
    final p00 = _toCanvas(0.0, 0.0, size);
    final p10 = _toCanvas(1.0, 0.0, size);
    final p01 = _toCanvas(0.0, 1.0, size);
    final p11 = _toCanvas(1.0, 1.0, size);
    canvas.drawLine(p00, p10, refPaint);
    canvas.drawLine(p01, p11, refPaint);
    canvas.drawLine(
      p00,
      p11,
      Paint()
        ..color = StudioColors.textSecondary.withValues(alpha: 0.25)
        ..strokeWidth = 1.0,
    );

    // Optional speed overlay (instantaneous dy/dx normalized)
    if (showSpeedOverlay) {
      const steps = 64;
      final speeds = <double>[];
      var peak = 1.2;
      for (var i = 0; i <= steps; i++) {
        final s = curve.speedAt(i / steps).abs();
        speeds.add(s);
        if (s > peak) peak = s;
      }
      final fillPath = Path()..moveTo(p00.dx, p00.dy);
      final strokePath = Path();
      for (var i = 0; i <= steps; i++) {
        final x = i / steps;
        final normS = (speeds[i] / peak).clamp(0.0, 1.0);
        final pt = _toCanvas(x, normS, size);
        fillPath.lineTo(pt.dx, pt.dy);
        if (i == 0) {
          strokePath.moveTo(pt.dx, pt.dy);
        } else {
          strokePath.lineTo(pt.dx, pt.dy);
        }
      }
      fillPath
        ..lineTo(p10.dx, p10.dy)
        ..close();

      canvas.drawPath(
        fillPath,
        Paint()..color = StudioColors.cyan.withValues(alpha: 0.12),
      );
      canvas.drawPath(
        strokePath,
        Paint()
          ..color = StudioColors.cyan.withValues(alpha: 0.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3,
      );
    }

    // Control handles P1 & P2 and tangent arms
    final h1 = _toCanvas(curve.x1, curve.y1, size);
    final h2 = _toCanvas(curve.x2, curve.y2, size);

    _drawDashedLine(
      canvas,
      p00,
      h1,
      StudioColors.amber.withValues(alpha: 0.65),
    );
    _drawDashedLine(
      canvas,
      p11,
      h2,
      StudioColors.cyan.withValues(alpha: 0.65),
    );

    // Main Cubic Bézier curve
    final curvePath = Path();
    const curveSteps = 80;
    for (var i = 0; i <= curveSteps; i++) {
      final x = i / curveSteps;
      final y = curve.evaluate(x);
      final pt = _toCanvas(x, y, size);
      if (i == 0) {
        curvePath.moveTo(pt.dx, pt.dy);
      } else {
        curvePath.lineTo(pt.dx, pt.dy);
      }
    }
    canvas.drawPath(
      curvePath,
      Paint()
        ..color = StudioColors.amber
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.8
        ..strokeCap = StrokeCap.round,
    );

    // Live input dot (e.g., Joy-Con stick position)
    if (liveInputX != null) {
      final lx = liveInputX!.clamp(0.0, 1.0);
      final ly = curve.evaluate(lx);
      final lpt = _toCanvas(lx, ly, size);
      canvas.drawLine(
        Offset(lpt.dx, padding),
        Offset(lpt.dx, size.height - padding),
        Paint()
          ..color = StudioColors.green.withValues(alpha: 0.35)
          ..strokeWidth = 1.0,
      );
      canvas.drawCircle(
        lpt,
        10.0,
        Paint()..color = StudioColors.green.withValues(alpha: 0.25),
      );
      canvas.drawCircle(
        lpt,
        5.0,
        Paint()..color = StudioColors.green,
      );
    }

    _drawHandle(canvas, h1, StudioColors.amber, activeHandle == 1);
    _drawHandle(canvas, h2, StudioColors.cyan, activeHandle == 2);
  }

  void _drawDashedLine(Canvas canvas, Offset a, Offset b, Color color) {
    final total = (b - a).distance;
    if (total <= 1.0) return;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.4;
    const dash = 5.0;
    const gap = 4.0;
    var dist = 0.0;
    final dir = (b - a) / total;
    while (dist < total) {
      final end = math.min(dist + dash, total);
      canvas.drawLine(a + dir * dist, a + dir * end, paint);
      dist += dash + gap;
    }
  }

  void _drawHandle(Canvas canvas, Offset center, Color color, bool isActive) {
    if (isActive) {
      canvas.drawCircle(
        center,
        15.0,
        Paint()..color = color.withValues(alpha: 0.25),
      );
    }
    canvas.drawCircle(
      center,
      8.0,
      Paint()..color = StudioColors.surface,
    );
    canvas.drawCircle(
      center,
      8.0,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4,
    );
    canvas.drawCircle(center, 3.2, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _BezierEditorPainter oldDelegate) {
    return oldDelegate.curve != curve ||
        oldDelegate.minY != minY ||
        oldDelegate.maxY != maxY ||
        oldDelegate.showSpeedOverlay != showSpeedOverlay ||
        oldDelegate.liveInputX != liveInputX ||
        oldDelegate.activeHandle != activeHandle;
  }
}

/// Opens a modal dialog to edit a [SpeedCurve] interactively.
Future<SpeedCurve?> showBezierCurveEditorDialog({
  required BuildContext context,
  required String title,
  required SpeedCurve initialCurve,
  bool allowOvershoot = true,
  bool showSpeedOverlay = true,
  List<({String label, SpeedCurve curve})>? presetChoices,
}) {
  var draft = initialCurve;
  return showDialog<SpeedCurve>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: BezierCurveEditor(
              curve: draft,
              allowOvershoot: allowOvershoot,
              showSpeedOverlay: showSpeedOverlay,
              presetChoices: presetChoices,
              onChanged: (updated) => setDialogState(() => draft = updated),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, draft),
            child: const Text('Apply Curve'),
          ),
        ],
      ),
    ),
  );
}
