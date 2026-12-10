import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../routes/domain/mountain_route.dart';
import '../domain/weather.dart';

class WeatherApiException implements Exception {
  const WeatherApiException(this.message);
  final String message;

  @override
  String toString() => 'WeatherApiException: $message';
}

/// Client of https://open-meteo.com (no API key). The free tier is for
/// non-commercial use: a commercial release needs a paid plan.
class OpenMeteoApi {
  OpenMeteoApi(this._client);

  final http.Client _client;

  static const _fields =
      'temperature_2m,precipitation,weather_code,wind_speed_10m';

  /// Asks for the forecast at the highest point of the route, because that is
  /// where conditions are worst.
  Uri uriFor(MountainRoute route) =>
      Uri.https('api.open-meteo.com', '/v1/forecast', {
        'latitude': '${route.highest.lat}',
        'longitude': '${route.highest.lng}',
        'elevation': '${route.maxAltitudeM}',
        'current': _fields,
        'hourly': _fields,
        'daily': 'sunrise,sunset',
        'timezone': 'Asia/Bishkek',
        'timeformat': 'unixtime',
        'forecast_days': '3',
      });

  Future<WeatherSnapshot> fetch(MountainRoute route, DateTime now) async {
    final response =
        await _client.get(uriFor(route)).timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) {
      throw WeatherApiException('HTTP ${response.statusCode}');
    }
    return parse(utf8.decode(response.bodyBytes), now);
  }

  static WeatherSnapshot parse(String body, DateTime now) {
    try {
      final j = jsonDecode(body) as Map<String, dynamic>;
      final cur = j['current'] as Map<String, dynamic>;
      final h = j['hourly'] as Map<String, dynamic>;
      final d = j['daily'] as Map<String, dynamic>?;

      DateTime unix(Object? s) => DateTime.fromMillisecondsSinceEpoch(
          (s! as num).toInt() * 1000,
          isUtc: true);
      double number(Object? v) => (v! as num).toDouble();

      final times = h['time'] as List;
      final temps = h['temperature_2m'] as List;
      final rain = h['precipitation'] as List;
      final codes = h['weather_code'] as List;
      final winds = h['wind_speed_10m'] as List;

      final hours = <HourPoint>[];
      for (var i = 0; i < times.length; i++) {
        // Skip incomplete hours instead of inventing values.
        if (temps[i] == null ||
            rain[i] == null ||
            codes[i] == null ||
            winds[i] == null) {
          continue;
        }
        hours.add(HourPoint(
          time: unix(times[i]),
          tempC: number(temps[i]),
          precipMm: number(rain[i]),
          windKmh: number(winds[i]),
          code: (codes[i] as num).toInt(),
        ));
      }

      DateTime? firstDay(String key) {
        final list = d?[key] as List?;
        return list == null || list.isEmpty ? null : unix(list.first);
      }

      return WeatherSnapshot(
        fetchedAt: now.toUtc(),
        current: HourPoint(
          time: unix(cur['time']),
          tempC: number(cur['temperature_2m']),
          precipMm: number(cur['precipitation']),
          windKmh: number(cur['wind_speed_10m']),
          code: (cur['weather_code'] as num).toInt(),
        ),
        hours: hours,
        sunrise: firstDay('sunrise'),
        sunset: firstDay('sunset'),
      );
    } on WeatherApiException {
      rethrow;
    } catch (e) {
      throw WeatherApiException('Unexpected response: $e');
    }
  }
}
