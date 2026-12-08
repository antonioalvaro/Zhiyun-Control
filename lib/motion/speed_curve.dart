/// Built-in Cubic Bézier & easing presets for camera moves and Joy-Con response.
enum SpeedCurvePreset {
  linear('Linear', 0.00, 0.00, 1.00, 1.00),
  ease('Ease', 0.25, 0.10, 0.25, 1.00),
  easeIn('Ease In', 0.42, 0.00, 1.00, 1.00),
  easeOut('Ease Out', 0.00, 0.00, 0.58, 1.00),
  easeInOut('Ease In-Out', 0.42, 0.00, 0.58, 1.00),
  cinemaS('Cinema S', 0.65, 0.00, 0.35, 1.00),
  expoRamp('Expo Ramp', 0.87, 0.00, 0.13, 1.00),
  gentleFeather('Gentle Feather', 0.37, 0.00, 0.63, 1.00),
  whipSnap('Whip Snap', 0.90, 0.00, 0.20, 1.00),
  overshoot('Overshoot', 0.34, 1.25, 0.64, 1.00),
  custom('Custom Bézier', 0.42, 0.00, 0.58, 1.00);

  const SpeedCurvePreset(this.label, this.x1, this.y1, this.x2, this.y2);

  final String label;
  final double x1;
  final double y1;
  final double x2;
  final double y2;

  static SpeedCurvePreset fromName(String? name) {
    for (final value in values) {
      if (value.name == name) return value;
    }
    return SpeedCurvePreset.custom;
  }
}

/// Parametric Cubic Bézier curve mapping normalized input/time [0..1] to progress/output.
class SpeedCurve {
  const SpeedCurve({
    required this.x1,
    required this.y1,
    required this.x2,
    required this.y2,
    this.preset = SpeedCurvePreset.custom,
  });

  factory SpeedCurve.fromPreset(SpeedCurvePreset preset) {
    return SpeedCurve(
      x1: preset.x1,
      y1: preset.y1,
      x2: preset.x2,
      y2: preset.y2,
      preset: preset,
    );
  }

  factory SpeedCurve.cubicBezier(double x1, double y1, double x2, double y2) {
    final cx1 = x1.clamp(0.0, 1.0);
    final cy1 = y1.clamp(-0.35, 1.35);
    final cx2 = x2.clamp(0.0, 1.0);
    final cy2 = y2.clamp(-0.35, 1.35);

    var matched = SpeedCurvePreset.custom;
    for (final candidate in SpeedCurvePreset.values) {
      if (candidate == SpeedCurvePreset.custom) continue;
      if ((cx1 - candidate.x1).abs() <= 0.005 &&
          (cy1 - candidate.y1).abs() <= 0.005 &&
          (cx2 - candidate.x2).abs() <= 0.005 &&
          (cy2 - candidate.y2).abs() <= 0.005) {
        matched = candidate;
        break;
      }
    }

    return SpeedCurve(
      x1: cx1,
      y1: cy1,
      x2: cx2,
      y2: cy2,
      preset: matched,
    );
  }

  static const SpeedCurve linear = SpeedCurve(
    x1: 0.00,
    y1: 0.00,
    x2: 1.00,
    y2: 1.00,
    preset: SpeedCurvePreset.linear,
  );

  static const SpeedCurve cinemaS = SpeedCurve(
    x1: 0.65,
    y1: 0.00,
    x2: 0.35,
    y2: 1.00,
    preset: SpeedCurvePreset.cinemaS,
  );

  /// Curated response curves tailored for manual Joy-Con thumbstick control.
  static const List<({String label, SpeedCurve curve})> stickPresets =
      <({String label, SpeedCurve curve})>[
    (
      label: 'Linear',
      curve: SpeedCurve(
        x1: 0.00,
        y1: 0.00,
        x2: 1.00,
        y2: 1.00,
        preset: SpeedCurvePreset.linear,
      ),
    ),
    (
      label: 'Cinema Feather',
      curve: SpeedCurve(x1: 0.55, y1: 0.00, x2: 0.85, y2: 0.55),
    ),
    (
      label: 'Precision Expo',
      curve: SpeedCurve(x1: 0.70, y1: 0.00, x2: 0.90, y2: 0.40),
    ),
    (
      label: 'Ease In-Out',
      curve: SpeedCurve(
        x1: 0.42,
        y1: 0.00,
        x2: 0.58,
        y2: 1.00,
        preset: SpeedCurvePreset.easeInOut,
      ),
    ),
    (
      label: 'Sport Snappy',
      curve: SpeedCurve(x1: 0.15, y1: 0.45, x2: 0.45, y2: 1.00),
    ),
  ];

  final double x1;
  final double y1;
  final double x2;
  final double y2;
  final SpeedCurvePreset preset;

  String get displayName => preset.label;

