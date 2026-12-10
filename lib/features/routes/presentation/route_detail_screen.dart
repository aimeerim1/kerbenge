import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/location/location_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/ui.dart';
import '../../battery/domain/safe_battery.dart';
import '../../emergency/presentation/sos_screen.dart';
import '../../equipment/data/equipment_repository.dart';
import '../../equipment/domain/equipment_engine.dart';
import '../../equipment/presentation/equipment_screen.dart';
import '../../localization/localization.dart';
import '../../maps/presentation/download_map_button.dart';
import '../../navigation/data/trip_controller.dart';
import '../../navigation/presentation/hike_screen.dart';
import '../../packages/presentation/package_screen.dart';
import '../../risk_assessment/application/risk_providers.dart';
import '../../risk_assessment/domain/risk_engine.dart';
import '../../risk_assessment/presentation/risk_screen.dart';
import '../../safe_return/domain/safe_return.dart';
import '../../weather/data/weather_repository.dart';
import '../../weather/domain/weather.dart';
import '../../weather/presentation/weather_card.dart';
import '../data/route_repository.dart';
import '../domain/mountain_route.dart';
import 'elevation_chart.dart';

class RouteDetailScreen extends ConsumerWidget {
  const RouteDetailScreen({super.key, required this.routeId});
  final String routeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(routeByIdProvider(routeId));
    final route = value.valueOrNull;
    if (route != null) return _Body(route);
    return Scaffold(
      appBar: AppBar(),
      body: AsyncBody<MountainRoute>(
        value: value,
        onRetry: () => ref.invalidate(routeByIdProvider(routeId)),
        builder: (route) => const SizedBox.shrink(),
      ),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body(this.route);
  final MountainRoute route;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final start = route.start;
    final notice = route.notice;
    final closed = notice?.closed ?? false;

    Future<void> startTrip() async {
      final risk = ref.read(riskProvider(route.id)).valueOrNull?.assessment;
      if (risk != null && risk.level.index >= RiskLevel.high.index) {
        final go = await showDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
            icon: const Icon(Icons.warning_amber_rounded,
                color: AppColors.emergency),
            title: Text(t('risk.${risk.level.name}')),
            content: Text(risk.criticalWarnings.isEmpty
                ? t('route.confirm_start')
                : risk.criticalWarnings.map(t.note).join('\n\n')),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(dialog, true),
                  child: Text(t('route.start_anyway'))),
              FilledButton(
                  onPressed: () => Navigator.pop(dialog, false),
                  child: Text(t('common.cancel'))),
            ],
          ),
        );
        if (go != true) return;
      }
      try {
        if (ref.read(tripProvider).valueOrNull == null) {
          await ref.read(tripProvider.notifier).start(route.id);
        } else if (context.mounted) {
          showMessage(context, t('hike.already'));
        }
        if (context.mounted) await openScreen(context, const HikeScreen());
      } on LocationException catch (e) {
        if (context.mounted) showMessage(context, t('loc.${e.problem.name}'));
      } catch (e) {
        debugPrint('The hike did not start: $e');
        if (context.mounted) showMessage(context, t('common.error'));
      }
    }

    final light = route.days == 1
        ? nextDaylight(start.lat, start.lng, DateTime.now())
        : null;
    final plan =
        light == null ? null : DayPlan(route, light.start, light.sunset);

    return Scaffold(
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (plan != null && plan.latestStart.isAfter(plan.start))
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(t('route.latest', {
                  'x': formatTime(toKyrgyzTime(plan.latestStart)),
                })),
              ),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const Key('start_trip'),
                onPressed: closed ? null : startTrip,
                child: Text(t(closed ? 'risk.closed' : 'route.start')),
              ),
            ),
          ]),
        ),
      ),
      body: ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        _Hero(route),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SizedBox(height: 16),
            if (notice != null)
              NoticeBox('${notice.text.of(t.lang)} (${notice.source})',
                  color: AppColors.emergency, icon: Icons.block),
            if (plan != null) ...[
              _DayBar(plan),
              const SizedBox(height: 16),
            ],
            _PhoneRows(route),
            const SizedBox(height: 16),
            NoticeBox(t('route.demo_data')),
            Text(route.summary.of(t.lang)),
            const SizedBox(height: 16),
            AppCard(
              child: Column(children: [
                _Row(t('route.region'), route.region.of(t.lang)),
                _Row(t('route.distance'),
                    t('unit.km', {'n': formatNumber(route.distanceKm)})),
                _Row(t('route.max_alt'),
                    t('unit.m', {'n': '${route.maxAltitudeM}'})),
                _Row(t('route.gain'), t('unit.m', {'n': '${route.gainM}'})),
                _Row(t('route.difficulty'), t('diff.${route.difficulty.name}')),
                _Row(t('route.duration'),
                    t('unit.days', {'n': '${route.days}'})),
                _Row(t('route.coords'),
                    '${start.lat.toStringAsFixed(3)}, ${start.lng.toStringAsFixed(3)}'),
                _Row(t('route.coverage'), t('cov.${route.coverage.name}')),
              ]),
            ),
            SectionTitle(t('route.risk')),
            _RiskSummary(route.id),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () =>
                    openScreen(context, PackageScreen(routeId: route.id)),
                icon: const Icon(Icons.inventory_2_outlined),
                label: Text(t('pkg.title')),
              ),
            ),
            SectionTitle(t('route.elevation')),
            AppCard(child: ElevationChart(points: route.points)),
            SectionTitle(t('home.weather')),
            WeatherCard(routeId: route.id),
            SectionTitle(t('route.hazards')),
            for (final h in route.hazards) NoticeBox(t('hazard.$h')),
            SectionTitle(t('route.gear')),
            _GearSummary(route.id),
            SectionTitle(t('home.offline_maps')),
            DownloadMapButton(route: route),
            if (route.sources.isNotEmpty) ...[
              SectionTitle(t('route.sources')),
              Text(t('route.sourced', {
                'f': route.sourcedFields
                    .map((f) => t('field.$f'))
                    .join(', '),
              })),
              for (final s in route.sources)
                SelectableText(s,
                    style: Theme.of(context).textTheme.bodySmall),
            ],
          ]),
        ),
      ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text(label)),
          const SizedBox(width: 12),
          Flexible(
            child: Text(value,
                textAlign: TextAlign.end,
                style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
        ]),
      );
}

