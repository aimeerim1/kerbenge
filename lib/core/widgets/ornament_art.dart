import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Mountains and medals drawn as Kyrgyz ornament instead of pictures of real
/// mountains: a peak is a shyrdak shape filled with ram's horns (кочкор
/// мүйүз), its snow is a band of "teeth" (тиш), and medals carry the tündük,
/// horns or an ornamental peak. Everything is code: no image files.

Paint _line(Color c, double w) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

/// One ram's horn pair, centred on [o], [w] wide.
void addHorns(Path path, Offset o, double w) {
  final s = w / 44;
  Offset p(double x, double y) => Offset(o.dx + (x - 22) * s, o.dy + (y - 12) * s);
  void c(double a, double b, double cc, double d, double x, double y) {
    final o1 = p(a, b), o2 = p(cc, d), o3 = p(x, y);
    path.cubicTo(o1.dx, o1.dy, o2.dx, o2.dy, o3.dx, o3.dy);
  }

  var m = p(22, 22);
  path.moveTo(m.dx, m.dy);
  m = p(22, 12);
  path.lineTo(m.dx, m.dy);
  c(22, 5, 15, 2, 10, 5);
  c(6, 8, 8, 13, 12, 12);
  c(14, 11, 13, 8, 11, 9);
  m = p(22, 12);
  path.moveTo(m.dx, m.dy);
  c(22, 5, 29, 2, 34, 5);
  c(38, 8, 36, 13, 32, 12);
  c(30, 11, 31, 8, 33, 9);
}

/// The outline of an ornamental range: a main peak and two shoulders, with
/// horn curls where the slopes meet the ground.
Path mountainPath(Size size) {
  final w = size.width, h = size.height;
  return Path()
    ..moveTo(0, h)
    ..lineTo(0, h * 0.62)
    ..lineTo(w * 0.2, h * 0.38)
    ..lineTo(w * 0.31, h * 0.5)
    ..lineTo(w * 0.52, h * 0.1)
    ..lineTo(w * 0.68, h * 0.36)
    ..lineTo(w * 0.8, h * 0.27)
    ..lineTo(w, h * 0.55)
    ..lineTo(w, h)
    ..close();
}

class _MountainPainter extends CustomPainter {
  _MountainPainter({required this.sun, required this.dense, required this.glow});
  final bool sun;
  final bool dense;
  final double glow;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    if (sun) {
      final c = Offset(w * 0.76, h * 0.22);
      final r = h * 0.15;
      canvas.drawCircle(
          c,
          r * 1.6,
          Paint()
            ..color = AppColors.peach.withValues(alpha: 0.12 * glow)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18));
      canvas.drawCircle(c, r, Paint()..color = AppColors.peach);
      // The sun is a tündük: the yurt crown seen from inside.
      final crown = Path();
      for (final dy in [-0.45, 0.0, 0.45]) {
        crown
          ..moveTo(c.dx - r * 0.85, c.dy + r * dy)
          ..quadraticBezierTo(c.dx, c.dy + r * (dy - 0.3), c.dx + r * 0.85, c.dy + r * dy);
        crown
          ..moveTo(c.dx + r * dy, c.dy - r * 0.85)
          ..quadraticBezierTo(c.dx + r * (dy - 0.3), c.dy, c.dx + r * dy, c.dy + r * 0.85);
      }
      canvas.drawPath(crown, _line(AppColors.ochre.withValues(alpha: 0.8), r * 0.08));
    }

    final body = mountainPath(size);
    canvas.drawPath(
      body,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFB2412C), Color(0xFF6E1F2A), Color(0xFF2B1530)],
          stops: [0, 0.55, 1],
        ).createShader(Offset.zero & size),
    );

    // Shyrdak filling: rows of horns, offset like felt appliqué.
    canvas.save();
    canvas.clipPath(body);
    final step = dense ? w / 9 : w / 6;
    final horns = Path();
    var row = 0;
    for (var y = h * 0.2; y < h + step; y += step * 0.62, row++) {
      for (var x = (row.isOdd ? step / 2 : 0.0); x < w + step; x += step) {
        addHorns(horns, Offset(x, y), step * 0.8);
      }
    }
    canvas.drawPath(
        horns, _line(AppColors.ochre.withValues(alpha: 0.32), step * 0.05));

    // Snow: a band of "teeth" under each summit.
    final snow = Path()
      ..moveTo(w * 0.52, h * 0.1)
      ..lineTo(w * 0.62, h * 0.26);
    const teeth = 5;
    for (var i = 0; i <= teeth; i++) {
      final x = w * 0.62 - (w * 0.2) * i / teeth;
      snow.lineTo(x, h * (i.isEven ? 0.26 : 0.31));
    }
    snow
      ..lineTo(w * 0.42, h * 0.26)
      ..close();
    canvas.drawPath(snow, Paint()..color = AppColors.cream.withValues(alpha: 0.92));
    final small = Path()
      ..moveTo(w * 0.2, h * 0.38)
      ..lineTo(w * 0.25, h * 0.44)
      ..lineTo(w * 0.22, h * 0.47)
      ..lineTo(w * 0.2, h * 0.44)
      ..lineTo(w * 0.17, h * 0.47)
      ..lineTo(w * 0.15, h * 0.44)
      ..close();
    canvas.drawPath(small, Paint()..color = AppColors.cream.withValues(alpha: 0.8));
    canvas.restore();

    canvas.drawPath(body, _line(AppColors.ochre, math.max(1.5, w / 160)));
    // Curls at the feet of the slopes.
    final feet = Path();
    addHorns(feet, Offset(w * 0.31, h * 0.53), w * 0.1);
    addHorns(feet, Offset(w * 0.68, h * 0.39), w * 0.1);
    canvas.drawPath(feet, _line(AppColors.ochre, math.max(1.2, w / 200)));
  }

  @override
  bool shouldRepaint(_MountainPainter old) =>
      old.sun != sun || old.dense != dense || old.glow != glow;
}

