import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;

import '../../../core/location/location_service.dart';
import '../../../core/network/connectivity_service.dart';
import '../../../core/widgets/ui.dart';
import '../../localization/localization.dart';
import '../../routes/domain/mountain_route.dart';
import '../data/offline_map_service.dart';

/// The real style when it can be loaded (online, or saved with an offline
/// map); otherwise a plain background, so that GPS and the route scheme still
/// show.
final mapStyleProvider = FutureProvider.autoDispose<String>((ref) async {
  Set<String> saved;
  try {
    saved = await ref.watch(downloadedMapsProvider.future);
  } catch (_) {
    saved = const {};
  }
  if (saved.isNotEmpty) return onlineStyleUrl;
  final online = await ref.watch(connectivityServiceProvider).isOnline();
  return online ? onlineStyleUrl : fallbackStyleAsset;
});

class RouteMap extends ConsumerStatefulWidget {
  const RouteMap({
    super.key,
    required this.routes,
    this.focus,
    this.onRouteTap,
  });

  final List<MountainRoute> routes;

  /// Draws the scheme of this route and centres the map on it.
  final MountainRoute? focus;
  final void Function(String routeId)? onRouteTap;

  @override
  ConsumerState<RouteMap> createState() => _RouteMapState();
}

class _RouteMapState extends ConsumerState<RouteMap> {
  ml.MapLibreMapController? _controller;
  final Map<String, String> _routeByCircle = {};

  void _onCreated(ml.MapLibreMapController controller) {
    _controller = controller;
    controller.onCircleTapped.add((circle) {
      final id = _routeByCircle[circle.id];
      if (id != null) widget.onRouteTap?.call(id);
    });
  }

  Future<void> _onStyleLoaded() async {
    final c = _controller;
    if (c == null) return;
    try {
      final focus = widget.focus;
      if (focus != null) {
        await c.addLine(ml.LineOptions(
          geometry: [for (final p in focus.points) ml.LatLng(p.lat, p.lng)],
          lineColor: '#F59E0B',
          lineWidth: 3,
          lineOpacity: 0.8,
        ));
        for (final p in focus.points) {
          await c.addCircle(ml.CircleOptions(
            geometry: ml.LatLng(p.lat, p.lng),
            circleRadius: 5,
            circleColor: '#FFFFFF',
            circleStrokeColor: '#F59E0B',
            circleStrokeWidth: 2,
          ));
        }
      } else {
        for (final r in widget.routes) {
          final circle = await c.addCircle(ml.CircleOptions(
            geometry: ml.LatLng(r.start.lat, r.start.lng),
            circleRadius: 11,
            circleColor: '#173F35',
            circleStrokeColor: '#FFFFFF',
            circleStrokeWidth: 3,
          ));
          _routeByCircle[circle.id] = r.id;
        }
      }
    } catch (e) {
      // The map may have been closed while the markers were being added.
      debugPrint('Markers were not added: $e');
    }
  }

  Future<void> _goToMe() async {
    final t = ref.read(trProvider);
    await ref.read(locationProvider.notifier).refresh();
    if (!mounted) return;
    final location = ref.read(locationProvider);
    final fix = location.valueOrNull;
    final error = location.error;
    if (error is LocationException) {
      showMessage(context, t('loc.${error.problem.name}'));
    } else if (fix != null) {
      await _controller?.animateCamera(
          ml.CameraUpdate.newLatLngZoom(ml.LatLng(fix.lat, fix.lng), 13));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final hasFix = ref.watch(locationProvider).valueOrNull != null;
    final focus = widget.focus;

    return AsyncBody<String>(
      value: ref.watch(mapStyleProvider),
      onRetry: () => ref.invalidate(mapStyleProvider),
      skeletonHeight: 300,
      builder: (style) => Stack(children: [
        Positioned.fill(
          child: ml.MapLibreMap(
            key: ValueKey(style),
            styleString: style,
            initialCameraPosition: ml.CameraPosition(
              target: focus == null
                  ? const ml.LatLng(41.4, 74.8)
                  : ml.LatLng(focus.highest.lat, focus.highest.lng),
              zoom: focus == null ? 5.4 : 10.5,
            ),
            myLocationEnabled: hasFix,
            onMapCreated: _onCreated,
            onStyleLoadedCallback: _onStyleLoaded,
          ),
        ),
        Positioned(
          left: 12,
          right: 12,
          top: 12,
          child: Column(children: [
            if (focus != null)
              _MapNote(t('map.scheme_only'), Icons.warning_amber_rounded),
            if (style == fallbackStyleAsset)
              _MapNote(t('map.no_tiles'), Icons.cloud_off),
          ]),
        ),
        Positioned(
          right: 16,
          bottom: 48,
          child: FloatingActionButton(
            heroTag: null,
            tooltip: t('loc.show'),
            onPressed: _goToMe,
            child: const Icon(Icons.my_location),
          ),
        ),
        Positioned(
          left: 0,
          bottom: 0,
          child: Container(
            color: Colors.white70,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            child: const Text('OpenFreeMap © OpenMapTiles © OpenStreetMap',
                style: TextStyle(fontSize: 10, color: Colors.black87)),
          ),
        ),
      ]),
    );
  }
}

class _MapNote extends StatelessWidget {
  const _MapNote(this.text, this.icon);
  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(children: [
            Icon(icon, size: 20),
            const SizedBox(width: 8),
            Expanded(child: Text(text)),
          ]),
        ),
      );
}
