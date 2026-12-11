import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/native/native_bridge.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/ethno.dart';
import '../../../core/widgets/ornament_art.dart';
import '../../../core/widgets/ui.dart';
import '../../localization/localization.dart';
import '../../maps/data/offline_map_service.dart';
import '../../mesh_network/data/mesh_repository.dart';
import '../../navigation/data/trip_controller.dart';
import '../../routes/data/route_repository.dart';
import '../data/profile_repository.dart';
import '../domain/climber.dart';
import '../domain/tourist_profile.dart';

/// The name printed on the card, as in the design.
const cardBrand = 'KERBENGE';

final climberStatsProvider =
    FutureProvider.autoDispose<ClimberStats>((ref) async {
  final trips = await ref.watch(tripHistoryProvider.future);
  final profile = await ref.watch(profileProvider.future);
  Set<String> maps;
  try {
    maps = await ref.watch(downloadedMapsProvider.future);
  } catch (_) {
    maps = const {};
  }
  return ClimberStats.from(trips,
      hasContact: profile.hasEmergencyContact, hasOfflineMap: maps.isNotEmpty);
});

final sosIdProvider = FutureProvider.autoDispose<String>((ref) async =>
    sosIdOf(await ref.watch(meshRepositoryProvider).senderId()));

const _cardColors = [Color(0xFF5B2E63), Color(0xFF2C1A3A), Color(0xFF5A2430)];

String levelName(Tr t, ClimberLevel l) => t('level.${l.id}');

/// Small round medal for a level, used on the card and on the level map.
OrnamentMedal levelMedal(ClimberLevel l,
        {bool locked = false, double size = 56}) =>
    OrnamentMedal(
      shape: l.number == 5 ? MedalShape.star : MedalShape.shield,
      glyph: switch (l.number) {
        1 => MedalGlyph.horns,
        2 => MedalGlyph.tunduk,
        3 => MedalGlyph.compass,
        _ => MedalGlyph.peak,
      },
      metal: switch (l.number) {
        1 => MedalMetal.bronze,
        2 => MedalMetal.jade,
        3 => MedalMetal.violet,
        4 => MedalMetal.silver,
        _ => MedalMetal.gold,
      },
      locked: locked,
      size: size,
    );

OrnamentMedal awardMedal(Award a, {bool locked = false, double size = 64}) =>
    OrnamentMedal(
        shape: a.shape,
        glyph: a.glyph,
        metal: a.metal,
        label: a.label,
        locked: locked,
        size: size);

/// Front: the climber. Back (swipe): what to do in an emergency.
class ClimberCards extends ConsumerStatefulWidget {
  const ClimberCards({super.key, required this.onEdit});
  final VoidCallback onEdit;

  @override
  ConsumerState<ClimberCards> createState() => _ClimberCardsState();
}

class _ClimberCardsState extends ConsumerState<ClimberCards> {
  final _pages = PageController();
  int _page = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    return Column(children: [
      SizedBox(
        height: 560,
        child: PageView(
          key: const Key('climber_cards'),
          controller: _pages,
          onPageChanged: (i) => setState(() => _page = i),
          children: const [
            _Frame(child: _Front()),
            _Frame(child: _Back()),
          ],
        ),
      ),
      const SizedBox(height: 8),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (var i = 0; i < 2; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            margin: const EdgeInsets.symmetric(horizontal: 4),
            width: _page == i ? 22 : 8,
            height: 8,
            decoration: BoxDecoration(
              color: _page == i ? AppColors.accent : AppColors.ochre.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
      ]),
      const SizedBox(height: 10),
      FilledButton(
        key: const Key('edit_profile'),
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        onPressed: widget.onEdit,
        child: Text(t('card.edit')),
      ),
    ]);
  }
}

