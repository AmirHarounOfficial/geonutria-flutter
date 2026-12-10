import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/config/app_themes.dart';
import 'auth_content.dart';

/// Coloured icon square (web `.ga-token` with a `.ga-hue-*`).
class FeatureToken extends StatelessWidget {
  const FeatureToken({super.key, this.feature, this.color, this.icon, this.size = 44})
      : assert(feature != null || (color != null && icon != null));

  final AuthFeature? feature;
  final Color? color;
  final IconData? icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = color ?? feature!.hue;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.34),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [c.withValues(alpha: 0.78), c],
        ),
        boxShadow: [BoxShadow(color: c.withValues(alpha: 0.45), blurRadius: 14, offset: const Offset(0, 7))],
      ),
      child: Icon(icon ?? feature!.icon, color: Colors.white, size: size * 0.5),
    );
  }
}

/// A static, lighter take on the web `FarmScene`: a small field under the sky
/// with the fixed sample chips (crop health "Excellent", soil moisture 45 %,
/// an irrigation countdown from 12:30 that restarts at 20:00) and the
/// highlighted service's sample card. Decorative, not live data.
class FarmScene extends StatelessWidget {
  const FarmScene({super.key, required this.feature});

  final AuthFeature feature;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final spot = feature.spot(context);
    return ExcludeSemantics(
      child: LayoutBuilder(builder: (ctx, c) {
        final small = c.maxWidth < 360;
        return ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(painter: _FieldPainter(dark: dark, leaf: p.leaf, accent: p.accent)),
              Center(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 400),
                  transitionBuilder: (child, a) => ScaleTransition(scale: a, child: FadeTransition(opacity: a, child: child)),
                  child: FeatureToken(key: ValueKey(feature.id), feature: feature, size: small ? 58 : 72),
                ),
              ),
              PositionedDirectional(
                top: 12,
                start: 12,
                child: _Chip(
                  icon: Icons.satellite_alt_outlined,
                  color: authHueSky,
                  title: context.at('health'),
                  value: Text(context.at('excellent')),
                  highlight: feature.id == 'satellite',
                ),
              ),
              PositionedDirectional(
                bottom: 12,
                end: 12,
                child: _Chip(
                  icon: Icons.water_drop_outlined,
                  color: authHueWater,
                  title: context.at('moisture'),
                  value: const Text('45%', textDirection: TextDirection.ltr),
                  highlight: feature.id == 'sensors',
                ),
              ),
              PositionedDirectional(
                bottom: 12,
                start: 12,
                child: _Chip(
                  icon: Icons.timer_outlined,
                  color: authHueLeaf,
                  title: context.at('irrigating'),
                  value: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const _Countdown(),
                      const SizedBox(width: 4),
                      Text(context.at('left'), style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 11)),
                    ],
                  ),
                  highlight: feature.id == 'irrigation',
                ),
              ),
              if (spot != null)
                PositionedDirectional(
                  top: 12,
                  end: 12,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 350),
                    child: _Chip(
                      key: ValueKey(feature.id),
                      icon: feature.icon,
                      color: feature.hue,
                      title: spot[0],
                      value: Text(spot[1]),
                      highlight: true,
                    ),
                  ),
                ),
            ],
          ),
        );
      }),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.value,
    this.highlight = false,
  });

  final IconData icon;
  final Color color;
  final String title;
  final Widget value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      constraints: const BoxConstraints(maxWidth: 170),
      padding: const EdgeInsets.fromLTRB(8, 6, 10, 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: highlight ? color.withValues(alpha: 0.6) : Colors.transparent, width: 1.5),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 12, offset: const Offset(0, 5))],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(8)),
            child: Icon(icon, size: 15, color: Colors.white),
          ),
          const SizedBox(width: 7),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                DefaultTextStyle.merge(
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  child: value,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Ticks on its own (web `Countdown`): 12:30, back to 20:00 at the end.
class _Countdown extends StatefulWidget {
  const _Countdown();

  @override
  State<_Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<_Countdown> {
  int _left = 12 * 60 + 30;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _left = _left > 1 ? _left - 1 : 20 * 60);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mm = (_left ~/ 60).toString().padLeft(2, '0');
    final ss = (_left % 60).toString().padLeft(2, '0');
    return Text('$mm:$ss', textDirection: TextDirection.ltr);
  }
}

class _FieldPainter extends CustomPainter {
  _FieldPainter({required this.dark, required this.leaf, required this.accent});

  final bool dark;
  final Color leaf;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final sky = Rect.fromLTWH(0, 0, w, h);
    canvas.drawRect(
      sky,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: dark
              ? const [Color(0xFF0F1A2E), Color(0xFF1B2B45)]
              : const [Color(0xFFD9ECF7), Color(0xFFF4EFE3)],
        ).createShader(sky),
    );
    // Sun / moon.
    canvas.drawCircle(
      Offset(w * 0.82, h * 0.2),
      math.min(w, h) * 0.07,
      Paint()..color = (dark ? const Color(0xFFE8E2C8) : accent).withValues(alpha: dark ? 0.7 : 0.55),
    );
    // Hills.
    final hill = Path()
      ..moveTo(0, h * 0.62)
      ..quadraticBezierTo(w * 0.25, h * 0.48, w * 0.5, h * 0.58)
      ..quadraticBezierTo(w * 0.75, h * 0.68, w, h * 0.55)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(hill, Paint()..color = leaf.withValues(alpha: dark ? 0.35 : 0.45));
    // Field (a tilted plot) with crop rows.
    final field = Path()
      ..moveTo(w * 0.08, h * 0.82)
      ..lineTo(w * 0.5, h * 0.6)
      ..lineTo(w * 0.92, h * 0.82)
      ..lineTo(w * 0.5, h * 1.04)
      ..close();
    canvas.drawPath(field, Paint()..color = leaf.withValues(alpha: dark ? 0.55 : 0.75));
    final row = Paint()
      ..color = Colors.white.withValues(alpha: dark ? 0.12 : 0.22)
      ..strokeWidth = 2;
    for (var i = 1; i < 8; i++) {
      final t = i / 8;
      final a = Offset(w * (0.08 + 0.42 * t), h * (0.82 - 0.22 * t));
      final b = Offset(w * (0.5 + 0.42 * t), h * (1.04 - 0.22 * t));
      canvas.drawLine(a, b, row);
    }
  }

  @override
  bool shouldRepaint(covariant _FieldPainter old) =>
      old.dark != dark || old.leaf != leaf || old.accent != accent;
}
