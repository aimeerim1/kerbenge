import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;

import '../../../core/location/location_service.dart';
import '../../../core/network/connectivity_service.dart';
import '../../../core/widgets/ui.dart';
import '../../community/data/hazard_reports.dart';
import '../../community/domain/hazard.dart';
import '../../localization/localization.dart';
import '../../navigation/domain/trip.dart';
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

/// False in widget tests, where the native map cannot run.
final mapsEnabledProvider = Provider<bool>((ref) => true);

/// A camera that fits the whole route into a view of [size].
ml.CameraPosition fitRoute(MountainRoute route, Size size) {
  final lats = route.points.map((p) => p.lat);
  final lngs = route.points.map((p) => p.lng);
  final south = lats.reduce(math.min), north = lats.reduce(math.max);
  final west = lngs.reduce(math.min), east = lngs.reduce(math.max);
  // Web Mercator: 0 at the top of the world, 1 at the bottom.
  double y(double lat) {
    final s = math.sin(lat * math.pi / 180);
    return 0.5 - math.log((1 + s) / (1 - s)) / (4 * math.pi);
  }

  double log2(double v) => math.log(v) / math.ln2;
  final dx = (east - west) / 360;
  final dy = (y(south) - y(north)).abs();
  var zoom = 14.0;
  if (dx > 0) zoom = math.min(zoom, log2(size.width * 0.7 / (256 * dx)));
  if (dy > 0) zoom = math.min(zoom, log2(size.height * 0.6 / (256 * dy)));
  return ml.CameraPosition(
    target: ml.LatLng((south + north) / 2, (west + east) / 2),
    zoom: zoom.clamp(5.0, 15.0).toDouble(),
  );
}

/// A smooth line through the route's points (Catmull-Rom). It only makes the
/// scheme easier to read: it does not add knowledge of the real trail.
List<ml.LatLng> smoothRoute(MountainRoute route, {int steps = 8}) {
  final p = route.points;
  if (p.length < 3) return [for (final x in p) ml.LatLng(x.lat, x.lng)];
  final out = <ml.LatLng>[];
  for (var i = 0; i < p.length - 1; i++) {
    final p0 = p[i == 0 ? 0 : i - 1], p1 = p[i], p2 = p[i + 1];
    final p3 = p[i + 2 < p.length ? i + 2 : p.length - 1];
    for (var s = 0; s < steps; s++) {
      final t = s / steps, t2 = t * t, t3 = t2 * t;
      double f(double a, double b, double c, double d) =>
          0.5 *
          (2 * b +
              (c - a) * t +
              (2 * a - 5 * b + 4 * c - d) * t2 +
              (3 * b - a - 3 * c + d) * t3);
      out.add(ml.LatLng(f(p0.lat, p1.lat, p2.lat, p3.lat),
          f(p0.lng, p1.lng, p2.lng, p3.lng)));
    }
  }
  out.add(ml.LatLng(p.last.lat, p.last.lng));
  return out;
}

class RouteMap extends ConsumerStatefulWidget {
  const RouteMap({
    super.key,
    required this.routes,
    this.focus,
    this.onRouteTap,
    this.track = const [],
    this.topInset = 12,
    this.interactive = true,
    this.hazardFilter = const HazardFilter(),
    this.onHazardTap,
    this.onMapTap,
    this.picked,
    this.initialTarget,
    this.initialZoom = 12,
  });

  final List<MountainRoute> routes;

  /// Draws the scheme of this route and centres the map on it.
  final MountainRoute? focus;
  final void Function(String routeId)? onRouteTap;

  /// The path recorded during the hike.
  final List<TrackPoint> track;
  final double topInset;

  /// False for a small preview inside a scrolling page: no gestures and no
  /// location button.
  final bool interactive;

  /// Which SafeCrowd reports to draw.
  final HazardFilter hazardFilter;
  final void Function(String reportId)? onHazardTap;

