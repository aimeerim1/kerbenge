import 'dart:math' as math;

/// Kyrgyzstan is UTC+6 all year round.
DateTime toKyrgyzTime(DateTime t) => t.toUtc().add(const Duration(hours: 6));

enum WeatherKind { clear, cloudy, fog, rain, snow, thunder }

/// Groups WMO weather codes used by Open-Meteo.
WeatherKind kindOfCode(int code) {
  if (code <= 1) return WeatherKind.clear;
  if (code <= 3) return WeatherKind.cloudy;
  if (code == 45 || code == 48) return WeatherKind.fog;
  if (code >= 95) return WeatherKind.thunder;
  if ((code >= 71 && code <= 77) || code == 85 || code == 86) {
    return WeatherKind.snow;
  }
  return WeatherKind.rain;
}

class HourPoint {
  const HourPoint({
    required this.time,
    required this.tempC,
    required this.precipMm,
    required this.windKmh,
    required this.code,
  });

  /// UTC.
  final DateTime time;
  final double tempC;
  final double precipMm;
  final double windKmh;
  final int code;

  Map<String, dynamic> toJson() => {
        't': time.millisecondsSinceEpoch,
        'c': tempC,
        'p': precipMm,
        'w': windKmh,
        'k': code,
      };

  factory HourPoint.fromJson(Map<String, dynamic> j) => HourPoint(
        time: DateTime.fromMillisecondsSinceEpoch(j['t'] as int, isUtc: true),
        tempC: (j['c'] as num).toDouble(),
        precipMm: (j['p'] as num).toDouble(),
        windKmh: (j['w'] as num).toDouble(),
        code: j['k'] as int,
      );
}

/// Worst values expected over a period.
class WeatherExtremes {
  const WeatherExtremes({
    required this.minTempC,
    required this.maxWindKmh,
    required this.totalPrecipMm,
    required this.thunder,
  });

  final double minTempC;
  final double maxWindKmh;
  final double totalPrecipMm;
  final bool thunder;
}

class WeatherSnapshot {
  const WeatherSnapshot({
    required this.fetchedAt,
    required this.current,
    required this.hours,
    this.sunrise,
    this.sunset,
    this.fromCache = false,
  });

  /// Older data is shown with a warning.
  static const staleAfter = Duration(hours: 6);

  final DateTime fetchedAt;
  final HourPoint current;
  final List<HourPoint> hours;
  final DateTime? sunrise;
  final DateTime? sunset;
  final bool fromCache;

  bool isStale(DateTime now) => now.difference(fetchedAt) > staleAfter;

  List<HourPoint> next24h(DateTime now) => hours
      .where((h) =>
          h.time.isAfter(now.subtract(const Duration(hours: 1))) &&
          h.time.isBefore(now.add(const Duration(hours: 24))))
      .toList();

  /// Null when the saved forecast no longer covers at least the next 6 hours.
  WeatherExtremes? extremes(DateTime now) {
    final list = next24h(now);
    if (list.length < 6) return null;
    return WeatherExtremes(
      minTempC: list.map((h) => h.tempC).reduce(math.min),
      maxWindKmh: list.map((h) => h.windKmh).reduce(math.max),
      totalPrecipMm: list.fold(0.0, (s, h) => s + h.precipMm),
      thunder: list.any((h) => kindOfCode(h.code) == WeatherKind.thunder),
    );
  }

  WeatherSnapshot asCached() => WeatherSnapshot(
        fetchedAt: fetchedAt,
        current: current,
        hours: hours,
        sunrise: sunrise,
        sunset: sunset,
        fromCache: true,
      );

  Map<String, dynamic> toJson() => {
        'fetchedAt': fetchedAt.millisecondsSinceEpoch,
        'current': current.toJson(),
        'hours': hours.map((h) => h.toJson()).toList(),
        'sunrise': sunrise?.millisecondsSinceEpoch,
        'sunset': sunset?.millisecondsSinceEpoch,
      };

  factory WeatherSnapshot.fromJson(Map<String, dynamic> j) {
    DateTime? time(Object? v) => v == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(v as int, isUtc: true);
    return WeatherSnapshot(
      fetchedAt: time(j['fetchedAt'])!,
      current: HourPoint.fromJson(j['current'] as Map<String, dynamic>),
      hours: (j['hours'] as List)
          .map((h) => HourPoint.fromJson(h as Map<String, dynamic>))
          .toList(),
      sunrise: time(j['sunrise']),
      sunset: time(j['sunset']),
    );
  }
}
