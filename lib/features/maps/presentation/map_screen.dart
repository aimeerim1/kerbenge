import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/location/location_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/ui.dart';
import '../../emergency/presentation/sos_screen.dart';
import '../../localization/localization.dart';
import '../../routes/domain/mountain_route.dart';
import 'route_map.dart';

/// The map during a hike, with the coordinates and the SOS button at hand.
class MapScreen extends ConsumerWidget {
  const MapScreen({super.key, required this.route});
  final MountainRoute route;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final fix = ref.watch(locationProvider).valueOrNull;
    return Scaffold(
      appBar: AppBar(
        title: Text(route.name.of(t.lang)),
        actions: [
          IconButton(
            tooltip: 'SOS',
            color: AppColors.emergency,
            onPressed: () => openScreen(context, const SosScreen()),
            icon: const Icon(Icons.sos),
          ),
        ],
      ),
      body: Column(children: [
        Expanded(child: RouteMap(routes: [route], focus: route)),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Text(fix == null
                ? t('map.press_locate')
                : '${fix.coordinates}  (±${fix.accuracyM.round()} m, ${formatTime(fix.time.toLocal())})'),
          ),
        ),
      ]),
    );
  }
}
