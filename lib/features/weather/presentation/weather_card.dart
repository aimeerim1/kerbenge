import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/ui.dart';
import '../../localization/localization.dart';
import '../../routes/data/route_repository.dart';
import '../data/weather_repository.dart';
import '../domain/weather.dart';

IconData _icon(WeatherKind k) => switch (k) {
      WeatherKind.clear => Icons.wb_sunny_outlined,
      WeatherKind.cloudy => Icons.cloud_outlined,
      WeatherKind.fog => Icons.foggy,
      WeatherKind.rain => Icons.water_drop_outlined,
      WeatherKind.snow => Icons.ac_unit,
      WeatherKind.thunder => Icons.thunderstorm_outlined,
    };

/// SafeWeather: the forecast for the highest point of a route.
class WeatherCard extends ConsumerWidget {
  const WeatherCard(
      {super.key, required this.routeId, this.showRouteName = false});
  final String routeId;
  final bool showRouteName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final route = ref.watch(routeByIdProvider(routeId)).valueOrNull;
    return AsyncBody<WeatherSnapshot?>(
      value: ref.watch(weatherProvider(routeId)),
      onRetry: () => ref.invalidate(weatherProvider(routeId)),
      skeletonHeight: 180,
      builder: (w) {
        if (w == null) {
          return AppCard(
            child: EmptyState(
              icon: Icons.cloud_off,
              text: t('weather.none'),
              action: OutlinedButton(
                onPressed: () => ref.invalidate(weatherProvider(routeId)),
                child: Text(t('common.retry')),
              ),
            ),
          );
        }
        final now = DateTime.now();
        final kind = kindOfCode(w.current.code);
        final text = Theme.of(context).textTheme;
        return AppCard(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (showRouteName && route != null)
              Text(route.name.of(t.lang), style: text.titleMedium),
            if (route != null)
              Text(t('weather.at_altitude', {'m': '${route.maxAltitudeM}'}),
                  style: text.bodySmall),
            const SizedBox(height: 8),
            Row(children: [
              Icon(_icon(kind), size: 42),
              const SizedBox(width: 12),
              Text('${w.current.tempC.round()}°C', style: text.headlineMedium),
              const SizedBox(width: 12),
              Expanded(child: Text(t('weather.${kind.name}'))),
            ]),
            const SizedBox(height: 8),
            Text(
                '${t('weather.wind', {'n': '${w.current.windKmh.round()}'})}  ·  ${t('weather.rain', {'n': w.current.precipMm.toStringAsFixed(1)})}'),
            if (w.sunrise != null && w.sunset != null)
              Text(t('weather.sun', {
                'a': formatTime(toKyrgyzTime(w.sunrise!)),
                'b': formatTime(toKyrgyzTime(w.sunset!)),
              })),
            const SizedBox(height: 12),
            SizedBox(
              height: 84,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final h in w.next24h(now))
                  Padding(
                    padding: const EdgeInsets.only(right: 18),
                    child: Column(children: [
                      Text(formatTime(toKyrgyzTime(h.time)),
                          style: text.bodySmall),
                      const SizedBox(height: 4),
                      Icon(_icon(kindOfCode(h.code)), size: 22),
                      const SizedBox(height: 4),
                      Text('${h.tempC.round()}°'),
                    ]),
                  ),
              ]),
            ),
            const SizedBox(height: 8),
            if (w.isStale(now))
              NoticeBox(t('weather.stale'))
            else if (w.fromCache)
              NoticeBox(t('weather.cached')),
            Text(
                '${t('weather.updated', {'d': formatDateTime(w.fetchedAt.toLocal())})}  ·  Open-Meteo.com',
                style: text.bodySmall),
          ]),
        );
      },
    );
  }
}
