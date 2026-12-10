import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/ui.dart';
import '../../emergency/presentation/sos_screen.dart';
import '../../localization/localization.dart';
import '../../routes/domain/mountain_route.dart';
import '../../routes/presentation/route_detail_screen.dart';
import '../../safe_return/domain/safe_return.dart';
import '../../weather/domain/weather.dart';

/// "How much light is left": one-day routes drawn as mountains on a time axis
/// that ends at sunset. All times are Kyrgyz.
class TodayHero extends ConsumerStatefulWidget {
  const TodayHero({super.key, required this.routes});
  final List<MountainRoute> routes;

  @override
  ConsumerState<TodayHero> createState() => _TodayHeroState();
}

class _TodayHeroState extends ConsumerState<TodayHero> {
  /// Different lengths, so that the mountains do not cover each other.
  static const _ids = ['ala_archa', 'jeti_oguz', 'konorchek'];
  int _selected = 1;

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final routes = [
      for (final id in _ids) ...widget.routes.where((r) => r.id == id),
    ];
    if (routes.isEmpty) return const SizedBox.shrink();
    final selected = math.min(_selected, routes.length - 1);
    final route = routes[selected];
    final light =
        nextDaylight(route.start.lat, route.start.lng, DateTime.now());
    if (light == null) return const SizedBox.shrink();

    final plans = [
      for (final r in routes) DayPlan(r, light.start, light.sunset),
    ];
    final plan = plans[selected];
    final surface = Theme.of(context).colorScheme.surface;
    final top = MediaQuery.paddingOf(context).top;
    String clock(DateTime d) => formatTime(toKyrgyzTime(d));

    return Column(children: [
      SizedBox(
        height: 470 + top,
        child: LayoutBuilder(builder: (context, box) {
          final layout = _Layout(
            Size(box.maxWidth, box.maxHeight),
            top: top + 165,
            plans: plans,
            altitudes: [for (final r in routes) r.maxAltitudeM],
          );
          return GestureDetector(
            onTapUp: (d) => setState(
                () => _selected = layout.nearest(d.localPosition.dx)),
            child: Stack(children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _DaylightPainter(
                    layout,
                    selected: selected,
                    labels: [
                      for (final r in routes)
                        '${groupDigits(r.maxAltitudeM)} ${t('today.metres')}\n${r.name.of(t.lang)}',
                    ],
                    startLabel:
                        light.now ? t('today.now') : clock(light.start),
                    sunsetLabel: t('today.sunset'),
                    darkLabel: t('today.dark'),
                    fade: surface,
                    ink: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ),
              Positioned(
                left: 20,
                right: 20,
                top: top + 16,
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                t('today.place', {
                                  'x': route.name.of(t.lang),
                                  'c': clock(DateTime.now()),
                                }),
                                style:
                                    const TextStyle(color: AppColors.cream),
                              ),
                              const SizedBox(height: 4),
                              BigText(
                                light.now
                                    ? t('today.light',
                                        {'x': formatClock(light.left)})
                                    : t('today.sunrise',
                                        {'x': clock(light.start)}),
                                size: 42,
                                color: AppColors.cream,
                              ),
                            ]),
                      ),
                      const SizedBox(width: 12),
                      SosPill(
                        key: const Key('home_sos'),
                        onPressed: () =>
                            openScreen(context, const SosScreen()),
                      ),
                    ]),
              ),
            ]),
          );
        }),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: AppCard(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            BigText(route.name.of(t.lang), size: 32),
            const SizedBox(height: 6),
            Text(t('today.plan', {
              'h': formatClock(plan.total),
              'c': clock(plan.home),
            })),
            const SizedBox(height: 2),
            Text(
              plan.reserve.isNegative
                  ? t('today.late')
                  : t('today.reserve', {'x': formatClock(plan.reserve)}),
              style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: plan.inTime
                      ? Theme.of(context).colorScheme.secondary
                      : Theme.of(context).colorScheme.error),
            ),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: () =>
                  openScreen(context, RouteDetailScreen(routeId: route.id)),
              child: Text(t('today.choose')),
            ),
          ]),
        ),
      ),
    ]);
  }
}

/// Positions on the chart, shared by drawing and tapping.
class _Layout {
  _Layout(this.size,
      {required this.top, required this.plans, required this.altitudes});

  final Size size;
  final double top;
  final List<DayPlan> plans;
  final List<int> altitudes;

  double get left => size.width * 0.1;
  double get base => size.height - 62;

  double get _pxPerMinute =>
      size.width *
      0.66 /
      math.max(120, plans.first.sunset.difference(plans.first.start).inMinutes);

  double x(DateTime t) =>
      left + t.difference(plans.first.start).inMinutes * _pxPerMinute;

  double get sunsetX => x(plans.first.sunset);

  Offset peak(int i) => Offset(
        (left + x(plans[i].home)) / 2,
        base -
            ((altitudes[i] - 1000) / 2600).clamp(0.12, 1.0) * (base - top),
      );

