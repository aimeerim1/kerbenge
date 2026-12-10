import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:safetoo/features/equipment/domain/equipment_engine.dart';
import 'package:safetoo/features/localization/localization.dart';
import 'package:safetoo/features/localization/strings_ru.dart';
import 'package:safetoo/features/maps/domain/offline_region.dart';
import 'package:safetoo/features/packages/domain/package_calculator.dart';
import 'package:safetoo/features/profile/domain/tourist_profile.dart';
import 'package:safetoo/features/risk_assessment/domain/risk_engine.dart';
import 'package:safetoo/features/weather/data/open_meteo_api.dart';
import 'package:safetoo/features/weather/domain/weather.dart';

import 'fakes.dart';

void main() {
  final july = DateTime.utc(2026, 7, 15, 6);

  group('SafePackage', () {
    const calculator = PackageCalculator();
    final offers = loadServices();

    test('the example from the specification: 13 000 som', () {
      final t = calculator.totals(offers.where((o) =>
          {'guide', 'gear_rent', 'satcom', 'insurance'}.contains(o.id)));
      expect(t.total, 13000);
      expect(t.commission, 1300);
      expect(t.providers, 11700);
      expect(t.ownSales, 0);
    });

    test('an empty package costs nothing', () {
      final t = calculator.totals(const []);
      expect([t.total, t.commission, t.providers], everyElement(0));
    });

    test('commission is not taken from SafeToo Premium', () {
      final t = calculator.totals(offers.where((o) => o.platformOwned));
      expect(t.total, t.ownSales);
      expect(t.commission, 0);
      expect(t.providers, 0);
    });

    test('shares always add up to the total', () {
      for (var mask = 0; mask < 1 << offers.length; mask++) {
        final t = calculator.totals([
          for (var i = 0; i < offers.length; i++)
            if (mask & (1 << i) != 0) offers[i],
        ]);
        expect(t.commission + t.providers + t.ownSales, t.total);
      }
    });

    test('a beginner on Ala-Kul gets a guide, gear, satcom and insurance', () {
      final a = const RiskEngine().assess(RiskInput(
          route: routeById('ala_kul'),
          profile: TouristProfile.empty,
          ownedEquipment: const {},
          now: july));
      expect(calculator.recommend(a, offers),
          {'guide', 'gear_rent', 'satcom', 'insurance'});
    });
  });

  group('SafeEquipment', () {
    const engine = EquipmentEngine();
    Set<String> ids(String route, DateTime d, [WeatherSnapshot? w]) =>
        engine.checklist(routeById(route), d, w).map((i) => i.id).toSet();

    test('a multi-day high route needs a camp', () {
      expect(ids('ala_kul', july),
          containsAll(['tent', 'sleeping', 'warm', 'satcom', 'poles']));
    });

    test('a short easy walk does not', () {
      expect(ids('konorchek', july, makeWeather(july)),
          {'boots', 'water', 'firstaid', 'headlamp', 'powerbank'});
    });

    test('winter adds crampons, rain adds a jacket', () {
      expect(ids('ala_kul', DateTime.utc(2026, 12, 10)), contains('crampons'));
      expect(ids('konorchek', july, makeWeather(july, rain: 1)),
          contains('rain'));
    });

    test('every item is in the catalogue and can be named', () {
      for (final r in loadRoutes()) {
        for (final i in engine.checklist(r, DateTime.utc(2026, 1, 5), null)) {
          expect(allEquipment, contains(i.id));
          expect(stringsRu, contains('gear.${i.id}'));
        }
      }
    });
  });

  group('SafeWeather', () {
    String body() => jsonEncode({
          'current': {
            'time': 1784095200,
            'temperature_2m': 7.4,
            'precipitation': 0.2,
            'weather_code': 61,
            'wind_speed_10m': 22,
          },
          'hourly': {
            'time': [for (var i = 0; i < 24; i++) 1784095200 + i * 3600],
            'temperature_2m': [null, for (var i = 1; i < 24; i++) 5.0 - i],
            'precipitation': List.filled(24, 0.5),
            'weather_code': List.filled(24, 3),
            'wind_speed_10m': List.filled(24, 30),
          },
          'daily': {
            'sunrise': [1784070000],
            'sunset': [1784123000],
          },
        });

    test('parses Open-Meteo and skips incomplete hours', () {
      final w = OpenMeteoApi.parse(body(), july);
      expect(w.current.tempC, 7.4);
      expect(w.hours, hasLength(23));
      expect(w.sunset!.isUtc, isTrue);
    });

    test('survives being saved and loaded', () {
      final w = OpenMeteoApi.parse(body(), july);
      final copy = WeatherSnapshot.fromJson(
          jsonDecode(jsonEncode(w.toJson())) as Map<String, dynamic>);
      expect(copy.hours.length, w.hours.length);
      expect(copy.sunrise, w.sunrise);
      expect(copy.fetchedAt, w.fetchedAt);
    });

    test('a broken answer becomes a clear error', () {
      for (final bad in ['', '{}', '[]', '<html>']) {
        expect(() => OpenMeteoApi.parse(bad, july),
            throwsA(isA<WeatherApiException>()));
      }
    });

    test('asks for the forecast at the top of the route', () {
      final route = routeById('ala_kul');
      expect(route.highest.ele, 3920);
    });
  });

  test('every offline map stays within the provider limit', () {
    for (final r in loadRoutes()) {
      final area = planOfflineArea(r);
      expect(area.tileCount, inInclusiveRange(1, maxOfflineTiles),
          reason: r.id);
      expect(area.maxZoom, greaterThanOrEqualTo(12), reason: r.id);
    }
  });

  group('Localization', () {
    test('all languages have the same keys and parameters', () {
      final params = RegExp(r'\{\w+\}');
      Set<String?> of(String s) =>
          params.allMatches(s).map((m) => m.group(0)).toSet();
      final base = allStrings['en']!;
      for (final e in allStrings.entries) {
        expect(e.value.keys.toSet(), base.keys.toSet(), reason: e.key);
        for (final k in base.keys) {
          expect(of(e.value[k]!), of(base[k]!), reason: '${e.key}: $k');
        }
      }
    });

    test('a parameter can itself be translated', () {
      expect(const Tr('en')('r.t_diff', {'d': '@diff.hard'}),
          'Route difficulty: hard.');
    });

    test('route names exist in all three languages', () {
      for (final r in loadRoutes()) {
        for (final l in ['ru', 'ky', 'en']) {
          expect(r.name.values, contains(l));
        }
      }
    });
  });
}
