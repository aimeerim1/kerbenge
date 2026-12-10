import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/ui.dart';
import '../../localization/localization.dart';
import '../../routes/data/route_repository.dart';
import '../../routes/domain/mountain_route.dart';
import '../data/trip_controller.dart';
import '../domain/trip.dart';

class TripsScreen extends ConsumerWidget {
  const TripsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final names = {
      for (final r
          in ref.watch(routesProvider).valueOrNull ?? const <MountainRoute>[])
        r.id: r.name.of(t.lang),
    };
    return Scaffold(
      appBar: AppBar(title: Text(t('trips.title'))),
      body: AsyncBody<List<TripSummary>>(
        value: ref.watch(tripHistoryProvider),
        onRetry: () => ref.invalidate(tripHistoryProvider),
        builder: (trips) => trips.isEmpty
            ? EmptyState(icon: Icons.hiking, text: t('trips.empty'))
            : ListView(padding: const EdgeInsets.all(20), children: [
                for (final trip in trips)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: AppCard(
                      child: Row(children: [
                        Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(names[trip.routeId] ?? trip.routeId,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleLarge),
                                Text(formatDateTime(trip.startedAt)),
                              ]),
                        ),
                        BigText(
                            t('unit.km', {
                              'n':
                                  (trip.distanceM / 1000).toStringAsFixed(1),
                            }),
                            size: 28),
                      ]),
                    ),
                  ),
              ]),
      ),
    );
  }
}
