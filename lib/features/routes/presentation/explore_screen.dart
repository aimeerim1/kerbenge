import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/ui.dart';
import '../../localization/localization.dart';
import '../../maps/presentation/route_map.dart';
import '../data/route_repository.dart';
import '../domain/mountain_route.dart';
import 'route_detail_screen.dart';

class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key});

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  bool _map = false;
  Difficulty? _filter;

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
        child: SegmentedButton<bool>(
          segments: [
            ButtonSegment(
                value: false,
                icon: const Icon(Icons.list),
                label: Text(t('explore.list'))),
            ButtonSegment(
                value: true,
                icon: const Icon(Icons.map_outlined),
                label: Text(t('explore.map'))),
          ],
          selected: {_map},
          onSelectionChanged: (s) => setState(() => _map = s.first),
        ),
      ),
      Expanded(
        child: AsyncBody<List<MountainRoute>>(
          value: ref.watch(routesProvider),
          onRetry: () => ref.invalidate(routesProvider),
          builder: (routes) => _map
              ? RouteMap(
                  routes: routes,
                  onRouteTap: (id) =>
                      openScreen(context, RouteDetailScreen(routeId: id)),
                )
              : _list(t, routes),
        ),
      ),
    ]);
  }

  Widget _list(Tr t, List<MountainRoute> all) {
    final routes = _filter == null
        ? all
        : all.where((r) => r.difficulty == _filter).toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
      children: [
        Wrap(spacing: 8, children: [
          for (final d in <Difficulty?>[
            null,
            Difficulty.easy,
            Difficulty.moderate,
            Difficulty.hard,
          ])
            ChoiceChip(
              label: Text(t(d == null ? 'explore.all' : 'diff.${d.name}')),
              selected: _filter == d,
              onSelected: (_) => setState(() => _filter = d),
            ),
        ]),
        const SizedBox(height: 12),
        if (routes.isEmpty)
          EmptyState(icon: Icons.search_off, text: t('explore.empty')),
        for (final r in routes)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: _RouteCard(route: r),
          ),
      ],
    );
  }
}

class _RouteCard extends ConsumerWidget {
  const _RouteCard({required this.route});
  final MountainRoute route;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    return Card(
      child: InkWell(
        onTap: () => openScreen(context, RouteDetailScreen(routeId: route.id)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          MountainArt(seed: route.id, height: 180, credit: true),
          Padding(
            padding: const EdgeInsets.all(16),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: Text(route.name.of(t.lang),
                      style: Theme.of(context).textTheme.titleLarge),
                ),
                const DemoBadge(),
              ]),
              Text(route.region.of(t.lang)),
              const SizedBox(height: 8),
              Text([
                t('diff.${route.difficulty.name}'),
                t('unit.km', {'n': formatNumber(route.distanceKm)}),
                t('unit.m', {'n': '${route.maxAltitudeM}'}),
                t('unit.days', {'n': '${route.days}'}),
              ].join('  ·  ')),
            ]),
          ),
        ]),
      ),
    );
  }
}
