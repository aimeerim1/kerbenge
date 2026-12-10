import 'dart:math' as math;

double _rad(double deg) => deg * math.pi / 180;

/// Metres between two points (haversine).
double distanceM(double lat1, double lng1, double lat2, double lng2) {
  final a = math.pow(math.sin(_rad(lat2 - lat1) / 2), 2) +
      math.cos(_rad(lat1)) *
          math.cos(_rad(lat2)) *
          math.pow(math.sin(_rad(lng2 - lng1) / 2), 2);
  return 2 * 6371000 * math.asin(math.min(1, math.sqrt(a)));
}

class SunTimes {
  const SunTimes(this.sunrise, this.sunset);

  /// UTC.
  final DateTime sunrise;
  final DateTime sunset;
}

/// Sunrise and sunset of the day that contains [moment] at this place.
/// Works offline. Null near the poles, where the sun may not rise or set.
SunTimes? sunTimes(double lat, double lng, DateTime moment) {
  // Local solar noon of that day keeps the date right in any time zone.
  final solar = moment.toUtc().add(Duration(minutes: (lng * 4).round()));
  final noon = DateTime.utc(solar.year, solar.month, solar.day, 12)
      .subtract(Duration(minutes: (lng * 4).round()));

  const dayMs = 86400000;
  final d = noon.millisecondsSinceEpoch / dayMs - 0.5 + 2440588 - 2451545;
  final lw = _rad(-lng);
  final phi = _rad(lat);
  final n = (d - 0.0009 - lw / (2 * math.pi)).round();

  final ds = 0.0009 + lw / (2 * math.pi) + n;
  final m = _rad(357.5291 + 0.98560028 * ds);
  final c = _rad(1.9148 * math.sin(m) +
      0.02 * math.sin(2 * m) +
      0.0003 * math.sin(3 * m));
  final l = m + c + _rad(102.9372) + math.pi;
  final dec = math.asin(math.sin(l) * math.sin(_rad(23.4397)));
  double transit(double x) =>
      2451545 + x + 0.0053 * math.sin(m) - 0.0069 * math.sin(2 * l);

  final cosW = (math.sin(_rad(-0.833)) - math.sin(phi) * math.sin(dec)) /
      (math.cos(phi) * math.cos(dec));
  if (cosW < -1 || cosW > 1) return null;
  final jNoon = transit(ds);
  final jSet =
      transit(0.0009 + (math.acos(cosW) + lw) / (2 * math.pi) + n);
  final jRise = jNoon - (jSet - jNoon);
  DateTime date(double j) => DateTime.fromMillisecondsSinceEpoch(
      ((j + 0.5 - 2440588) * dayMs).round(),
      isUtc: true);
  return SunTimes(date(jRise), date(jSet));
}