  /// For choosing a point by hand.
  final void Function(double lat, double lng)? onMapTap;
  final ({double lat, double lng})? picked;

  /// Used when there is no [focus] route.
  final ({double lat, double lng})? initialTarget;
  final double initialZoom;

  @override
  ConsumerState<RouteMap> createState() => _RouteMapState();
}

class _RouteMapState extends ConsumerState<RouteMap> {
  ml.MapLibreMapController? _controller;
  final Map<String, String> _routeByCircle = {};
  final Map<String, String> _routeBySymbol = {};
  final Map<String, String> _hazardByCircle = {};
  List<ml.Circle> _hazardCircles = [];
  ml.Circle? _pickedCircle;
  bool _hazardsDrawing = false;
  ml.Line? _track;
  bool _styleReady = false;
  bool _drawing = false;

  @override
  void didUpdateWidget(RouteMap old) {
    super.didUpdateWidget(old);
    if (widget.track.length != old.track.length) _drawTrack();
    if (!identical(widget.hazardFilter, old.hazardFilter)) _drawHazards();
    if (widget.picked != old.picked) _drawPicked();
  }

  /// Colour by category, size by the reporter's severity; resolved reports
  /// are faint and examples have an ochre ring.
  Future<void> _drawHazards() async {
    final c = _controller;
    if (c == null || !_styleReady || _hazardsDrawing) return;
    _hazardsDrawing = true;
    try {
      if (_hazardCircles.isNotEmpty) await c.removeCircles(_hazardCircles);
      _hazardCircles = [];
      _hazardByCircle.clear();
      final reports = await ref.read(hazardReportsProvider.future);
      final now = DateTime.now();
      final shown = [
        for (final h in reports)
          if (widget.hazardFilter.accepts(h, now)) h,
      ];
      if (shown.isEmpty) return;
      final circles = await c.addCircles([
        for (final h in shown)
          ml.CircleOptions(
            geometry: ml.LatLng(h.lat, h.lng),
            circleRadius: switch (h.severity) {
              Severity.low => 8,
              Severity.medium => 10,
              Severity.high => 12,
            },
            circleColor: h.category.hex,
            circleOpacity: h.active ? 0.95 : 0.4,
            circleStrokeColor: h.isDemo ? '#D9A441' : '#FFFFFF',
            circleStrokeWidth: 3,
          ),
      ]);
      _hazardCircles = circles;
      for (var i = 0; i < circles.length && i < shown.length; i++) {
        _hazardByCircle[circles[i].id] = shown[i].id;
      }
    } catch (e) {
      debugPrint('Hazards were not drawn: $e');
    } finally {
      _hazardsDrawing = false;
    }
  }

  Future<void> _drawPicked() async {
    final c = _controller;
    if (c == null || !_styleReady) return;
    try {
      final old = _pickedCircle;
      _pickedCircle = null;
      if (old != null) await c.removeCircle(old);
      final p = widget.picked;
      if (p == null) return;
      _pickedCircle = await c.addCircle(ml.CircleOptions(
        geometry: ml.LatLng(p.lat, p.lng),
        circleRadius: 12,
        circleColor: '#FF5B37',
        circleStrokeColor: '#FFFFFF',
        circleStrokeWidth: 4,
      ));
    } catch (e) {
      debugPrint('Point was not drawn: $e');
    }
  }

  Future<void> _drawTrack() async {
    final c = _controller;
    if (c == null || !_styleReady || _drawing) return;
    if (widget.track.length < 2) return;
    _drawing = true;
    try {
      final count = widget.track.length;
      final options = ml.LineOptions(
        geometry: [for (final p in widget.track) ml.LatLng(p.lat, p.lng)],
        lineColor: '#FF5B37',
        lineWidth: 5,
      );
      final line = _track;
      if (line == null) {
        _track = await c.addLine(options);
      } else {
        await c.updateLine(line, options);
      }
      if (mounted && count != widget.track.length) {
        Future.microtask(_drawTrack); // A new point came meanwhile.
      }
    } catch (e) {
      debugPrint('Track was not drawn: $e');
    } finally {
      _drawing = false;
    }
  }

