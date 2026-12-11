import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../community/presentation/hazard_widgets.dart';
import '../../../core/location/location_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/geo.dart';
import '../../../core/widgets/ethno.dart';
import '../../../core/widgets/ui.dart';
import '../../equipment/data/equipment_repository.dart';
import '../../equipment/domain/equipment_engine.dart';
import '../../equipment/presentation/equipment_screen.dart';
import '../../localization/localization.dart';
import '../../maps/presentation/download_map_button.dart';
import '../../maps/presentation/map_screen.dart';
import '../../maps/presentation/route_map.dart';
import '../../navigation/presentation/start_hike.dart';
import '../../routes/data/route_repository.dart';
import '../../routes/domain/mountain_route.dart';
import '../../routes/presentation/route_detail_screen.dart';
import '../../safe_return/domain/safe_return.dart';
import '../../weather/domain/weather.dart';
import 'today_hero.dart';

/// The chosen route of the day: its numbers, a map of the way, the gear
/// check and the button that starts the hike.
class TodayRouteCard extends ConsumerWidget {
  const TodayRouteCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = ref.watch(todayRouteProvider);
    return AsyncBody<MountainRoute>(
      value: ref.watch(routeByIdProvider(id)),
      onRetry: () => ref.invalidate(routeByIdProvider(id)),
      skeletonHeight: 520,
      builder: (route) => _Card(route),
    );
  }
}

class _Card extends ConsumerWidget {
  const _Card(this.route);
  final MountainRoute route;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final text = Theme.of(context).textTheme;
    final fix = ref.watch(locationProvider).valueOrNull;
    final walk = walkingTime(route.distanceKm, route.gainM.toDouble(), 4);
    final light =
        nextDaylight(route.start.lat, route.start.lng, DateTime.now());
    final plan = route.days == 1 && light != null
        ? DayPlan(route, light.start, light.sunset)
        : null;
    final fromYou = fix == null
        ? null
        : distanceM(fix.lat, fix.lng, route.start.lat, route.start.lng) / 1000;
    String clock(DateTime d) => formatTime(toKyrgyzTime(d));

    return OrnamentCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: MountainArt(seed: route.id, height: 190, credit: true),
        ),
        const SizedBox(height: 12),
        BigText(route.name.of(t.lang), size: 36),
        const SizedBox(height: 2),
        Text(fromYou == null
            ? route.region.of(t.lang)
            : t('today.from_you', {'n': fromYou.toStringAsFixed(0)})),
        const SizedBox(height: 14),
        Row(children: [
          Icon(Icons.hiking, size: 34, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 8),
          Expanded(child: _Stat(t('today.round_trip'),
              route.days > 1
                  ? t('unit.days', {'n': '${route.days}'})
                  : t('route.hours', {'x': formatClock(walk)}))),
          Expanded(child: _Stat(t('today.elev'), '↑ ${t('unit.m', {'n': groupDigits(route.gainM)})}')),
        ]),
        const SizedBox(height: 14),
        // The map preview opens the full map.
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: SizedBox(
            height: 300,
            child: Stack(children: [
              Positioned.fill(
                child: RouteMap(
                    routes: [route], focus: route, interactive: false),
              ),
              Positioned.fill(
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    key: const Key('today_map'),
                    onTap: () => openScreen(context, MapScreen(route: route)),
                  ),
                ),
              ),
              const Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 90,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x000D0B0A), Color(0xAA0D0B0A)],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 10,
                top: 10,
                child: IgnorePointer(
                  child: Wrap(spacing: 6, runSpacing: 6, children: [
                    _Legend(AppColors.accent, t('map.start')),
                    _Legend(AppColors.ochre,
                        t('map.summit', {'m': groupDigits(route.maxAltitudeM)})),
                  ]),
                ),
              ),
              Positioned(
                right: 10,
                bottom: 22,
                child: IgnorePointer(
                  child: Text(t('map.scheme'),
                      style: const TextStyle(
                          color: AppColors.cream,
                          fontSize: 12,
                          fontWeight: FontWeight.w600)),
                ),
              ),
              Positioned(
                left: 12,
                bottom: 22,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.cream,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    '${t('unit.km', {'n': formatNumber(route.distanceKm)})}  /  ${t('route.hours', {'x': formatClock(walk)})}',
                    style: const TextStyle(
                        color: AppColors.rock, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 6),
        Text(t('today.map_hint'), style: text.bodySmall),
        if (plan != null) ...[
          const SizedBox(height: 12),
          Text(t('today.plan', {
            'h': formatClock(plan.total),
            'c': clock(plan.home),
          })),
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
        ],
        const SizedBox(height: 12),
        _GearLine(route.id),
        RouteHazardsCard(routeId: route.id),
        const SizedBox(height: 12),
        DownloadMapButton(route: route),
        const SizedBox(height: 10),
        FilledButton.icon(
          key: const Key('today_go'),
          onPressed: () => startHike(context, ref, route),
          icon: const Icon(Icons.hiking),
          label: Text(t('today.going')),
        ),
        TextButton(
          onPressed: () =>
              openScreen(context, RouteDetailScreen(routeId: route.id)),
          child: Text(t('today.details')),
        ),
      ]),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: BigText(value,
              size: 28, color: Theme.of(context).colorScheme.primary),
        ),
      ]);
}

class _GearLine extends ConsumerWidget {
  const _GearLine(this.routeId);
  final String routeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final owned =
        ref.watch(ownedEquipmentProvider).valueOrNull ?? const <String>{};
    final items =
        ref.watch(checklistProvider(routeId)).valueOrNull ?? const <RequiredItem>[];
    if (items.isEmpty) return const SizedBox.shrink();
    final have = items.where((i) => owned.contains(i.id)).length;
    final complete = have == items.length;
    return InkWell(
      key: const Key('today_gear'),
      borderRadius: BorderRadius.circular(14),
      onTap: () => openScreen(context, EquipmentScreen(routeId: routeId)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          Icon(complete ? Icons.check_circle : Icons.backpack_outlined,
              color: complete ? AppColors.emerald : AppColors.warning),
          const SizedBox(width: 10),
          Expanded(
              child: Text(t('today.gear',
                  {'n': '$have', 'all': '${items.length}'}))),
          const Icon(Icons.chevron_right),
        ]),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.color, this.label);
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(8, 5, 10, 5),
        decoration: BoxDecoration(
          color: const Color(0xD90D0B0A),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
            ),
          ),
          const SizedBox(width: 6),
          Text(label,
              style: const TextStyle(
                  color: AppColors.cream,
                  fontSize: 12,
                  fontWeight: FontWeight.w700)),
        ]),
      );
}