  int nearest(double tapX) {
    var best = 0;
    for (var i = 1; i < plans.length; i++) {
      if ((peak(i).dx - tapX).abs() < (peak(best).dx - tapX).abs()) best = i;
    }
    return best;
  }
}

class _DaylightPainter extends CustomPainter {
  _DaylightPainter(
    this.layout, {
    required this.selected,
    required this.labels,
    required this.startLabel,
    required this.sunsetLabel,
    required this.darkLabel,
    required this.fade,
    required this.ink,
  });

  final _Layout layout;
  final int selected;
  final List<String> labels;
  final String startLabel;
  final String sunsetLabel;
  final String darkLabel;
  final Color fade;
  final Color ink;

  Path _mountain(int i) {
    final start = Offset(layout.left, layout.base);
    final end = Offset(layout.x(layout.plans[i].home), layout.base);
    final peak = layout.peak(i);
    final random = math.Random(layout.altitudes[i]);
    final path = Path()..moveTo(start.dx, start.dy);
    void slope(Offset a, Offset b) {
      const steps = 7;
      for (var s = 1; s < steps; s++) {
        final p = Offset.lerp(a, b, s / steps)!;
        path.lineTo(p.dx, p.dy + (random.nextDouble() - 0.5) * 14);
      }
      path.lineTo(b.dx, b.dy);
    }

    slope(start, peak);
    slope(peak, end);
    return path..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final s = (layout.sunsetX / size.width).clamp(0.2, 0.95);
    canvas.drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            colors: const [
              Color(0xFFE07A52),
              Color(0xFFB15F50),
              Color(0xFF6B3E58),
              AppColors.night,
              Color(0xFF141326),
            ],
            stops: [0, s * 0.45, s * 0.92, s + 0.02, 1],
          ).createShader(rect));
    canvas.drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              const Color(0x66000000),
              const Color(0x00000000),
              const Color(0x00000000),
              fade,
            ],
            stops: const [0, 0.3, 0.7, 0.93],
          ).createShader(rect));

    // Stars after dark.
    final random = math.Random(5);
    for (var i = 0; i < 26; i++) {
      final x = layout.sunsetX +
          8 +
          random.nextDouble() * math.max(0, size.width - layout.sunsetX - 8);
      final y = size.height * (0.14 + random.nextDouble() * 0.4);
      canvas.drawCircle(Offset(x, y), 0.8 + random.nextDouble() * 1.2,
          Paint()..color = const Color(0xCCFFFFFF));
    }

    // The sun and its way to the sunset line.
    final sun = Offset(layout.left, layout.top + 55);
    final dot = Paint()..color = const Color(0x99FFFFFF);
    for (var i = 2; i < 30; i++) {
      final k = i / 30;
      final x = sun.dx + (layout.sunsetX - sun.dx) * k;
      final y = sun.dy - math.sin(k * math.pi) * 70 + 50 * k;
      canvas.drawCircle(Offset(x, y), 1.4, dot);
    }
    canvas.drawCircle(sun, 26, Paint()..color = const Color(0x55FFE2B8));
    canvas.drawCircle(sun, 13, Paint()..color = AppColors.peach);

    final line = Paint()
      ..color = Colors.white
      ..strokeWidth = 2;
    for (var y = layout.top - 10; y < layout.base + 20; y += 10) {
      canvas.drawLine(Offset(layout.sunsetX, y),
          Offset(layout.sunsetX, y + 5), line);
    }

    // The selected mountain is drawn last, on top.
    final order = [
      for (var i = 0; i < layout.plans.length; i++)
        if (i != selected) i,
      selected,
    ];
    for (final i in order) {
      final path = _mountain(i);
      final on = i == selected;
      canvas.drawPath(
          path,
          Paint()
            ..color = on ? AppColors.accent : const Color(0xA6402A32));
      canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = on ? 2 : 1.4
            ..color = on ? Colors.white : const Color(0x80FFFFFF));
    }
    for (var i = 0; i < labels.length; i++) {
      _text(canvas, labels[i], layout.peak(i) - const Offset(0, 42), size,
          size: i == selected ? 15 : 13, bold: true, color: Colors.white);
    }

    final y = layout.base + 24;
    _text(canvas, startLabel, Offset(layout.left + 14, y), size, color: ink);
    _text(canvas, sunsetLabel, Offset(layout.sunsetX, y), size, color: ink);
    if (size.width - layout.sunsetX > 110) {
      _text(canvas, darkLabel, Offset(size.width - 32, y), size,
          color: AppColors.lilac);
    }
  }

  /// [at] is the top centre of the text.
  void _text(Canvas canvas, String text, Offset at, Size area,
      {required Color color, double size = 13, bool bold = true}) {
    final p = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: 'Golos',
          fontSize: size,
          height: 1.25,
          color: color,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
          shadows: const [Shadow(blurRadius: 6, color: Color(0x88000000))],
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: 160);
    final limit = math.max(8.0, area.width - p.width - 8);
    p.paint(
        canvas,
        Offset(
            (at.dx - p.width / 2).clamp(8.0, limit).toDouble(), at.dy));
  }

  @override
  bool shouldRepaint(_DaylightPainter old) => true;
}
