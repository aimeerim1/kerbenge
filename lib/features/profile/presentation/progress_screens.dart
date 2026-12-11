import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/ethno.dart';
import '../../../core/widgets/ornament_art.dart';
import '../../../core/widgets/ui.dart';
import '../../localization/localization.dart';
import '../domain/climber.dart';
import 'climber_card.dart';

/// Where each level sits on the ornamental mountain, from the foot to the top.
const _spots = [
  Offset(0.40, 0.86),
  Offset(0.24, 0.62),
  Offset(0.50, 0.50),
  Offset(0.70, 0.32),
  Offset(0.52, 0.10),
];

class _TrailPainter extends CustomPainter {
  _TrailPainter(this.reached);
  final int reached;

  @override
  void paint(Canvas canvas, Size size) {
    Offset at(int i) => Offset(_spots[i].dx * size.width, _spots[i].dy * size.height);
    for (var i = 0; i < _spots.length - 1; i++) {
      final a = at(i), b = at(i + 1);
      final done = i + 1 < reached;
      final paint = Paint()
        ..color = done ? AppColors.accent : AppColors.cream.withValues(alpha: 0.5)
        ..strokeWidth = done ? 4 : 2.5
        ..strokeCap = StrokeCap.round;
      // Dashes, like a trail on a map.
      const dash = 8.0, gap = 6.0;
      final d = b - a;
      final len = d.distance;
      final dir = d / len;
      for (var s = 0.0; s < len; s += dash + gap) {
        final e = (s + dash).clamp(0, len).toDouble();
        canvas.drawLine(a + dir * s, a + dir * e, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_TrailPainter old) => old.reached != reached;
}

class LevelScreen extends ConsumerWidget {
  const LevelScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    return Scaffold(
      appBar: AppBar(title: Text(t('card.level'))),
      body: AsyncBody<ClimberStats>(
        value: ref.watch(climberStatsProvider),
        onRetry: () => ref.invalidate(climberStatsProvider),
        builder: (s) {
          final level = levelOf(s);
          final next = nextLevel(s);
          final upcoming = nextAward(s);
          final earned = awards.where((a) => a.earned(s)).length;
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
            children: [
              const HornBand(height: 16),
              const SizedBox(height: 10),
              AspectRatio(
                aspectRatio: 0.92,
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(26),
                    gradient: const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xFF6A3A52), Color(0xFF2A1828)]),
                  ),
                  child: LayoutBuilder(builder: (context, box) {
                    final w = box.maxWidth, h = box.maxHeight;
                    return Stack(children: [
                      const Positioned.fill(child: OrnamentMountain(dense: true)),
                      Positioned.fill(
                          child: CustomPaint(painter: _TrailPainter(level.number))),
                      for (final l in levels)
                        Builder(builder: (_) {
                          final size = l == level ? 66.0 : 44.0;
                          final spot = _spots[l.number - 1];
                          return Positioned(
                            left: spot.dx * w - size / 2,
                            top: spot.dy * h - size / 2,
                            child: Tooltip(
                              message: levelName(t, l),
                              child: levelMedal(l,
                                  locked: l.number > level.number, size: size),
                            ),
                          );
                        }),
                    ]);
                  }),
                ),
              ),
              const SizedBox(height: 16),
              BigText(levelName(t, level), size: 36),
              Text(t('level.${level.id}_text')),
              const SizedBox(height: 12),
              if (next == null)
                Text(t('level.top'))
              else ...[
                Text(
                  t('level.to_next', {
                    'x': levelName(t, next),
                    'n': '${s.hikes}',
                    'k': '${next.hikes}',
                  }),
                  key: const Key('level_next'),
                ),
                const SizedBox(height: 6),
                _Bar(s.hikes / next.hikes),
                if (next.altitudeM > 0) ...[
                  const SizedBox(height: 10),
                  Text(t('level.altitude', {
                    'm': groupDigits(next.altitudeM),
                    'h': s.highestM == null ? '—' : groupDigits(s.highestM!),
                  })),
                  const SizedBox(height: 6),
                  _Bar((s.highestM ?? 0) / next.altitudeM),
                ],
              ],
              const SizedBox(height: 10),
              Text(t('level.not_qualification'),
                  style: Theme.of(context).textTheme.bodySmall),
              SectionTitle(t('award.title'),
                  trailing: Text('$earned/${awards.length}',
                      style: Theme.of(context).textTheme.titleLarge)),
              if (upcoming != null)
                _NextAward(upcoming, s)
              else
                Text(t('award.all')),
              const SizedBox(height: 8),
              OutlinedButton(
                key: const Key('open_awards'),
                onPressed: () => openScreen(context, const AwardsScreen()),
                child: Text(t('award.all_button')),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar(this.value);
  final double value;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: LinearProgressIndicator(
          value: value.clamp(0, 1).toDouble(),
          minHeight: 8,
          color: AppColors.accent,
          backgroundColor: AppColors.cream.withValues(alpha: 0.12),
        ),
      );
}

String _amount(Award a, double v) {
  final whole = a.goal == 1;
  if (whole) return '${v >= 1 ? 1 : 0} / 1';
  return '${groupDigits(v.round())} / ${groupDigits(a.goal.round())}';
}

class _NextAward extends ConsumerWidget {
  const _NextAward(this.a, this.s);
  final Award a;
  final ClimberStats s;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    return Card(
      child: InkWell(
        onTap: () => openScreen(context, const AwardsScreen()),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            awardMedal(a, size: 76),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t('award.next'), style: Theme.of(context).textTheme.bodySmall),
                Text(t('award.${a.id}'),
                    style: const TextStyle(
                        fontFamily: 'Display', fontWeight: FontWeight.w700, fontSize: 26)),
                const SizedBox(height: 6),
                _Bar(a.progress(s)),
                const SizedBox(height: 6),
                Text(_amount(a, a.value(s))),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class AwardsScreen extends ConsumerWidget {
  const AwardsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    return Scaffold(
      appBar: AppBar(title: Text(t('award.title'))),
      body: AsyncBody<ClimberStats>(
        value: ref.watch(climberStatsProvider),
        onRetry: () => ref.invalidate(climberStatsProvider),
        builder: (s) {
          final earned = awards.where((a) => a.earned(s)).length;
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
            children: [
              const HornBand(height: 16),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: BigText(t('award.title'), size: 32)),
                BigText('$earned/${awards.length}', size: 32, color: AppColors.ochre),
              ]),
              const SizedBox(height: 16),
              GridView.count(
                crossAxisCount: 3,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 14,
                crossAxisSpacing: 10,
                childAspectRatio: 0.78,
                children: [
                  for (final a in awards)
                    InkWell(
                      key: Key('award_${a.id}'),
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => showModalBottomSheet<void>(
                        context: context,
                        builder: (_) => SafeArea(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(mainAxisSize: MainAxisSize.min, children: [
                              awardMedal(a, locked: !a.earned(s), size: 110),
                              const SizedBox(height: 12),
                              BigText(t('award.${a.id}'), size: 28),
                              const SizedBox(height: 6),
                              Text(t('award.${a.id}_how'), textAlign: TextAlign.center),
                              const SizedBox(height: 12),
                              _Bar(a.progress(s)),
                              const SizedBox(height: 6),
                              Text(_amount(a, a.value(s))),
                            ]),
                          ),
                        ),
                      ),
                      child: Column(children: [
                        awardMedal(a, locked: !a.earned(s), size: 84),
                        const SizedBox(height: 8),
                        Text(t('award.${a.id}'),
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: a.earned(s)
                                    ? null
                                    : Theme.of(context).colorScheme.outline)),
                      ]),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(t('level.not_qualification'),
                  style: Theme.of(context).textTheme.bodySmall),
            ],
          );
        },
      ),
    );
  }
}