/// An ornamental mountain with a tündük sun.
class OrnamentMountain extends StatelessWidget {
  const OrnamentMountain(
      {super.key, this.sun = true, this.dense = false, this.glow = 1});
  final bool sun;
  final bool dense;
  final double glow;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: CustomPaint(
            painter: _MountainPainter(sun: sun, dense: dense, glow: glow),
            child: const SizedBox.expand()),
      );
}

/// A faint shyrdak pattern for card backgrounds (instead of contour lines).
class _PatternPainter extends CustomPainter {
  _PatternPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const step = 56.0;
    final path = Path();
    var row = 0;
    for (var y = 10.0; y < size.height + step; y += step * 0.7, row++) {
      for (var x = row.isOdd ? step / 2 : 0.0; x < size.width + step; x += step) {
        addHorns(path, Offset(x, y), step * 0.7);
      }
    }
    canvas.drawPath(path, _line(color, 1.2));
  }

  @override
  bool shouldRepaint(_PatternPainter old) => old.color != color;
}

class ShyrdakPattern extends StatelessWidget {
  const ShyrdakPattern({super.key, this.color = const Color(0x1FFFE2B8)});
  final Color color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: CustomPaint(
            painter: _PatternPainter(color), child: const SizedBox.expand()),
      );
}

enum MedalShape { rosette, shield, hexagon, octagon, star }

enum MedalGlyph { tunduk, horns, peak, compass, number }

enum MedalMetal { bronze, silver, gold, violet, jade, teal }

List<Color> _metal(MedalMetal m) => switch (m) {
      MedalMetal.bronze => const [Color(0xFFF2B27A), Color(0xFFB2612C), Color(0xFF6B3214)],
      MedalMetal.silver => const [Color(0xFFF1F1F6), Color(0xFF9A9CB4), Color(0xFF4E5068)],
      MedalMetal.gold => const [Color(0xFFFFE9A6), Color(0xFFD9A441), Color(0xFF7A5414)],
      MedalMetal.violet => const [Color(0xFFD8D2FF), Color(0xFF8F86CF), Color(0xFF3F3880)],
      MedalMetal.jade => const [Color(0xFFBFF0D0), Color(0xFF3FAE74), Color(0xFF175236)],
      MedalMetal.teal => const [Color(0xFFBDEFF2), Color(0xFF3AA0AB), Color(0xFF134F57)],
    };