class _Frame extends StatelessWidget {
  const _Frame({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: AppColors.peach.withValues(alpha: 0.55), width: 1.4),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: _cardColors,
            ),
          ),
          child: Stack(children: [
            const Positioned.fill(child: ShyrdakPattern()),
            Padding(padding: const EdgeInsets.all(18), child: child),
          ]),
        ),
      );
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(text,
      style: TextStyle(
          color: AppColors.cream.withValues(alpha: 0.7), fontSize: 12));
}

class _Front extends ConsumerWidget {
  const _Front();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final profile = ref.watch(profileProvider).valueOrNull ?? TouristProfile.empty;
    final stats = ref.watch(climberStatsProvider).valueOrNull ?? const ClimberStats();
    final sosId = ref.watch(sosIdProvider).valueOrNull ?? '····';
    final routes = ref.watch(routesProvider).valueOrNull ?? const [];
    final level = levelOf(stats);
    final topRoute = routes.where((r) => r.id == stats.highestRouteId).firstOrNull;
    final earned = [for (final a in awards) if (a.earned(stats)) a];
    final name = profile.name.trim();
    final parts = name.split(RegExp(r'\s+'));

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        const TundukMark(size: 34, color: AppColors.ochre),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text(cardBrand,
                style: TextStyle(
                    fontFamily: 'Display',
                    fontWeight: FontWeight.w700,
                    fontSize: 20,
                    color: AppColors.ochre)),
            _Label(t('card.title')),
          ]),
        ),
        levelMedal(level, size: 52),
      ]),
      const SizedBox(height: 14),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 120,
          height: 140,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.peach.withValues(alpha: 0.5)),
            gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [AppColors.shyrdakRed, Color(0xFF3A1626)]),
          ),
          child: Stack(alignment: Alignment.center, children: [
            const Positioned.fill(child: ShyrdakPattern(color: Color(0x33D9A441))),
            const TundukMark(size: 78, color: AppColors.peach),
            Positioned(
                bottom: 6,
                child: HornMotif(width: 44, color: AppColors.ochre.withValues(alpha: 0.9))),
          ]),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _Label(t('card.name')),
            Text(
              name.isEmpty ? t('card.no_name') : parts.join('\n'),
              key: const Key('card_name'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontFamily: 'Display',
                  fontWeight: FontWeight.w700,
                  fontSize: 28,
                  height: 1.05,
                  color: AppColors.cream),
            ),
            const SizedBox(height: 8),
            _Label(t('card.level')),
            Text('${levelName(t, level)} ${level.number}/${levels.length}',
                key: const Key('card_level'),
                style: const TextStyle(
                    fontFamily: 'Display',
                    fontWeight: FontWeight.w700,
                    fontSize: 20,
                    color: AppColors.ochre)),
            const SizedBox(height: 6),
            const _Label('SOS ID'),
            Text(sosId,
                style: const TextStyle(
                    fontFamily: 'Display',
                    fontWeight: FontWeight.w700,
                    fontSize: 20,
                    color: AppColors.cream)),
          ]),
        ),
      ]),
      const SizedBox(height: 14),
      Expanded(
        child: Container(
          width: double.infinity,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFF6A3A52), Color(0xFF2A1828)]),
          ),
          child: Stack(children: [
            const Positioned(
                left: 0, right: 0, bottom: 0, top: 30, child: OrnamentMountain()),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _Label(t('card.highest')),
                Text(
                  stats.highestM == null ? '—' : '${groupDigits(stats.highestM!)} м',
                  key: const Key('card_highest'),
                  style: const TextStyle(
                      fontFamily: 'Display',
                      fontWeight: FontWeight.w700,
                      fontSize: 40,
                      color: AppColors.cream,
                      shadows: [Shadow(blurRadius: 6, color: Colors.black54)]),
                ),
                Text(
                  topRoute?.name.of(t.lang) ?? t('card.highest_none'),
                  style: const TextStyle(
                      color: AppColors.cream,
                      fontSize: 13,
                      shadows: [Shadow(blurRadius: 6, color: Colors.black)]),
                ),
              ]),
            ),
          ]),
        ),
      ),
      const SizedBox(height: 12),
      Row(children: [
        _Stat('${stats.hikes}', t('card.hikes')),
        _Stat(formatNumber(stats.km), t('card.km')),
        _Stat('${stats.routes}', t('card.routes')),
      ]),
      const SizedBox(height: 10),
      SizedBox(
        height: 40,
        child: earned.isEmpty
            ? Align(
                alignment: Alignment.centerLeft,
                child: _Label(t('card.no_awards')))
            : Row(children: [
                for (final a in earned.take(7))
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: awardMedal(a, size: 38),
                  ),
              ]),
      ),
    ]);
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.value, this.label);
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(value,
              style: const TextStyle(
                  fontFamily: 'Display',
                  fontWeight: FontWeight.w700,
                  fontSize: 22,
                  color: AppColors.cream)),
          _Label(label),
        ]),
      );
}

