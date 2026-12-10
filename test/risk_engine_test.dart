import 'package:flutter_test/flutter_test.dart';
import 'package:safetoo/features/equipment/domain/equipment_engine.dart';
import 'package:safetoo/features/profile/domain/tourist_profile.dart';
import 'package:safetoo/features/risk_assessment/domain/risk_engine.dart';
import 'package:safetoo/features/routes/domain/mountain_route.dart';
import 'package:safetoo/features/weather/domain/weather.dart';

import 'fakes.dart';

void main() {
  const engine = RiskEngine();
  final july = DateTime.utc(2026, 7, 15, 6);
  final december = DateTime.utc(2026, 12, 10, 6);

  const expert = TouristProfile(
    name: 'A',
    experience: Experience.experienced,
    fitness: Fitness.high,
    altitude: AltitudeExperience.above3000,
    groupSize: 4,
    contactPhone: '112',
  );

  RiskAssessment assess(
    MountainRoute route, {
    TouristProfile profile = TouristProfile.empty,
    Set<String> owned = const {},
    DateTime? now,
    WeatherSnapshot? weather,
  }) =>
      engine.assess(RiskInput(
        route: route,
        profile: profile,
        ownedEquipment: owned,
        now: now ?? july,
        weather: weather,
      ));

  MountainRoute closedCopy(MountainRoute r) => MountainRoute(
        id: r.id,
        name: r.name,
        region: r.region,
        summary: r.summary,
        distanceKm: r.distanceKm,
        maxAltitudeM: r.maxAltitudeM,
        gainM: r.gainM,
        difficulty: r.difficulty,
        days: r.days,
        coverage: r.coverage,
        hoursToHelp: r.hoursToHelp,
        hazards: r.hazards,
        bestMonths: r.bestMonths,
        points: r.points,
        notice: const OfficialNotice(
            closed: true, text: LocalizedText({'en': 'x'}), source: 'x'),
      );

  Set<String> keys(List<Note> notes) => notes.map((n) => n.key).toSet();

  test('weights add up to 100%', () {
    expect(riskWeights.length, RiskFactor.values.length);
    expect(riskWeights.values.reduce((a, b) => a + b), closeTo(1, 1e-9));
  });

  test('demo scenario: a beginner on Ala-Kul without gear', () {
    final a = assess(routeById('ala_kul'));
    // 0.25*60 + 0.20*83.4 + 0.20*91.5 + 0.15*100 + 0.10*90 + 0.10*80 = 81.98
    expect(a.score, 82);
    expect(a.level, RiskLevel.veryHigh);
    expect(a.recommendGuide, isTrue);
    expect(keys(a.criticalWarnings), containsAll(['crit.beginner', 'crit.gear']));
    expect(a.missing.map((i) => i.id), contains('satcom'));
    expect(a.factors.length, 6);
    expect(a.factors.every((f) => f.notes.isNotEmpty), isTrue);
  });

  test('experience, equipment and good weather lower the score', () {
    final route = routeById('ala_kul');
    final a = assess(route,
        profile: expert,
        owned: allEquipment.toSet(),
        weather: makeWeather(july));
    expect(a.score, lessThan(assess(route).score));
    expect(a.missing, isEmpty);
    expect(a.criticalWarnings, isEmpty);
    expect(a.recommendGuide, isFalse);
  });

  test('an official closure outranks any score', () {
    final a = assess(closedCopy(routeById('konorchek')),
        profile: expert,
        owned: allEquipment.toSet(),
        weather: makeWeather(july));
    expect(a.score, lessThan(50));
    expect(a.level, RiskLevel.closed);
    expect(keys(a.criticalWarnings), contains('crit.closed'));
  });

  test('a critical warning raises the level but not the number', () {
    final route = routeById('konorchek');
    final owned = allEquipment.toSet();
    final a = assess(route,
        profile: expert, owned: owned, weather: makeWeather(july, code: 95));
    expect(RiskEngine.levelOf(a.score).index, lessThan(RiskLevel.high.index));
    expect(a.level, RiskLevel.high);
    expect(keys(a.criticalWarnings), contains('crit.storm'));
  });

  test('out of season gives a critical warning', () {
    final a = assess(routeById('ala_kul'), profile: expert, now: december);
    expect(keys(a.criticalWarnings), contains('crit.season'));
    expect(a.level.index, greaterThanOrEqualTo(RiskLevel.high.index));
  });

  test('missing weather is treated as a risk, not as zero', () {
    final weather = assess(routeById('konorchek'))
        .factors
        .firstWhere((f) => f.factor == RiskFactor.weather);
    expect(weather.value, 60);
    expect(weather.notes.single.key, 'r.w_unknown');
  });

  test('old weather is marked as stale', () {
    final a = assess(routeById('konorchek'),
        weather: makeWeather(july,
            fetchedAt: july.subtract(const Duration(hours: 7))));
    expect(a.weatherStale, isTrue);
    expect(keys(a.recommendations), contains('rec.weather'));
  });

  test('a forecast that has run out is ignored', () {
    final old = july.subtract(const Duration(days: 3));
    final a = assess(routeById('konorchek'), weather: makeWeather(old));
    expect(
        a.factors.firstWhere((f) => f.factor == RiskFactor.weather).value, 60);
  });

  test('a guide lowers the experience factor', () {
    double experience(bool guide) => assess(routeById('ala_kul'),
            profile: TouristProfile(hasGuide: guide))
        .factors
        .firstWhere((f) => f.factor == RiskFactor.experience)
        .value;
    expect(experience(true), lessThan(experience(false)));
  });

  test('level boundaries', () {
    expect(RiskEngine.levelOf(24), RiskLevel.low);
    expect(RiskEngine.levelOf(25), RiskLevel.moderate);
    expect(RiskEngine.levelOf(50), RiskLevel.high);
    expect(RiskEngine.levelOf(75), RiskLevel.veryHigh);
  });

  test('every score stays between 0 and 100', () {
    for (final route in loadRoutes()) {
      for (final e in Experience.values) {
        for (final w in [
          null,
          makeWeather(july, temp: -50, wind: 200, rain: 99, code: 99),
          makeWeather(july),
        ]) {
          final a = assess(route,
              profile: TouristProfile(experience: e), weather: w);
          expect(a.score, inInclusiveRange(0, 100));
          for (final f in a.factors) {
            expect(f.value, inInclusiveRange(0, 100));
          }
        }
      }
    }
  });

  test('alternatives are in season, less risky and exclude the route', () {
    final x = RiskInput(
        route: routeById('ala_kul'),
        profile: TouristProfile.empty,
        ownedEquipment: const {},
        now: july);
    final found = engine.alternatives(x, loadRoutes());
    expect(found, hasLength(2));
    for (final r in found) {
      expect(r.id, isNot('ala_kul'));
      expect(r.inSeason(july), isTrue);
      expect(assess(r).score, lessThan(assess(x.route).score));
    }
  });
}
