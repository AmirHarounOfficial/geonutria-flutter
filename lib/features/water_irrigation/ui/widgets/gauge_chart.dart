import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/config/app_colors.dart';

/// Port of the web `components/ui/GaugeChart.js` for the `linearHighToLow`
/// logic used by the irrigation screen: a 180° arc with green / yellow / red
/// zones (0..green, green..yellow, yellow..red), tick labels, an animated
/// needle and the value (2 decimals) plus unit underneath.
class GaugeChart extends StatelessWidget {
  const GaugeChart({
    super.key,
    required this.value,
    required this.unit,
    required this.green,
    required this.yellow,
    required this.red,
    this.size = 170,
  });

  final double? value;
  final String unit;
  final double green;
  final double yellow;
  final double red;
  final double size;

  double get _target {
    final v = value;
    if (v == null || v.isNaN) return 0;
    return (v / red).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final h = size * 0.68;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: _target),
      duration: const Duration(milliseconds: 1000),
      curve: Curves.easeOutCubic,
      builder: (context, norm, _) => SizedBox(
        width: size,
        height: h + 28,
        child: CustomPaint(
          painter: _GaugePainter(
            norm: norm,
            value: value,
            unit: unit,
            green: green,
            yellow: yellow,
            red: red,
            dark: dark,
            ink: scheme.onSurface,
            muted: scheme.onSurfaceVariant,
            surface: scheme.surface,
            size: size,
            textDirection: Directionality.of(context),
          ),
        ),
      ),
    );
  }
}

class _Zone {
  const _Zone(this.from, this.to, this.color);
  final double from;
  final double to;
  final Color color;
}

class _GaugePainter extends CustomPainter {
  _GaugePainter({
    required this.norm,
    required this.value,
    required this.unit,
    required this.green,
    required this.yellow,
    required this.red,
    required this.dark,
    required this.ink,
    required this.muted,
    required this.surface,
    required this.size,
    required this.textDirection,
  });

  final double norm;
  final double? value;
  final String unit;
  final double green, yellow, red;
  final bool dark;
  final Color ink, muted, surface;
  final double size;
  final TextDirection textDirection;

  static const double _arcStart = -180;
  static const double _arcSpan = 180;
  static const double _rad = math.pi / 180;

  List<_Zone> get _zones => [
        _Zone(0, green / red, AppColors.success),
        _Zone(green / red, yellow / red, AppColors.warning),
        _Zone(yellow / red, 1, AppColors.danger),
      ];

  Offset _polar(Offset c, double r, double deg) =>
      Offset(c.dx + r * math.cos(deg * _rad), c.dy + r * math.sin(deg * _rad));

  Color _colorAt(double n) {
    for (final z in _zones) {
      if (n <= z.to + 0.001) return z.color;
    }
    return _zones.last.color;
  }

  /// Darker shade of a zone colour for the value on light cards (web `shade`).
  Color _shade(Color c, [double f = 0.4]) => Color.fromARGB(
        255,
        ((c.r * 255) * (1 - f)).round(),
        ((c.g * 255) * (1 - f)).round(),
        ((c.b * 255) * (1 - f)).round(),
      );

  String _fmtTick(double v) => v == v.truncateToDouble() ? '${v.toInt()}' : v.toStringAsFixed(1);

  @override
  void paint(Canvas canvas, Size s) {
    const stroke = 14.0;
    const labelPad = 14.0;
    final svgH = size * 0.68;
    final c = Offset(size / 2, svgH - 8);
    final r = (size - 2 * labelPad - stroke) / 2;
    final rect = Rect.fromCircle(center: c, radius: r);

    // Track
    canvas.drawArc(
      rect,
      _arcStart * _rad,
      _arcSpan * _rad,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke + 4
        ..strokeCap = StrokeCap.round
        ..color = ink.withValues(alpha: 0.06),
    );

    // Zones
    final zones = _zones;
    for (final z in zones) {
      final sweep = (z.to - z.from) * _arcSpan;
      if (sweep.abs() < 0.5) continue;
      canvas.drawArc(
        rect,
        (_arcStart + z.from * _arcSpan) * _rad,
        sweep * _rad,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..color = z.color.withValues(alpha: 0.85),
      );
    }
    // Rounded caps
    canvas.drawCircle(_polar(c, r, _arcStart), stroke / 2, Paint()..color = zones.first.color.withValues(alpha: 0.85));
    canvas.drawCircle(_polar(c, r, 0), stroke / 2, Paint()..color = zones.last.color.withValues(alpha: 0.85));

    // Tick marks at zone boundaries
    final tickPaint = Paint()
      ..strokeWidth = 2
      ..color = surface.withValues(alpha: dark ? 0.6 : 0.8);
    for (final z in zones.skip(1)) {
      final a = _arcStart + z.from * _arcSpan;
      canvas.drawLine(_polar(c, r - stroke / 2 - 2, a), _polar(c, r + stroke / 2 + 2, a), tickPaint);
    }

    // Tick labels (min 18° apart)
    final all = [0.0, green, yellow, red];
    final ticks = <double>[all.first];
    var last = _arcStart;
    for (var i = 1; i < all.length - 1; i++) {
      final a = _arcStart + (all[i] / red) * _arcSpan;
      if (a - last >= 18) {
        ticks.add(all[i]);
        last = a;
      }
    }
    ticks.add(all.last);
    final labelR = r + stroke / 2 + 8;
    final tickColor = muted;
    for (final v in ticks) {
      final a = _arcStart + (red > 0 ? v / red : 0) * _arcSpan;
      final p = _polar(c, labelR, a);
      final tp = TextPainter(
        text: TextSpan(text: _fmtTick(v), style: TextStyle(fontSize: 8, fontWeight: FontWeight.w600, color: tickColor)),
        textDirection: TextDirection.ltr,
      )..layout();
      double dx;
      if (a < -140) {
        dx = p.dx;
      } else if (a > -40) {
        dx = p.dx - tp.width;
      } else {
        dx = p.dx - tp.width / 2;
      }
      tp.paint(canvas, Offset(dx, p.dy - tp.height / 2));
    }

    // Needle
    final needleColor = _colorAt(norm);
    final angle = _arcStart + norm * _arcSpan;
    final tip = _polar(c, r - 4, angle);
    final bl = _polar(c, 5, angle + 90);
    final br = _polar(c, 5, angle - 90);
    final path = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(bl.dx, bl.dy)
      ..lineTo(br.dx, br.dy)
      ..close();
    canvas.drawPath(path, Paint()..color = needleColor);
    final pivotBg = surface;
    canvas.drawCircle(c, 7, Paint()..color = needleColor);
    canvas.drawCircle(
      c,
      7,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = pivotBg,
    );
    canvas.drawCircle(c, 2.5, Paint()..color = pivotBg);

    // Value + unit
    final display = value != null ? value!.toStringAsFixed(2) : '--';
    final vp = TextPainter(
      text: TextSpan(children: [
        TextSpan(
          text: display,
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: dark ? needleColor : _shade(needleColor)),
        ),
        if (unit.isNotEmpty)
          TextSpan(text: ' $unit', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w600, color: tickColor)),
      ]),
      textDirection: TextDirection.ltr,
    )..layout();
    vp.paint(canvas, Offset(c.dx - vp.width / 2, c.dy + 18));
  }

  @override
  bool shouldRepaint(covariant _GaugePainter old) =>
      old.norm != norm || old.value != value || old.dark != dark || old.unit != unit;
}