  /// Draws "▲ name / height" as a picture, so that it needs no map fonts and
  /// works offline too.
  Future<Uint8List> _peakLabel(MountainRoute r, double ratio) async {
    final t = ref.read(trProvider);
    final s = ratio;
    final title = TextPainter(
      text: TextSpan(
        text: r.name.of(t.lang),
        style: TextStyle(
            fontFamily: 'Golos',
            fontSize: 13 * s,
            fontWeight: FontWeight.w700,
            color: const Color(0xFFF7EFEA)),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: 170 * s);
    final sub = TextPainter(
      text: TextSpan(
        text: '▲ ${t('unit.m', {'n': groupDigits(r.maxAltitudeM)})}',
        style: TextStyle(
            fontFamily: 'Golos',
            fontSize: 11 * s,
            fontWeight: FontWeight.w600,
            color: const Color(0xFFFFE2B8)),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final pad = 7 * s, icon = 24 * s, tail = 8 * s;
    final w = pad + icon + 7 * s + math.max(title.width, sub.width) + pad * 1.6;
    final h = pad * 2 + title.height + sub.height;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final fill = Paint()..color = const Color(0xF01C1416);
    final body = RRect.fromLTRBR(0, 0, w, h, Radius.circular(h / 2));
    canvas.drawRRect(body, fill);
    canvas.drawRRect(
        body,
        Paint()
          ..color = const Color(0xFFD9A441)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5 * s);
    canvas.drawPath(
        Path()
          ..moveTo(w / 2 - tail, h - 1)
          ..lineTo(w / 2, h + tail)
          ..lineTo(w / 2 + tail, h - 1)
          ..close(),
        fill);
    final c = Offset(pad + icon / 2, h / 2);
    canvas.drawCircle(c, icon / 2, Paint()..color = const Color(0xFFFF5B37));
    final peak = Path()
      ..moveTo(c.dx - icon * 0.32, c.dy + icon * 0.2)
      ..lineTo(c.dx - icon * 0.08, c.dy - icon * 0.08)
      ..lineTo(c.dx + icon * 0.02, c.dy + icon * 0.04)
      ..lineTo(c.dx + icon * 0.12, c.dy - icon * 0.24)
      ..lineTo(c.dx + icon * 0.34, c.dy + icon * 0.2)
      ..close();
    canvas.drawPath(peak, Paint()..color = const Color(0xFF1C0B06));
    title.paint(canvas, Offset(pad + icon + 7 * s, pad));
    sub.paint(canvas, Offset(pad + icon + 7 * s, pad + title.height));
    final image = await recorder
        .endRecording()
        .toImage(w.ceil(), (h + tail + 1).ceil());
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    return png!.buffer.asUint8List();
  }

  Future<void> _addPeakLabel(
      ml.MapLibreMapController c, MountainRoute r) async {
    final ratio = MediaQuery.maybeDevicePixelRatioOf(context) ?? 2.0;
    final name = 'peak_${r.id}_${ref.read(trProvider).lang}';
    await c.addImage(name, await _peakLabel(r, ratio));
    final symbol = await c.addSymbol(ml.SymbolOptions(
      geometry: ml.LatLng(r.highest.lat, r.highest.lng),
      iconImage: name,
      iconAnchor: 'bottom',
    ));
    _routeBySymbol[symbol.id] = r.id;
  }

  void _onCreated(ml.MapLibreMapController controller) {
    _controller = controller;
    controller.onSymbolTapped.add((symbol) {
      final id = _routeBySymbol[symbol.id];
      if (id != null) widget.onRouteTap?.call(id);
    });
    controller.onCircleTapped.add((circle) {
      final id = _routeByCircle[circle.id];
      if (id != null) widget.onRouteTap?.call(id);
      final hazard = _hazardByCircle[circle.id];
      if (hazard != null) widget.onHazardTap?.call(hazard);
    });
  }

  Future<void> _onStyleLoaded() async {
    final c = _controller;
    if (c == null) return;
    _track = null;
    try {
      final focus = widget.focus;
      if (focus != null) {
        final line = smoothRoute(focus);
        await c.addLine(ml.LineOptions(
          geometry: line,
          lineColor: '#1C0B06',
          lineWidth: 10,
          lineOpacity: 0.35,
          lineBlur: 2,
        ));
        await c.addLine(ml.LineOptions(
          geometry: line,
          lineColor: '#FFFFFF',
          lineWidth: 8,
        ));
        await c.addLine(ml.LineOptions(
          geometry: line,
          lineColor: '#FF5B37',
          lineWidth: 5,
        ));
        // The start; the summit gets its name label below.
        await c.addCircle(ml.CircleOptions(
          geometry: ml.LatLng(focus.start.lat, focus.start.lng),
          circleRadius: 11,
          circleColor: '#FF5B37',
          circleStrokeColor: '#FFFFFF',
          circleStrokeWidth: 3,
        ));
        await _addPeakLabel(c, focus);
      } else {
        // A label with the mountain's name on each summit instead of a dot.
        await c.setSymbolIconAllowOverlap(true);
        await c.setSymbolIconIgnorePlacement(true);
        for (final r in widget.routes) {
          await _addPeakLabel(c, r);
        }
      }
    } catch (e) {
      // The map may have been closed while the markers were being added.
      debugPrint('Markers were not added: $e');
    }
    _styleReady = true;
    _hazardCircles = [];
    _pickedCircle = null;
    if (mounted) await _drawHazards();
    if (mounted) await _drawPicked();
    if (mounted) await _drawTrack();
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
    final hasFix = ref.watch(locationProvider).valueOrNull != null ||
        widget.track.isNotEmpty;
    final focus = widget.focus;
    ref.listen(hazardReportsProvider, (_, _) => _drawHazards());
    final target = widget.initialTarget;
    if (!ref.watch(mapsEnabledProvider)) {
      return const ColoredBox(color: Color(0xFF3B3440));
    }

    return AsyncBody<String>(
      value: ref.watch(mapStyleProvider),
      onRetry: () => ref.invalidate(mapStyleProvider),
      skeletonHeight: 300,
      builder: (style) => LayoutBuilder(builder: (context, box) => Stack(children: [
        Positioned.fill(
          child: ml.MapLibreMap(
            key: ValueKey(style),
            styleString: style,
            initialCameraPosition: focus != null
                ? fitRoute(focus, box.biggest)
                : target != null
                    ? ml.CameraPosition(
                        target: ml.LatLng(target.lat, target.lng),
                        zoom: widget.initialZoom)
                    : const ml.CameraPosition(
                        target: ml.LatLng(41.4, 74.8), zoom: 5.4),
            onMapClick: widget.onMapTap == null
                ? null
                : (_, latLng) =>
                    widget.onMapTap!(latLng.latitude, latLng.longitude),
            rotateGesturesEnabled: widget.interactive,
            scrollGesturesEnabled: widget.interactive,
            zoomGesturesEnabled: widget.interactive,
            tiltGesturesEnabled: widget.interactive,
            myLocationEnabled: hasFix,
            onMapCreated: _onCreated,
            onStyleLoadedCallback: _onStyleLoaded,
          ),
        ),
        Positioned(
          left: 12,
          right: 12,
          top: widget.topInset,
          child: Column(children: [
            if (focus != null && widget.interactive)
              _MapNote(t('map.scheme_only'), Icons.warning_amber_rounded),
            if (style == fallbackStyleAsset)
              _MapNote(t('map.no_tiles'), Icons.cloud_off),
          ]),
        ),
        if (widget.interactive) Positioned(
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
      ])),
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
