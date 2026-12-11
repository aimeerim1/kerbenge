import '../../../core/utils/geo.dart';
import '../../safe_return/domain/safe_return.dart';

class TrackPoint {
  const TrackPoint({
    required this.lat,
    required this.lng,
    required this.time,
    required this.accuracyM,
    this.altitudeM,
  });

  final double lat;
  final double lng;
  final DateTime time;
  final double accuracyM;
  final double? altitudeM;

  double distanceTo(TrackPoint o) => distanceM(lat, lng, o.lat, o.lng);
}

/// A finished hike.
class TripSummary {
  const TripSummary(this.id, this.routeId, this.startedAt, this.distanceM,
      {this.maxAltitudeM});
  final String id;
  final String routeId;
  final DateTime startedAt;
  final double distanceM;

  /// The highest point that GPS recorded on this hike, if it gave altitude.
  final double? maxAltitudeM;
}

/// The hike that is going on now.
class Trip {
  const Trip({
    required this.id,
    required this.routeId,
    required this.startedAt,
    this.points = const [],
    this.distanceM = 0,
    this.paused = false,
    this.turnIndex,
    this.startBattery,
    this.gpsLost = false,
    this.ignoredTurnWarning = false,
  });

  /// Farther than this from the recorded path is a deviation.
  static const deviationLimitM = 80.0;

  /// Less accurate positions are ignored.
  static const maxErrorM = 40.0;

  final String id;
  final String routeId;
  final DateTime startedAt;
  final List<TrackPoint> points;
  final double distanceM;
  final bool paused;

  /// Number of points recorded before turning back; null on the way out.
  final int? turnIndex;
  final int? startBattery;
  final bool gpsLost;
  final bool ignoredTurnWarning;

  bool get returning => turnIndex != null;
  TrackPoint? get last => points.isEmpty ? null : points.last;

  /// The path that leads back to the start.
  List<TrackPoint> get pathBack =>
      turnIndex == null ? points : points.sublist(0, turnIndex);

  Trip copyWith({
    List<TrackPoint>? points,
    double? distanceM,
    bool? paused,
    int? turnIndex,
    bool? gpsLost,
    bool? ignoredTurnWarning,
  }) =>
      Trip(
        id: id,
        routeId: routeId,
        startedAt: startedAt,
        startBattery: startBattery,
        points: points ?? this.points,
        distanceM: distanceM ?? this.distanceM,
        paused: paused ?? this.paused,
        turnIndex: turnIndex ?? this.turnIndex,
        gpsLost: gpsLost ?? this.gpsLost,
        ignoredTurnWarning: ignoredTurnWarning ?? this.ignoredTurnWarning,
      );

  /// Adds a GPS position, or returns the same trip if it is unusable.
  Trip add(TrackPoint p) {
    if (paused || p.accuracyM > maxErrorM) return this;
    final prev = last;
    if (prev == null) return copyWith(points: [p], gpsLost: false);
    final step = prev.distanceTo(p);
    if (step < 5) return gpsLost ? copyWith(gpsLost: false) : this;
    final seconds = p.time.difference(prev.time).inSeconds;
    // Faster than 30 km/h on foot is a GPS jump.
    if (seconds > 0 && step / seconds > 8.3) return this;
    return copyWith(
        points: [...points, p], distanceM: distanceM + step, gpsLost: false);
  }

  int get _nearestIndex {
    final path = pathBack;
    final here = last;
    if (here == null || path.isEmpty) return 0;
    var best = 0;
    for (var i = 1; i < path.length; i++) {
      if (path[i].distanceTo(here) < path[best].distanceTo(here)) best = i;
    }
    return best;
  }

  /// Metres from the recorded path; 0 on the way out.
  double get deviationM {
    final here = last;
    if (!returning || here == null || pathBack.isEmpty) return 0;
    return pathBack[_nearestIndex].distanceTo(here);
  }

  bool get deviated => deviationM > deviationLimitM;

  /// Metres left along the recorded path to the start.
  double get remainingBackM {
    if (!returning) return distanceM;
    final path = pathBack;
    if (path.isEmpty) return 0;
    var sum = deviationM;
    for (var i = _nearestIndex; i > 0; i--) {
      sum += path[i].distanceTo(path[i - 1]);
    }
    return sum;
  }

  /// Climbing on the way back: the descents of the way out.
  double get climbBackM {
    final path = pathBack;
    if (path.isEmpty) return 0;
    final end = returning ? _nearestIndex : path.length - 1;
    double? level;
    var climb = 0.0;
    for (var i = 0; i <= end; i++) {
      final a = path[i].altitudeM;
      if (a == null) continue;
      level ??= a;
      // GPS altitude is noisy, so small changes are skipped.
      if (a <= level - 10) climb += level - a;
      if ((a - level).abs() >= 10) level = a;
    }
    return climb;
  }

  /// Null until there is enough data.
  double? measuredSpeedKmh(DateTime now) {
    final minutes = now.difference(startedAt).inMinutes;
    if (minutes < 15 || distanceM < 300) return null;
    return distanceM / 1000 / (minutes / 60);
  }

  ReturnForecast forecast(DateTime now, DateTime sunset) => forecastReturn(
        now: now,
        sunset: sunset,
        distanceBackKm: remainingBackM / 1000,
        climbBackM: climbBackM,
        measuredSpeedKmh: measuredSpeedKmh(now),
      );
}