Path _shape(MedalShape shape, Size size) {
  final c = size.center(Offset.zero);
  final r = size.shortestSide / 2;
  Path poly(int n, double rot, [double inner = 1]) {
    final p = Path();
    final count = inner == 1 ? n : n * 2;
    for (var i = 0; i < count; i++) {
      final rr = inner == 1 || i.isEven ? r : r * inner;
      final a = rot + i * 2 * math.pi / count;
      final o = c + Offset(math.cos(a) * rr, math.sin(a) * rr);
      i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
    }
    return p..close();
  }

  switch (shape) {
    case MedalShape.hexagon:
      return poly(6, -math.pi / 2);
    case MedalShape.octagon:
      return poly(8, math.pi / 8);
    case MedalShape.star:
      // The eight-pointed star of Central Asian ornament.
      return poly(8, -math.pi / 2, 0.78);
    case MedalShape.rosette:
      final p = Path();
      const lobes = 14;
      for (var i = 0; i <= lobes * 8; i++) {
        final a = i * 2 * math.pi / (lobes * 8);
        final rr = r * (0.9 + 0.1 * math.cos(a * lobes));
        final o = c + Offset(math.cos(a) * rr, math.sin(a) * rr);
        i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
      }
      return p..close();
    case MedalShape.shield:
      final w = size.width, h = size.height;
      return Path()
        ..moveTo(w * 0.5, h * 0.02)
        ..quadraticBezierTo(w * 0.72, h * 0.14, w * 0.95, h * 0.14)
        ..lineTo(w * 0.93, h * 0.5)
        ..quadraticBezierTo(w * 0.88, h * 0.82, w * 0.5, h * 0.98)
        ..quadraticBezierTo(w * 0.12, h * 0.82, w * 0.07, h * 0.5)
        ..lineTo(w * 0.05, h * 0.14)
        ..quadraticBezierTo(w * 0.28, h * 0.14, w * 0.5, h * 0.02)
        ..close();
  }
}

class _MedalPainter extends CustomPainter {
  _MedalPainter(this.shape, this.glyph, this.metal, this.locked, this.label);
  final MedalShape shape;
  final MedalGlyph glyph;
  final MedalMetal metal;
  final bool locked;
  final String? label;

