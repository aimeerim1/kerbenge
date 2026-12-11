import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Kyrgyz ornaments drawn in code: no image files, crisp at any size.
/// Түндүк is the crown of a yurt; кочкор мүйүз is the ram's-horn motif of
/// shyrdak felt carpets.

typedef _P = Offset Function(double x, double y);

/// Two horns in a 44 x 22 box.
void _hornPair(Path path, _P p) {
  void m(double x, double y) => path.moveTo(p(x, y).dx, p(x, y).dy);
  void l(double x, double y) => path.lineTo(p(x, y).dx, p(x, y).dy);
  void c(double a, double b, double cc, double d, double x, double y) {
    final o1 = p(a, b), o2 = p(cc, d), o3 = p(x, y);
    path.cubicTo(o1.dx, o1.dy, o2.dx, o2.dy, o3.dx, o3.dy);
  }

  m(22, 22);
  l(22, 12);
  c(22, 5, 15, 2, 10, 5);
  c(6, 8, 8, 13, 12, 12);
  c(14, 11, 13, 8, 11, 9);
  m(22, 12);
  c(22, 5, 29, 2, 34, 5);
  c(38, 8, 36, 13, 32, 12);
  c(30, 11, 31, 8, 33, 9);
}

Paint _stroke(Color color, double width) => Paint()
  ..color = color
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

class _TundukPainter extends CustomPainter {
  _TundukPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 48;
    Offset p(double x, double y) => Offset(x * s, y * s);
    canvas.drawCircle(p(24, 24), 21 * s, _stroke(color, 3 * s));
    final path = Path();
    void q(double x0, double y0, double cx, double cy, double x1, double y1) {
      path
        ..moveTo(p(x0, y0).dx, p(x0, y0).dy)
        ..quadraticBezierTo(p(cx, cy).dx, p(cx, cy).dy, p(x1, y1).dx, p(x1, y1).dy);
    }

    q(6, 17, 24, 11, 42, 17);
    q(4, 24, 24, 18, 44, 24);
    q(6, 31, 24, 25, 42, 31);
    q(17, 6, 11, 24, 17, 42);
    q(24, 4, 18, 24, 24, 44);
    q(31, 6, 25, 24, 31, 42);
    canvas.drawPath(path, _stroke(color, 2.4 * s));
  }

  @override
  bool shouldRepaint(_TundukPainter old) => old.color != color;
}

/// The yurt crown: SafeToo's mark.
class TundukMark extends StatelessWidget {
  const TundukMark({super.key, this.size = 36, this.color = AppColors.cream});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Түндүк',
        child: SizedBox.square(
            dimension: size,
            child: CustomPaint(painter: _TundukPainter(color))),
      );
}

class _BandPainter extends CustomPainter {
  _BandPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.height / 22;
    final tile = 44 * s;
    final path = Path();
    for (var x = 0.0; x < size.width; x += tile) {
      _hornPair(path, (a, b) => Offset(x + a * s, b * s));
    }
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawPath(path, _stroke(color, 1.6 * s));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BandPainter old) => old.color != color;
}

/// A row of ram's horns, as on the border of a shyrdak.
class HornBand extends StatelessWidget {
  const HornBand({super.key, this.height = 22, this.color});
  final double height;
  final Color? color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: SizedBox(
          height: height,
          width: double.infinity,
          child: CustomPaint(
              painter: _BandPainter(
                  color ?? AppColors.ochre.withValues(alpha: 0.75))),
        ),
      );
}

class _MotifPainter extends CustomPainter {
  _MotifPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 44;
    final path = Path();
    _hornPair(path, (a, b) => Offset(a * s, b * s));
    canvas.drawPath(path, _stroke(color, 1.8 * s));
  }

  @override
  bool shouldRepaint(_MotifPainter old) => old.color != color;
}

/// One pair of horns, for headings.
class HornMotif extends StatelessWidget {
  const HornMotif({super.key, this.width = 32, this.color = AppColors.ochre});
  final double width;
  final Color color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: SizedBox(
          width: width,
          height: width / 2,
          child: CustomPaint(painter: _MotifPainter(color)),
        ),
      );
}

class _CornerPainter extends CustomPainter {
  _CornerPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 30;
    Offset p(double x, double y) => Offset(x * s, y * s);
    final path = Path()
      ..moveTo(p(3, 27).dx, p(3, 27).dy)
      ..lineTo(p(3, 15).dx, p(3, 15).dy)
      ..cubicTo(p(3, 7).dx, p(3, 7).dy, p(9, 3).dx, p(9, 3).dy, p(15, 5).dx,
          p(15, 5).dy)
      ..cubicTo(p(20, 7).dx, p(20, 7).dy, p(19, 14).dx, p(19, 14).dy,
          p(14, 14).dx, p(14, 14).dy)
      ..cubicTo(p(11, 14).dx, p(11, 14).dy, p(11, 10).dx, p(11, 10).dy,
          p(14, 10).dx, p(14, 10).dy);
    canvas.drawPath(path, _stroke(color, 1.6 * s));
  }

  @override
  bool shouldRepaint(_CornerPainter old) => old.color != color;
}

/// A horn curl for the corner of a card. [flip] turns it for the opposite
/// corner.
class HornCorner extends StatelessWidget {
  const HornCorner(
      {super.key, this.size = 28, this.color = AppColors.ochre, this.flip = false});
  final double size;
  final Color color;
  final bool flip;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Transform.rotate(
          angle: flip ? math.pi : 0,
          child: SizedBox.square(
              dimension: size,
              child: CustomPaint(painter: _CornerPainter(color))),
        ),
      );
}

/// A card with horn curls in two corners.
class OrnamentCard extends StatelessWidget {
  const OrnamentCard({super.key, required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Card(
        child: InkWell(
          onTap: onTap,
          child: Stack(children: [
            Padding(
                padding: const EdgeInsets.fromLTRB(20, 34, 20, 30),
                child: child),
            const Positioned(top: 8, left: 8, child: HornCorner()),
            const Positioned(
                bottom: 8, right: 8, child: HornCorner(flip: true)),
          ]),
        ),
      );
}
