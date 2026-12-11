import 'package:flutter/material.dart';

import '../../data/pesticide_models.dart';

/// Colours of the web type cards (orange insecticide, purple fungicide,
/// green herbicide) and their selected gradients.
class PesticideTypeStyle {
  const PesticideTypeStyle(this.color, this.gradient);
  final Color color;
  final List<Color> gradient;

  static PesticideTypeStyle of(String id) => switch (id) {
        insecticideId => const PesticideTypeStyle(Colors.orange, [Colors.orange, Colors.red]),
        fungicideId => const PesticideTypeStyle(Colors.purple, [Colors.purpleAccent, Colors.deepPurple]),
        _ => const PesticideTypeStyle(Colors.green, [Colors.lightGreen, Colors.teal]),
      };
}

/// The custom SVG icons of the web `PESTICIDE_TYPES`, drawn on a 64×64 grid.
class PesticideTypeIcon extends StatelessWidget {
  const PesticideTypeIcon({super.key, required this.typeId, required this.color, this.size = 36});

  final String typeId;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) =>
      SizedBox(width: size, height: size, child: CustomPaint(painter: _TypePainter(typeId, color)));
}

class _TypePainter extends CustomPainter {
  _TypePainter(this.typeId, this.color);
  final String typeId;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 64, size.height / 64);
    Paint fill(Color c, [double o = 1]) => Paint()..color = c.withValues(alpha: o);
    Paint line(Color c, double w, [double o = 1]) => Paint()
      ..color = c.withValues(alpha: o)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round;

    switch (typeId) {
      case insecticideId:
        canvas.drawOval(Rect.fromCenter(center: const Offset(32, 36), width: 24, height: 32), fill(color, 0.9));
        canvas.drawOval(Rect.fromCenter(center: const Offset(32, 24), width: 16, height: 14), fill(color));
        canvas.drawLine(const Offset(28, 18), const Offset(18, 8), line(color, 2.5));
        canvas.drawLine(const Offset(36, 18), const Offset(46, 8), line(color, 2.5));
        canvas.drawCircle(const Offset(18, 8), 2.5, fill(color));
        canvas.drawCircle(const Offset(46, 8), 2.5, fill(color));
        canvas.drawLine(const Offset(22, 30), const Offset(10, 24), line(Colors.white, 1.5, 0.5));
        canvas.drawLine(const Offset(42, 30), const Offset(54, 24), line(Colors.white, 1.5, 0.5));
        for (final l in const [
          [21.0, 36.0, 8.0, 32.0],
          [21.0, 42.0, 8.0, 42.0],
          [43.0, 36.0, 56.0, 32.0],
          [43.0, 42.0, 56.0, 42.0],
        ]) {
          canvas.drawLine(Offset(l[0], l[1]), Offset(l[2], l[3]), line(color, 2));
        }
        canvas.drawCircle(const Offset(28, 23), 2, fill(Colors.white));
        canvas.drawCircle(const Offset(36, 23), 2, fill(Colors.white));
        canvas.drawCircle(const Offset(28.7, 23.5), 1, fill(Colors.black87));
        canvas.drawCircle(const Offset(36.7, 23.5), 1, fill(Colors.black87));
      case fungicideId:
        canvas.drawOval(Rect.fromCenter(center: const Offset(32, 28), width: 40, height: 28), fill(color, 0.9));
        canvas.drawCircle(const Offset(24, 24), 3, fill(Colors.white, 0.5));
        canvas.drawCircle(const Offset(36, 20), 2.5, fill(Colors.white, 0.5));
        canvas.drawCircle(const Offset(42, 28), 2, fill(Colors.white, 0.4));
        canvas.drawCircle(const Offset(22, 30), 1.5, fill(Colors.white, 0.3));
        canvas.drawRRect(RRect.fromLTRBR(26, 40, 38, 54, const Radius.circular(6)), fill(color, 0.7));
        canvas.drawPath(
          Path()
            ..moveTo(14, 38)
            ..quadraticBezierTo(20, 42, 32, 42)
            ..quadraticBezierTo(44, 42, 50, 38),
          line(color, 2, 0.4),
        );
        canvas.drawCircle(const Offset(12, 18), 2, fill(color, 0.4));
        canvas.drawCircle(const Offset(52, 22), 1.5, fill(color, 0.3));
        canvas.drawCircle(const Offset(8, 28), 1.5, fill(color, 0.25));
      default:
        Path blade(double x0, double c1x, double c1y, double x1, double y1, double c2x, double c2y, double x2, double y2) => Path()
          ..moveTo(x0, 52)
          ..quadraticBezierTo(c1x, c1y, x1, y1)
          ..quadraticBezierTo(c2x, c2y, x2, y2);
        canvas.drawPath(blade(20, 16, 36, 22, 24, 26, 14, 24, 8), line(color, 3, 0.8));
        canvas.drawPath(blade(32, 30, 34, 32, 20, 33, 10, 32, 4), line(color, 3));
        canvas.drawPath(blade(44, 48, 36, 42, 24, 38, 14, 40, 8), line(color, 3, 0.8));
        canvas.drawPath(Path()..moveTo(24, 30)..quadraticBezierTo(18, 26, 14, 28), line(color, 2.5, 0.6));
        canvas.drawPath(Path()..moveTo(40, 30)..quadraticBezierTo(46, 26, 50, 28), line(color, 2.5, 0.6));
        canvas.drawLine(const Offset(8, 52), const Offset(56, 52), line(color, 3, 0.5));
        canvas.drawLine(const Offset(10, 10), const Offset(22, 22), line(Colors.red, 3.5));
        canvas.drawLine(const Offset(22, 10), const Offset(10, 22), line(Colors.red, 3.5));
    }
  }

  @override
  bool shouldRepaint(covariant _TypePainter old) => old.typeId != typeId || old.color != color;
}
