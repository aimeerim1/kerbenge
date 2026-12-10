import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../domain/mountain_route.dart';

/// Elevation profile through the route's key points.
class ElevationChart extends StatelessWidget {
  const ElevationChart({super.key, required this.points});
  final List<RoutePoint> points;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final elevations = points.map((p) => p.ele);
    final low = elevations.reduce(math.min).round();
    final high = elevations.reduce(math.max).round();
    return Semantics(
      label: '$low - $high m',
      child: SizedBox(
        height: 130,
        width: double.infinity,
        child: CustomPaint(
          painter: _ElevationPainter(
            points.map((p) => p.ele).toList(),
            line: scheme.secondary,
            label: Theme.of(context).textTheme.bodySmall ?? const TextStyle(),
          ),
        ),
      ),
    );
  }
}

class _ElevationPainter extends CustomPainter {
  _ElevationPainter(this.values, {required this.line, required this.label});
  final List<double> values;
  final Color line;
  final TextStyle label;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final low = values.reduce(math.min);
    final high = values.reduce(math.max);
    final span = math.max(high - low, 1.0);
    const top = 22.0;
    final bottom = size.height - 6;

    Offset at(int i) => Offset(
          size.width * i / (values.length - 1),
          bottom - (values[i] - low) / span * (bottom - top),
        );

    final path = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < values.length; i++) {
      path.lineTo(at(i).dx, at(i).dy);
    }
    final area = Path.from(path)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(area, Paint()..color = line.withValues(alpha: 0.18));
    canvas.drawPath(
        path,
        Paint()
          ..color = line
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 3);

    final peak = values.indexOf(high);
    canvas.drawCircle(at(peak), 5, Paint()..color = line);
    final text = TextPainter(
      text: TextSpan(text: '${high.round()} m', style: label),
      textDirection: TextDirection.ltr,
    )..layout();
    final limit = math.max(0.0, size.width - text.width);
    final x = (at(peak).dx - text.width / 2).clamp(0.0, limit).toDouble();
    text.paint(canvas, Offset(x, 0));
  }

  @override
  bool shouldRepaint(_ElevationPainter old) =>
      old.values != values || old.line != line;
}
