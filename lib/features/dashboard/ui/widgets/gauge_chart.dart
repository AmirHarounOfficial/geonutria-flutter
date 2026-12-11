import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/sensor_defs.dart';

const _red = Color(0xFFEF4444);
const _yellow = Color(0xFFEAB308);
const _green = Color(0xFF10B981);

class _Zone {
  const _Zone(this.from, this.to, this.color);
  final double from;
  final double to;
  final Color color;
}

/// Port of web `components/ui/GaugeChart.js`: a 180° gauge with colour zones
/// normalised to the sensor maximum, tick labels at the zone boundaries (at
/// least 18° apart), and a needle animated with easeOutCubic over 1000 ms.
class GaugeChart extends StatefulWidget {
  const GaugeChart({super.key, required this.value, required this.unit, required this.sensor});

  /// Current reading; null shows `--`.
  final double? value;
  final String unit;
  final SensorDef sensor;

  @override
  State<GaugeChart> createState() => _GaugeChartState();
}

class _GaugeChartState extends State<GaugeChart> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000));
  double _from = 0;
  double _to = 0;

  double get _target {
    final v = widget.value;
    if (v == null || v.isNaN) return 0;
    return (v / widget.sensor.gaugeMax).clamp(0.0, 1.0);
  }

  double get _current => _from + (_to - _from) * Curves.easeOutCubic.transform(_ctrl.value);

  @override
  void initState() {
    super.initState();
    _to = _target;
    _ctrl.forward();
  }

  @override
  void didUpdateWidget(covariant GaugeChart old) {
    super.didUpdateWidget(old);
    final t = _target;
    if (t != _to) {
      _from = _current;
      _to = t;
      _ctrl.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return AspectRatio(
      aspectRatio: _GaugePainter.svgW / (_GaugePainter.svgH + 28),
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, _) => CustomPaint(
          painter: _GaugePainter(
            norm: _current,
            value: widget.value,
            unit: widget.unit,
            sensor: widget.sensor,
            dark: dark,
          ),
        ),
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter({required this.norm, required this.value, required this.unit, required this.sensor, required this.dark});

  final double norm;
  final double? value;
  final String unit;
  final SensorDef sensor;
  final bool dark;

  static const double svgW = 140;
  static const double svgH = 140 * 0.68;
  static const double strokeWidth = 14;
  static const double labelPad = 14;
  static const double cx = svgW / 2;
  static const double cy = svgH - 8;
  static const double r = (svgW - 2 * labelPad - strokeWidth) / 2;
  static const double arcStart = -180;
  static const double arcSpan = 180;

  List<_Zone> get _zones {
    final r = sensor.ranges;
    switch (sensor.logic) {
      case ColorLogic.linearLowToHigh:
        final m = r['green']!;
        return [
          _Zone(0, r['red']! / m, _red),
          _Zone(r['red']! / m, r['yellow']! / m, _yellow),
          _Zone(r['yellow']! / m, 1, _green),
        ];
      case ColorLogic.linearHighToLow:
        final m = r['red']!;
        return [
          _Zone(0, r['green']! / m, _green),
          _Zone(r['green']! / m, r['yellow']! / m, _yellow),
          _Zone(r['yellow']! / m, 1, _red),
        ];
      case ColorLogic.bellCurve:
        final m = r['redHigh']!;
        return [
          _Zone(0, r['redLow']! / m, _red),
          _Zone(r['redLow']! / m, r['yellowLow']! / m, _yellow),
          _Zone(r['yellowLow']! / m, r['green']! / m, _green),
          _Zone(r['green']! / m, r['yellowHigh']! / m, _yellow),
          _Zone(r['yellowHigh']! / m, 1, _red),
        ];
    }
  }

  List<double> get _boundaries {
    final r = sensor.ranges;
    return switch (sensor.logic) {
      ColorLogic.linearLowToHigh => [r['red']!, r['yellow']!],
      ColorLogic.linearHighToLow => [r['green']!, r['yellow']!],
      ColorLogic.bellCurve => [r['redLow']!, r['yellowLow']!, r['green']!, r['yellowHigh']!],
    };
  }

  static Offset _polar(double radius, double deg) {
    final a = deg * math.pi / 180;
    return Offset(cx + radius * math.cos(a), cy + radius * math.sin(a));
  }

  static Color _colorAt(double n, List<_Zone> zones) {
    for (final z in zones) {
      if (n <= z.to + 0.001) return z.color;
    }
    return zones.last.color;
  }

  /// Darker shade for the value text on light cards (web `shade`).
  static Color _shade(Color c, [double f = 0.4]) => Color.fromARGB(
    255,
    ((c.r * 255) * (1 - f)).round(),
    ((c.g * 255) * (1 - f)).round(),
    ((c.b * 255) * (1 - f)).round(),
  );

  static String _fmtTick(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

  void _arc(Canvas canvas, double startDeg, double endDeg, Paint paint) {
    final rect = Rect.fromCircle(center: const Offset(cx, cy), radius: r);
    canvas.drawArc(rect, startDeg * math.pi / 180, (endDeg - startDeg) * math.pi / 180, false, paint);
  }

  void _text(Canvas canvas, String s, Offset at, TextStyle style, {String anchor = 'middle', bool center = true}) {
    final tp = TextPainter(text: TextSpan(text: s, style: style), textDirection: TextDirection.ltr)..layout();
    var dx = at.dx;
    if (anchor == 'middle') dx -= tp.width / 2;
    if (anchor == 'end') dx -= tp.width;
    final dy = center ? at.dy - tp.height / 2 : at.dy;
    tp.paint(canvas, Offset(dx, dy));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / svgW;
    canvas.save();
    canvas.scale(scale);

    final zones = _zones;
    final trackColor = dark ? const Color(0x0FFFFFFF) : const Color(0x0F1B263B);
    final labelColor = dark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final tickLineColor = dark ? const Color(0x990F172A) : const Color(0xCCFFFFFF);
    final pivotFill = dark ? const Color(0xFF0F172A) : Colors.white;

    // Background track.
    _arc(
      canvas,
      arcStart,
      0,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth + 4
        ..strokeCap = StrokeCap.round
        ..color = trackColor,
    );

    // Colour zones.
    for (final z in zones) {
      final s = arcStart + z.from * arcSpan;
      final e = arcStart + z.to * arcSpan;
      if ((e - s).abs() < 0.5) continue;
      _arc(
        canvas,
        s,
        e,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..color = z.color.withValues(alpha: 0.85),
      );
    }

    // Rounded caps.
    canvas.drawCircle(_polar(r, arcStart), strokeWidth / 2, Paint()..color = zones.first.color.withValues(alpha: 0.85));
    canvas.drawCircle(_polar(r, 0), strokeWidth / 2, Paint()..color = zones.last.color.withValues(alpha: 0.85));

    // Tick marks at zone boundaries.
    final tickPaint = Paint()
      ..color = tickLineColor
      ..strokeWidth = 2;
    for (final z in zones.skip(1)) {
      final a = arcStart + z.from * arcSpan;
      canvas.drawLine(_polar(r - strokeWidth / 2 - 2, a), _polar(r + strokeWidth / 2 + 2, a), tickPaint);
    }

    // Tick labels (min 18° apart; first and last always kept).
    final max = sensor.gaugeMax;
    final all = [0.0, ..._boundaries, max];
    final ticks = <double>[all.first];
    var lastAngle = arcStart + (all.first / max) * arcSpan;
    for (var i = 1; i < all.length - 1; i++) {
      final a = arcStart + (all[i] / max) * arcSpan;
      if (a - lastAngle >= 18) {
        ticks.add(all[i]);
        lastAngle = a;
      }
    }
    ticks.add(all.last);
    final labelRadius = r + strokeWidth / 2 + 8;
    final tickStyle = TextStyle(fontSize: 8, fontWeight: FontWeight.w600, color: labelColor);
    for (final v in ticks) {
      final a = arcStart + (max > 0 ? v / max : 0) * arcSpan;
      final anchor = a < -140 ? 'start' : (a > -40 ? 'end' : 'middle');
      _text(canvas, _fmtTick(v), _polar(labelRadius, a), tickStyle, anchor: anchor);
    }

    // Needle.
    final needleAngle = arcStart + norm * arcSpan;
    final needleColor = _colorAt(norm, zones);
    final tip = _polar(r - 4, needleAngle);
    final bl = _polar(5, needleAngle + 90);
    final br = _polar(5, needleAngle - 90);
    final needle = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(bl.dx, bl.dy)
      ..lineTo(br.dx, br.dy)
      ..close();
    canvas.drawShadow(needle, needleColor.withValues(alpha: 0.4), 2, false);
    canvas.drawPath(needle, Paint()..color = needleColor);

    // Pivot.
    canvas.drawCircle(const Offset(cx, cy), 7, Paint()..color = needleColor);
    canvas.drawCircle(
      const Offset(cx, cy),
      7,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = pivotFill,
    );
    canvas.drawCircle(const Offset(cx, cy), 2.5, Paint()..color = pivotFill);

    // Value + unit.
    final v = value;
    final display = v != null && !v.isNaN ? v.toStringAsFixed(2) : '--';
    final span = TextSpan(
      children: [
        TextSpan(
          text: display,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
            color: dark ? needleColor : _shade(needleColor),
          ),
        ),
        if (unit.isNotEmpty)
          TextSpan(
            text: ' $unit',
            style: TextStyle(fontSize: 9, fontWeight: FontWeight.w600, color: labelColor),
          ),
      ],
    );
    final tp = TextPainter(text: span, textDirection: TextDirection.ltr)..layout();
    tp.paint(canvas, Offset(cx - tp.width / 2, cy + 18));

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GaugePainter old) =>
      old.norm != norm || old.value != value || old.unit != unit || old.dark != dark || old.sensor != sensor;
}