  String get cssLabel =>
      'cubic-bezier(${x1.toStringAsFixed(2)}, ${y1.toStringAsFixed(2)}, ${x2.toStringAsFixed(2)}, ${y2.toStringAsFixed(2)})';

  bool get isLinearIdentity =>
      (x1 - y1).abs() < 1e-6 && (x2 - y2).abs() < 1e-6;

  double _sampleX(double u) {
    final cx = 3.0 * x1;
    final bx = 3.0 * (x2 - x1) - cx;
    final ax = 1.0 - cx - bx;
    return ((ax * u + bx) * u + cx) * u;
  }

  double _sampleY(double u) {
    final cy = 3.0 * y1;
    final by = 3.0 * (y2 - y1) - cy;
    final ay = 1.0 - cy - by;
    return ((ay * u + by) * u + cy) * u;
  }

  double _sampleDerivativeX(double u) {
    final cx = 3.0 * x1;
    final bx = 3.0 * (x2 - x1) - cx;
    final ax = 1.0 - cx - bx;
    return (3.0 * ax * u + 2.0 * bx) * u + cx;
  }

  double _sampleDerivativeY(double u) {
    final cy = 3.0 * y1;
    final by = 3.0 * (y2 - y1) - cy;
    final ay = 1.0 - cy - by;
    return (3.0 * ay * u + 2.0 * by) * u + cy;
  }

  double _solveParameterU(double x) {
    var u = x;
    for (var i = 0; i < 8; i++) {
      final err = _sampleX(u) - x;
      if (err.abs() < 1e-7) return u;
      final dx = _sampleDerivativeX(u);
      if (dx.abs() < 1e-6) break;
      final nextU = u - err / dx;
      if (nextU < 0.0 || nextU > 1.0) break;
      u = nextU;
    }

    var lo = 0.0;
    var hi = 1.0;
    for (var i = 0; i < 24; i++) {
      final mid = 0.5 * (lo + hi);
      final val = _sampleX(mid);
      if ((val - x).abs() < 1e-7) return mid;
      if (val < x) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return 0.5 * (lo + hi);
  }

  /// Evaluates y(x) for normalized x in [0.0, 1.0].
  double evaluate(double x) {
    if (x <= 0.0) return 0.0;
    if (x >= 1.0) return 1.0;
    if (isLinearIdentity) return x;
    final u = _solveParameterU(x);
    return _sampleY(u);
  }

  /// Instantaneous slope dy/dx at normalized x in [0.0, 1.0], clamped safely.
  double speedAt(double x) {
    final t = x.clamp(0.0, 1.0);
    if (isLinearIdentity) return 1.0;

    final u = _solveParameterU(t);
    final dx = _sampleDerivativeX(u);
    if (dx.abs() >= 1e-4) {
      final dy = _sampleDerivativeY(u);
      final slope = dy / dx;
      if (slope.isFinite) {
        return slope.clamp(-6.0, 6.0);
      }
    }

    const eps = 1e-3;
    final t0 = (t - eps).clamp(0.0, 1.0);
    final t1 = (t + eps).clamp(0.0, 1.0);
    final span = t1 - t0;
    if (span <= 0.0) return 0.0;
    final approx = (evaluate(t1) - evaluate(t0)) / span;
    return approx.isFinite ? approx.clamp(-6.0, 6.0) : 0.0;
  }

  SpeedCurve copyWith({
    double? x1,
    double? y1,
    double? x2,
    double? y2,
  }) {
    return SpeedCurve.cubicBezier(
      x1 ?? this.x1,
      y1 ?? this.y1,
      x2 ?? this.x2,
      y2 ?? this.y2,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'x1': x1,
        'y1': y1,
        'x2': x2,
        'y2': y2,
        'preset': preset.name,
      };

  factory SpeedCurve.fromJson(Map<String, dynamic> json) {
    final x1 = (json['x1'] as num?)?.toDouble();
    final y1 = (json['y1'] as num?)?.toDouble();
    final x2 = (json['x2'] as num?)?.toDouble();
    final y2 = (json['y2'] as num?)?.toDouble();
    if (x1 != null && y1 != null && x2 != null && y2 != null) {
      return SpeedCurve.cubicBezier(x1, y1, x2, y2);
    }
    return SpeedCurve.fromPreset(
      SpeedCurvePreset.fromName(json['preset'] as String?),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is SpeedCurve &&
        (other.x1 - x1).abs() < 1e-5 &&
        (other.y1 - y1).abs() < 1e-5 &&
        (other.x2 - x2).abs() < 1e-5 &&
        (other.y2 - y2).abs() < 1e-5;
  }

  @override
  int get hashCode => Object.hash(
        (x1 * 1000).round(),
        (y1 * 1000).round(),
        (x2 * 1000).round(),
        (y2 * 1000).round(),
      );
}
