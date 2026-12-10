import 'dart:math' as math;

import '../../routes/domain/mountain_route.dart';

/// Area to download for a route.
class OfflineArea {
  const OfflineArea({
    required this.south,
    required this.west,
    required this.north,
    required this.east,
    required this.minZoom,
    required this.maxZoom,
  });

  final double south;
  final double west;
  final double north;
  final double east;
  final int minZoom;
  final int maxZoom;

  int get tileCount {
    var total = 0;
    for (var z = minZoom; z <= maxZoom; z++) {
      final xs = _x(east, z) - _x(west, z) + 1;
      final ys = _y(south, z) - _y(north, z) + 1;
      total += xs * ys;
    }
    return total;
  }

  static int _x(double lng, int z) =>
      ((lng + 180) / 360 * math.pow(2, z)).floor();

  static int _y(double lat, int z) {
    final r = lat * math.pi / 180;
    return ((1 - math.log(math.tan(r) + 1 / math.cos(r)) / math.pi) /
            2 *
            math.pow(2, z))
        .floor();
  }
}

/// OpenFreeMap allows offline downloads of up to 3000 tiles and 50 MB each.
/// We stay well below: part of the tiles comes from a second (relief) source.
const int maxOfflineTiles = 1500;

/// Plans the most detailed area that fits the provider's limit.
OfflineArea planOfflineArea(MountainRoute route) {
  const pad = 0.03; // about 3 km around the route
  final lats = route.points.map((p) => p.lat);
  final lngs = route.points.map((p) => p.lng);
  OfflineArea at(int maxZoom) => OfflineArea(
        south: lats.reduce(math.min) - pad,
        west: lngs.reduce(math.min) - pad,
        north: lats.reduce(math.max) + pad,
        east: lngs.reduce(math.max) + pad,
        minZoom: 7,
        maxZoom: maxZoom,
      );

  var zoom = 14;
  while (zoom > 9 && at(zoom).tileCount > maxOfflineTiles) {
    zoom--;
  }
  return at(zoom);
}