class _RiskSummary extends ConsumerWidget {
  const _RiskSummary(this.routeId);
  final String routeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    return AsyncBody<RiskView>(
      value: ref.watch(riskProvider(routeId)),
      onRetry: () => ref.invalidate(riskProvider(routeId)),
      builder: (view) {
        final a = view.assessment;
        return AppCard(
          onTap: () => openScreen(context, RiskScreen(routeId: routeId)),
          child: Row(children: [
            Container(
              width: 56,
              height: 56,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: riskColor(a.level), width: 5),
              ),
              child: Text('${a.score}',
                  style: Theme.of(context).textTheme.titleMedium),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t('risk.${a.level.name}'),
                        style: Theme.of(context).textTheme.titleMedium),
                    Text(t('risk.open')),
                  ]),
            ),
            const Icon(Icons.chevron_right),
          ]),
        );
      },
    );
  }
}

class _GearSummary extends ConsumerWidget {
  const _GearSummary(this.routeId);
  final String routeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final owned = ref.watch(ownedEquipmentProvider).valueOrNull ?? const <String>{};
    return AsyncBody<List<RequiredItem>>(
      value: ref.watch(checklistProvider(routeId)),
      onRetry: () => ref.invalidate(checklistProvider(routeId)),
      builder: (items) {
        final have = items.where((i) => owned.contains(i.id)).length;
        return AppCard(
          onTap: () => openScreen(context, EquipmentScreen(routeId: routeId)),
          child: Row(children: [
            const Icon(Icons.backpack_outlined),
            const SizedBox(width: 12),
            Expanded(
                child: Text(t('gear.have',
                    {'n': '$have', 'all': '${items.length}'}))),
            const Icon(Icons.chevron_right),
          ]),
        );
      },
    );
  }
}

