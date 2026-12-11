import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/location/location_service.dart';
import '../../../core/network/connectivity_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/ui.dart';
import '../../localization/localization.dart';
import '../../maps/presentation/offline_maps_screen.dart';
import '../../navigation/data/trip_controller.dart';
import '../../navigation/presentation/hike_screen.dart';
import '../../profile/data/profile_repository.dart';
import '../../risk_assessment/application/risk_providers.dart';
import '../../routes/data/route_repository.dart';
import '../../routes/domain/mountain_route.dart';
import '../../routes/presentation/route_detail_screen.dart';
import '../../weather/data/weather_repository.dart';
import '../../weather/presentation/weather_card.dart';
import 'app_shell.dart';
import 'today_hero.dart';
import 'today_route_card.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final profile = ref.watch(profileProvider).valueOrNull;
    final routes = ref.watch(routesProvider);
    final name = profile?.name.trim() ?? '';

    final hiking = ref.watch(tripProvider).valueOrNull != null;
    final featuredRouteId = ref.watch(todayRouteProvider);

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(onlineProvider);
        ref.invalidate(weatherProvider(featuredRouteId));
        await ref.read(weatherProvider(featuredRouteId).future);
      },
      child: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          AsyncBody<List<MountainRoute>>(
            value: routes,
            onRetry: () => ref.invalidate(routesProvider),
            skeletonHeight: 470,
            builder: (list) => TodayHero(routes: list),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
          const SizedBox(height: 16),
          const TodayRouteCard(),
          const SizedBox(height: 16),
          if (hiking) ...[
            FilledButton.icon(
              onPressed: () => openScreen(context, const HikeScreen()),
              icon: const Icon(Icons.hiking),
              label: Text(t('hike.open')),
            ),
            const SizedBox(height: 12),
          ],
          Text(
            name.isEmpty
                ? t('home.hello')
                : t('home.hello_name', {'name': name}),
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 8),
          const _StatusChips(),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => openScreen(context, const OfflineMapsScreen()),
            icon: const Icon(Icons.download_for_offline_outlined),
            label: Text(t('home.offline_maps')),
          ),
          if (profile != null && profile.fillNeeded) ...[
            const SizedBox(height: 14),
            AppCard(
              onTap: () => ref.read(tabProvider.notifier).state = 4,
              child: Row(children: [
                const Icon(Icons.assignment_ind_outlined),
                const SizedBox(width: 12),
                Expanded(child: Text(t('home.fill_profile'))),
                const Icon(Icons.chevron_right),
              ]),
            ),
          ],
          SectionTitle(t('home.warnings')),
          const _Warnings(),
          SectionTitle(t('home.weather')),
          WeatherCard(routeId: featuredRouteId, showRouteName: true),
          SectionTitle(t('home.popular')),
          AsyncBody<List<MountainRoute>>(
            value: routes,
            onRetry: () => ref.invalidate(routesProvider),
            skeletonHeight: 264,
            builder: (list) => SizedBox(
              height: 264,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: list.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (_, i) => _RouteTile(list[i]),
              ),
            ),
          ),
          SectionTitle(t('home.recommended')),
          const _Recommended(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusChips extends ConsumerWidget {
  const _StatusChips();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final online = ref.watch(onlineProvider).valueOrNull;
    final location = ref.watch(locationProvider);

    final error = location.error;
    final String locationText;
    if (location.isLoading) {
      locationText = t('loc.searching');
    } else if (error is LocationException) {
      locationText = t('loc.${error.problem.name}');
    } else {
      locationText = location.valueOrNull?.coordinates ?? t('loc.show');
    }

    return Wrap(spacing: 8, runSpacing: 4, children: [
      Chip(
        avatar: Icon(
          online == false ? Icons.cloud_off : Icons.cloud_done_outlined,
          size: 18,
          color: online == false ? AppColors.warning : AppColors.emerald,
        ),
        label: Text(t(online == null
            ? 'net.checking'
            : online
                ? 'net.online'
                : 'net.offline')),
      ),
      ActionChip(
        avatar: const Icon(Icons.my_location, size: 18),
        label: Text(locationText),
        onPressed: location.isLoading
            ? null
            : () => ref.read(locationProvider.notifier).refresh(),
      ),
    ]);
  }
}

class _Warnings extends ConsumerWidget {
  const _Warnings();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final featuredRouteId = ref.watch(todayRouteProvider);
    return AsyncBody<RiskView>(
      value: ref.watch(riskProvider(featuredRouteId)),
      onRetry: () => ref.invalidate(riskProvider(featuredRouteId)),
      builder: (view) {
        final name = view.route.name.of(t.lang);
        final warnings = view.assessment.criticalWarnings;
        if (warnings.isEmpty) {
          return NoticeBox(t('home.no_warnings', {'route': name}),
              color: AppColors.mountainBlue, icon: Icons.info_outline);
        }
        return Column(children: [
          for (final w in warnings)
            NoticeBox('$name: ${t.note(w)}', color: AppColors.emergency),
        ]);
      },
    );
  }
}

class _Recommended extends ConsumerWidget {
  const _Recommended();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final featuredRouteId = ref.watch(todayRouteProvider);
    return AsyncBody<RiskView>(
      value: ref.watch(riskProvider(featuredRouteId)),
      onRetry: () => ref.invalidate(riskProvider(featuredRouteId)),
      builder: (view) {
        if (view.alternatives.isEmpty) {
          return NoticeBox(t('home.no_recommended'),
              color: AppColors.mountainBlue, icon: Icons.info_outline);
        }
        return Column(children: [
          for (final r in view.alternatives)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AppCard(
                onTap: () =>
                    openScreen(context, RouteDetailScreen(routeId: r.id)),
                child: Row(children: [
                  const Icon(Icons.terrain),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(r.name.of(t.lang),
                              style: Theme.of(context).textTheme.titleMedium),
                          Text(
                              '${r.region.of(t.lang)}, ${t('diff.${r.difficulty.name}')}'),
                        ]),
                  ),
                  const Icon(Icons.chevron_right),
                ]),
              ),
            ),
        ]);
      },
    );
  }
}

class _RouteTile extends ConsumerWidget {
  const _RouteTile(this.route);
  final MountainRoute route;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    return SizedBox(
      width: 220,
      child: Card(
        child: InkWell(
          onTap: () =>
              openScreen(context, RouteDetailScreen(routeId: route.id)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            MountainArt(seed: route.id, height: 120),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(route.name.of(t.lang),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text(
                        '${t('unit.km', {'n': formatNumber(route.distanceKm)})}  ·  ${t('unit.m', {'n': '${route.maxAltitudeM}'})}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis),
                    Text(t('diff.${route.difficulty.name}'), maxLines: 1),
                  ]),
            ),
          ]),
        ),
      ),
    );
  }
}
