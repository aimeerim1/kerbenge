import 'dart:math' as math;

import '../../../core/utils/geo.dart';
import '../../routes/domain/mountain_route.dart';

/// SafeReturn: will the tourist be back before dark? Local and approximate.
/// Walking speed and climbing rate follow Naismith's rule, made slower.

/// Spare time that must remain before sunset.
const Duration darkReserve = Duration(minutes: 30);

const double defaultSpeedKmh = 3.5;
const double climbMetresPerHour = 500;

Duration _hours(double h) => Duration(seconds: (h * 3600).round());

/// Walking time, without long stops.
Duration walkingTime(double km, double climbM,
        [double speedKmh = defaultSpeedKmh]) =>
    _hours(km / speedKmh + climbM / climbMetresPerHour);

/// The light that a hike can use: the rest of today or, after dark, tomorrow.
class Daylight {
  const Daylight(this.start, this.sunset, {required this.now});

  final DateTime start;
  final DateTime sunset;

  /// False when [start] is a future sunrise.
  final bool now;

  Duration get left => sunset.difference(start);
}

Daylight? nextDaylight(double lat, double lng, DateTime now) {
  final today = sunTimes(lat, lng, now);
  if (today == null) return null;
  if (now.isBefore(today.sunrise)) {
    return Daylight(today.sunrise, today.sunset, now: false);
  }
  if (now.isBefore(today.sunset)) {
    return Daylight(now, today.sunset, now: true);
  }
  final next = sunTimes(lat, lng, now.add(const Duration(days: 1)));
  return next == null
      ? null
      : Daylight(next.sunrise, next.sunset, now: false);
}

/// Plan of a one-day hike that starts at [start].
class DayPlan {
  DayPlan(MountainRoute route, this.start, this.sunset)
      : total = walkingTime(route.distanceKm, route.gainM.toDouble(), 4);

  final DateTime start;
  final DateTime sunset;
  final Duration total;

  DateTime get home => start.add(total);

  DateTime get turn =>
      start.add(Duration(minutes: (total.inMinutes * 0.55).round()));

  /// Negative when the tourist would come back after sunset.
  Duration get reserve => sunset.difference(home);

  DateTime get latestStart => sunset.subtract(total).subtract(darkReserve);

  bool get inTime => reserve >= darkReserve;
}

class ReturnForecast {
  const ReturnForecast({
    required this.back,
    required this.home,
    required this.turnBy,
    required this.reserve,
  });

  /// Time needed to walk back from here.
  final Duration back;

  /// When the tourist is back, if they turn around now.
  final DateTime home;

  /// The latest moment to turn around.
  final DateTime turnBy;

  /// Light that remains after coming back. Negative means after dark.
  final Duration reserve;

  bool get afterDark => reserve.isNegative;
}

/// [climbBackM] is the climbing on the way back.
ReturnForecast forecastReturn({
  required DateTime now,
  required DateTime sunset,
  required double distanceBackKm,
  required double climbBackM,
  double? measuredSpeedKmh,
}) {
  // A measured speed outside these limits is a GPS error or a long rest.
  final speed = (measuredSpeedKmh ?? defaultSpeedKmh).clamp(1.5, 4.5);
  final back = walkingTime(
      math.max(0, distanceBackKm), math.max(0, climbBackM), speed.toDouble());
  final home = now.add(back);
  return ReturnForecast(
    back: back,
    home: home,
    turnBy: sunset.subtract(back).subtract(darkReserve),
    reserve: sunset.difference(home),
  );
}