  @override
  void paint(Canvas canvas, Size size) {
    final colors = locked
        ? const [Color(0xFF6A6A6A), Color(0xFF3E3E3E), Color(0xFF242424)]
        : _metal(metal);
    final outer = _shape(shape, size);
    canvas.drawShadow(outer, Colors.black, 4, true);
    canvas.drawPath(
      outer,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.3, -0.4),
          radius: 1.1,
          colors: colors,
        ).createShader(Offset.zero & size),
    );
    // Inner field, a step smaller: like a felt medallion sewn on felt.
    canvas.save();
    // Scale 0.74 about the centre (column-major 4x4 matrix).
    final field = outer.transform(Float64List.fromList([
      0.74, 0, 0, 0, //
      0, 0.74, 0, 0, //
      0, 0, 1, 0, //
      size.width * 0.13, size.height * 0.13, 0, 1,
    ]));
    canvas.drawPath(
        field,
        Paint()
          ..color = (locked ? const Color(0xFF2E2E2E) : colors[2])
              .withValues(alpha: 0.85));
    canvas.drawPath(field,
        _line(locked ? const Color(0xFF777777) : colors[0], size.width * 0.025));
    canvas.restore();
    canvas.drawPath(outer,
        _line(Colors.white.withValues(alpha: locked ? 0.15 : 0.45), size.width * 0.02));

    final c = size.center(Offset.zero);
    final g = size.width * 0.34;
    final ink = locked ? const Color(0xFF8A8A8A) : colors[0];
    switch (glyph) {
      case MedalGlyph.tunduk:
        canvas.drawCircle(c, g * 0.8, _line(ink, size.width * 0.035));
        final p = Path();
        for (final d in [-0.4, 0.0, 0.4]) {
          p
            ..moveTo(c.dx - g * 0.75, c.dy + g * d)
            ..quadraticBezierTo(c.dx, c.dy + g * (d - 0.3), c.dx + g * 0.75, c.dy + g * d)
            ..moveTo(c.dx + g * d, c.dy - g * 0.75)
            ..quadraticBezierTo(c.dx + g * (d - 0.3), c.dy, c.dx + g * d, c.dy + g * 0.75);
        }
        canvas.drawPath(p, _line(ink, size.width * 0.028));
      case MedalGlyph.horns:
        final p = Path();
        addHorns(p, c + Offset(0, g * 0.1), g * 1.9);
        canvas.drawPath(p, _line(ink, size.width * 0.045));
      case MedalGlyph.peak:
        // An ornamental peak: a stepped triangle on a pair of horns.
        final p = Path()
          ..moveTo(c.dx - g * 0.9, c.dy + g * 0.45)
          ..lineTo(c.dx - g * 0.3, c.dy - g * 0.2)
          ..lineTo(c.dx - g * 0.12, c.dy - g * 0.02)
          ..lineTo(c.dx + g * 0.15, c.dy - g * 0.75)
          ..lineTo(c.dx + g * 0.9, c.dy + g * 0.45)
          ..close();
        canvas.drawPath(p, Paint()..color = ink.withValues(alpha: 0.9));
        final snow = Path()
          ..moveTo(c.dx + g * 0.15, c.dy - g * 0.75)
          ..lineTo(c.dx + g * 0.36, c.dy - g * 0.4)
          ..lineTo(c.dx + g * 0.24, c.dy - g * 0.47)
          ..lineTo(c.dx + g * 0.15, c.dy - g * 0.36)
          ..lineTo(c.dx + g * 0.04, c.dy - g * 0.47)
          ..lineTo(c.dx - g * 0.05, c.dy - g * 0.42)
          ..close();
        canvas.drawPath(
            snow, Paint()..color = locked ? const Color(0xFF555555) : colors[2]);
        final h = Path();
        addHorns(h, c + Offset(0, g * 0.62), g * 1.4);
        canvas.drawPath(h, _line(ink, size.width * 0.03));
      case MedalGlyph.compass:
        final p = Path();
        for (var i = 0; i < 4; i++) {
          final a = i * math.pi / 2 - math.pi / 2;
          final tip = c + Offset(math.cos(a) * g, math.sin(a) * g);
          final l = c + Offset(math.cos(a + 0.5) * g * 0.3, math.sin(a + 0.5) * g * 0.3);
          final r = c + Offset(math.cos(a - 0.5) * g * 0.3, math.sin(a - 0.5) * g * 0.3);
          p
            ..moveTo(c.dx, c.dy)
            ..lineTo(l.dx, l.dy)
            ..lineTo(tip.dx, tip.dy)
            ..lineTo(r.dx, r.dy)
            ..close();
        }
        canvas.drawPath(p, Paint()..color = ink);
        canvas.drawCircle(c, g * 0.95, _line(ink, size.width * 0.025));
      case MedalGlyph.number:
        break;
    }
    final text = label;
    if (text != null && text.isNotEmpty) {
      final big = glyph == MedalGlyph.number;
      final tp = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontFamily: 'Display',
            fontWeight: FontWeight.w700,
            fontSize: size.width * (big ? 0.3 : 0.15),
            color: big ? ink : Colors.white,
            shadows: const [Shadow(blurRadius: 3, color: Colors.black54)],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final at = big
          ? c - Offset(tp.width / 2, tp.height / 2)
          : Offset(c.dx - tp.width / 2, size.height * 0.68);
      tp.paint(canvas, at);
    }
  }

  @override
  bool shouldRepaint(_MedalPainter old) =>
      old.shape != shape ||
      old.glyph != glyph ||
      old.metal != metal ||
      old.locked != locked ||
      old.label != label;
}

class OrnamentMedal extends StatelessWidget {
  const OrnamentMedal({
    super.key,
    required this.shape,
    required this.glyph,
    required this.metal,
    this.locked = false,
    this.label,
    this.size = 64,
  });

  final MedalShape shape;
  final MedalGlyph glyph;
  final MedalMetal metal;
  final bool locked;
  final String? label;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: CustomPaint(
            painter: _MedalPainter(shape, glyph, metal, locked, label)),
      );
}