class _Hero extends ConsumerWidget {
  const _Hero(this.route);
  final MountainRoute route;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final top = MediaQuery.paddingOf(context).top;
    final surface = Theme.of(context).colorScheme.surface;
    final hours = walkingTime(route.distanceKm, route.gainM.toDouble(), 4);
    return SizedBox(
      height: 400 + top,
      child: Stack(fit: StackFit.expand, children: [
        MountainArt(seed: route.id, height: 400 + top),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const [0.35, 0.95],
              colors: [surface.withValues(alpha: 0), surface],
            ),
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          top: top + 12,
          child: Row(children: [
            IconButton.filled(
              style: IconButton.styleFrom(
                  backgroundColor: const Color(0x99000000),
                  foregroundColor: AppColors.cream),
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.arrow_back_ios_new),
            ),
            const Spacer(),
            SosPill(onPressed: () => openScreen(context, const SosScreen())),
          ]),
        ),
        Positioned(
          left: 20,
          right: 20,
          bottom: 8,
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BigText(route.name.of(t.lang), size: 54),
                const SizedBox(height: 10),
                Wrap(spacing: 22, children: [
                  BigText(t('unit.km', {'n': formatNumber(route.distanceKm)}),
                      size: 25),
                  BigText(t('route.up', {'n': groupDigits(route.gainM)}),
                      size: 25),
                  BigText(
                      route.days > 1
                          ? t('unit.days', {'n': '${route.days}'})
                          : t('route.hours', {'x': formatClock(hours)}),
                      size: 25),
                ]),
              ]),
        ),
      ]),
    );
  }
}

/// Start, turnaround, home and sunset on one bar.
class _DayBar extends ConsumerWidget {
  const _DayBar(this.plan);
  final DayPlan plan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final scheme = Theme.of(context).colorScheme;
    int flex(DateTime a, DateTime b) =>
        b.difference(a).inMinutes.clamp(1, 1440).toInt();
    Widget part(int flex, Color color) => Expanded(
        flex: flex, child: ColoredBox(color: color, child: const SizedBox.expand()));
    Widget mark(DateTime time, String key) => Expanded(
          child: Column(children: [
            Text(formatTime(toKyrgyzTime(time)),
                style: const TextStyle(fontWeight: FontWeight.w700)),
            FittedBox(fit: BoxFit.scaleDown, child: Text(t(key))),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          height: 20,
          child: Row(children: [
            part(flex(plan.start, plan.turn), AppColors.accent),
            const SizedBox(width: 2),
            part(flex(plan.turn, plan.home), const Color(0xFFC94527)),
            if (plan.home.isBefore(plan.sunset))
              part(flex(plan.home, plan.sunset), const Color(0xFF6B5A51)),
            part((flex(plan.start, plan.home) / 5).ceil(), AppColors.night),
          ]),
        ),
      ),
      const SizedBox(height: 8),
      Row(children: [
        mark(plan.start, 'bar.start'),
        mark(plan.turn, 'bar.turn'),
        mark(plan.home, 'bar.home'),
        mark(plan.sunset, 'bar.sunset'),
      ]),
      if (!plan.inTime) ...[
        const SizedBox(height: 10),
        Text(t('today.late'),
            style:
                TextStyle(color: scheme.error, fontWeight: FontWeight.w700)),
      ],
    ]);
  }
}

/// Wind at the top, mobile signal and battery.
class _PhoneRows extends ConsumerWidget {
  const _PhoneRows(this.route);
  final MountainRoute route;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final weather = ref.watch(weatherProvider(route.id)).valueOrNull;
    final level = ref.watch(batteryLevelProvider).valueOrNull;
    final hours =
        walkingTime(route.distanceKm, route.gainM.toDouble(), 4).inMinutes /
            60;
    Widget row(IconData icon, String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(children: [
            Icon(icon, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 14),
            Expanded(child: Text(label)),
            const SizedBox(width: 8),
            Flexible(
              child: Text(value,
                  textAlign: TextAlign.end,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ]),
        );
    final battery = level == null ? null : forecastBattery(level);
    return Column(children: [
      if (weather != null)
        row(
            Icons.air,
            t('route.wind'),
            t('route.wind_value', {
              'n': (weather.current.windKmh / 3.6).toStringAsFixed(0),
            })),
      row(Icons.near_me_outlined, t('route.signal'),
          t('cov.${route.coverage.name}')),
      if (battery != null)
        row(
            Icons.battery_5_bar,
            t('route.battery'),
            t('route.battery_value', {
              'n': '$level',
              'h': battery.hoursLeft.toStringAsFixed(0),
            })),
      if (battery != null && !battery.enoughFor(hours))
        NoticeBox(t(route.days > 1 ? 'battery.multi' : 'battery.short')),
    ]);
  }
}