class _Back extends ConsumerWidget {
  const _Back();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = ref.watch(profileProvider).valueOrNull ?? TouristProfile.empty;
    final sosId = ref.watch(sosIdProvider).valueOrNull ?? '····';

    Future<void> call() async {
      final ok = await ref.read(nativeBridgeProvider).dial(p.contactPhone.trim());
      if (!ok && context.mounted) showMessage(context, t('common.error'));
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
              color: AppColors.emergency, borderRadius: BorderRadius.circular(12)),
          child: const Text('SOS',
              style: TextStyle(
                  fontFamily: 'Display',
                  fontWeight: FontWeight.w700,
                  fontSize: 22,
                  color: Colors.white)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(t('card.emergency'),
              style: const TextStyle(
                  fontFamily: 'Display',
                  fontWeight: FontWeight.w700,
                  fontSize: 24,
                  color: AppColors.cream)),
        ),
      ]),
      const SizedBox(height: 12),
      Text(t('card.emergency_text'),
          style: const TextStyle(color: AppColors.cream, height: 1.35)),
      const SizedBox(height: 14),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
            color: AppColors.cream, borderRadius: BorderRadius.circular(20)),
        child: p.hasEmergencyContact
            ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.contactName.trim().isEmpty ? t('card.contact') : p.contactName,
                    style: const TextStyle(color: Colors.black54, fontSize: 13)),
                Text(p.contactPhone,
                    style: const TextStyle(
                        fontFamily: 'Display',
                        fontWeight: FontWeight.w700,
                        fontSize: 28,
                        color: Colors.black87)),
                const SizedBox(height: 10),
                FilledButton(
                  key: const Key('card_call'),
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                  onPressed: call,
                  child: Text(t('card.call')),
                ),
              ])
            : Text(t('card.no_contact'),
                style: const TextStyle(color: Colors.black87)),
      ),
      const SizedBox(height: 12),
      Row(children: [
        _Cell(t('card.experience'), t('exp.${p.experience.name}')),
        const SizedBox(width: 10),
        _Cell(t('card.age'), p.age?.toString() ?? '—'),
      ]),
      const SizedBox(height: 10),
      Row(children: [
        _Cell(t('card.group'), '${p.groupSize}'),
        const SizedBox(width: 10),
        _Cell('SOS ID', sosId),
      ]),
      const Spacer(),
      Row(children: [
        const TundukMark(size: 30, color: AppColors.ochre),
        const SizedBox(width: 10),
        const Text(cardBrand,
            style: TextStyle(
                fontFamily: 'Display',
                fontWeight: FontWeight.w700,
                fontSize: 20,
                color: AppColors.ochre)),
        const Spacer(),
        HornMotif(width: 40, color: AppColors.ochre.withValues(alpha: 0.7)),
      ]),
    ]);
  }
}

class _Cell extends StatelessWidget {
  const _Cell(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _Label(label),
            Text(value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontFamily: 'Display',
                    fontWeight: FontWeight.w700,
                    fontSize: 22,
                    color: AppColors.cream)),
          ]),
        ),
      );
}
