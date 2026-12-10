import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/ui.dart';
import '../../equipment/data/equipment_repository.dart';
import '../../equipment/domain/equipment_engine.dart';
import '../../equipment/presentation/equipment_screen.dart';
import '../../localization/localization.dart';
import '../../maps/presentation/download_map_button.dart';
import '../../maps/presentation/map_screen.dart';
import '../../packages/presentation/package_screen.dart';
import '../../risk_assessment/application/risk_providers.dart';
import '../../risk_assessment/domain/risk_engine.dart';
import '../../risk_assessment/presentation/risk_screen.dart';
import '../../weather/presentation/weather_card.dart';
import '../data/route_repository.dart';
import '../domain/mountain_route.dart';
import 'elevation_chart.dart';

class RouteDetailScreen extends ConsumerWidget {
  const RouteDetailScreen({super.key, required this.routeId});
  final String routeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final value = ref.watch(routeByIdProvider(routeId));
    return Scaffold(
      appBar: AppBar(title: Text(value.valueOrNull?.name.of(t.lang) ?? '')),
      body: AsyncBody<MountainRoute>(
        value: value,
        onRetry: () => ref.invalidate(routeByIdProvider(routeId)),
        builder: (route) => _Body(route),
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
      if (context.mounted) {
        await openScreen(context, MapScreen(route: route));
      }
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        MountainArt(seed: route.id, height: 180),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SizedBox(height: 16),
            if (notice != null)
              NoticeBox('${notice.text.of(t.lang)} (${notice.source})',
                  color: AppColors.emergency, icon: Icons.block),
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
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const Key('start_trip'),
                onPressed: closed ? null : startTrip,
                icon: const Icon(Icons.hiking),
                label: Text(t(closed ? 'risk.closed' : 'route.start')),
              ),
            ),
          ]),
        ),
      ],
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
