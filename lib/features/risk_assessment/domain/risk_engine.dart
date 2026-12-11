import 'dart:math' as math;

import '../../community/domain/hazard.dart';
import '../../equipment/domain/equipment_engine.dart';
import '../../profile/domain/tourist_profile.dart';
import '../../routes/domain/mountain_route.dart';
import '../../weather/domain/weather.dart';

/// SafeRisk: a local rule-based expert system. It needs no internet.
///
/// The index is a DEMONSTRATION value: it is neither a probability of an
/// accident nor a guarantee of safety, and the weights have not been validated
/// by experts.

enum RiskFactor { weather, terrain, experience, equipment, connectivity, remoteness }

/// Ordered from the mildest to the most serious.
enum RiskLevel { low, moderate, high, veryHigh, closed }

const Map<RiskFactor, double> riskWeights = {
  RiskFactor.weather: 0.25,
  RiskFactor.terrain: 0.20,
  RiskFactor.experience: 0.20,
  RiskFactor.equipment: 0.15,
  RiskFactor.connectivity: 0.10,
  RiskFactor.remoteness: 0.10,
};

/// A localizable message: [key] in the language files plus its parameters.
/// A parameter that starts with '@' is itself a localization key.
class Note {
  const Note(this.key, [this.params = const {}]);
  final String key;
  final Map<String, String> params;
}

class FactorResult {
  const FactorResult(this.factor, this.value, this.notes);
  final RiskFactor factor;

  /// 0..100.
  final double value;
  final List<Note> notes;

  double get contribution => value * riskWeights[factor]!;
}

class RiskInput {
  const RiskInput({
    required this.route,
    required this.profile,
    required this.ownedEquipment,
    required this.now,
    this.weather,
    this.hazards = const [],
  });

  final MountainRoute route;
  final TouristProfile profile;
  final Set<String> ownedEquipment;
  final WeatherSnapshot? weather;
  final DateTime now;

  /// SafeCrowd reports near the route. Their absence proves nothing.
  final List<NearbyHazard> hazards;
}

class RiskAssessment {
  const RiskAssessment({
    required this.score,
    required this.level,
    required this.factors,
    required this.criticalWarnings,
    required this.recommendations,
    required this.missing,
    required this.recommendGuide,
    this.weatherUpdatedAt,
    this.weatherStale = false,
  });

  /// 0..100.
  final int score;

  /// Takes the critical warnings into account, so it can be higher than the
  /// score alone suggests.
  final RiskLevel level;
  final List<FactorResult> factors;
  final List<Note> criticalWarnings;
  final List<Note> recommendations;
  final List<RequiredItem> missing;
  final bool recommendGuide;
  final DateTime? weatherUpdatedAt;
  final bool weatherStale;
}

class RiskEngine {
  const RiskEngine([this._equipment = const EquipmentEngine()]);

  final EquipmentEngine _equipment;

  RiskAssessment assess(RiskInput x) {
    final required = _equipment.checklist(x.route, x.now, x.weather);
    final missing = _equipment.missing(required, x.ownedEquipment);

    final factors = [
      _weather(x),
      _terrain(x.route, x.hazards, x.now),
      _experience(x.profile, x.route),
      _gear(required, missing),
      _connectivity(x.route, x.ownedEquipment),
      _remoteness(x.route),
    ];
    final score = factors
        .fold(0.0, (sum, f) => sum + f.contribution)
        .round()
        .clamp(0, 100);

    final critical = _critical(x, missing);
    final closed = x.route.notice?.closed ?? false;
    var level = levelOf(score);
    if (critical.isNotEmpty && level.index < RiskLevel.high.index) {
      level = RiskLevel.high;
    }
    // An official closure always outranks the number.
    if (closed) level = RiskLevel.closed;

    final recommendGuide = !x.profile.hasGuide &&
        (x.route.difficulty.index >= Difficulty.hard.index ||
            level.index >= RiskLevel.high.index) &&
        x.profile.experience != Experience.experienced;

    return RiskAssessment(
      score: score,
      level: level,
      factors: factors,
      criticalWarnings: critical,
      recommendations: _recommendations(x, missing, recommendGuide),
      missing: missing,
      recommendGuide: recommendGuide,
      weatherUpdatedAt: x.weather?.fetchedAt,
      weatherStale: x.weather?.isStale(x.now) ?? false,
    );
  }

  static RiskLevel levelOf(int score) {
    if (score < 25) return RiskLevel.low;
    if (score < 50) return RiskLevel.moderate;
    if (score < 75) return RiskLevel.high;
    return RiskLevel.veryHigh;
  }

  /// Up to [limit] routes that score lower than this one, safest first.
  /// All routes are compared without weather, so that the comparison is fair.
  List<MountainRoute> alternatives(
    RiskInput x,
    List<MountainRoute> all, {
    int limit = 2,
  }) {
    RiskAssessment withoutWeather(MountainRoute route) => assess(RiskInput(
          route: route,
          profile: x.profile,
          ownedEquipment: x.ownedEquipment,
          now: x.now,
        ));
    final currentScore = withoutWeather(x.route).score;
    final options = <(MountainRoute, RiskAssessment)>[];
    for (final route in all) {
      if (route.id == x.route.id || !route.inSeason(x.now)) continue;
      final a = withoutWeather(route);
      if (a.level != RiskLevel.closed && a.score < currentScore) {
        options.add((route, a));
      }
    }
    options.sort((a, b) => a.$2.score.compareTo(b.$2.score));
    return options.take(limit).map((o) => o.$1).toList();
  }

  /// Linear scale: [from] gives 0, [to] gives 100. Also works when from > to.
  static double _scale(double v, double from, double to) =>
      ((v - from) / (to - from) * 100).clamp(0, 100).toDouble();

  FactorResult _weather(RiskInput x) {
    final w = x.weather?.extremes(x.now);
    if (w == null) {
      // Unknown is not safe: use a raised value instead of zero.
      return const FactorResult(
          RiskFactor.weather, 60, [Note('r.w_unknown')]);
    }
    final cold = _scale(w.minTempC, 5, -15);
    final wind = _scale(w.maxWindKmh, 15, 60);
    final rain = _scale(w.totalPrecipMm, 0, 20);
    final storm = w.thunder ? 100.0 : 0.0;
    final value = [cold, wind, rain, storm].reduce(math.max);

    final notes = [
      if (cold >= 25) Note('r.w_cold', {'t': w.minTempC.round().toString()}),
      if (wind >= 25) Note('r.w_wind', {'w': w.maxWindKmh.round().toString()}),
      if (rain >= 25) Note('r.w_rain', {'p': w.totalPrecipMm.toStringAsFixed(1)}),
      if (w.thunder) const Note('r.w_storm'),
      if (x.weather!.isStale(x.now)) const Note('r.w_stale'),
    ];
    return FactorResult(RiskFactor.weather, value,
        notes.isEmpty ? const [Note('r.w_ok')] : notes);
  }

  /// Extra terrain risk from tourists' reports: worse, better confirmed and
  /// fresher reports count more. Examples (DEMO) never count.
  static double crowdRisk(List<NearbyHazard> hazards, DateTime now) {
    var sum = 0.0;
    for (final h in hazards) {
      final r = h.report;
      if (r.isDemo || !r.active) continue;
      final severity = switch (r.severity) {
        Severity.low => 6.0,
        Severity.medium => 12.0,
        Severity.high => 22.0,
      };
      final trust = switch (r.verification) {
        Verification.verified => 1.2,
        Verification.communityConfirmed => 1.0,
        _ => 0.6,
      };
      final age = h.ageDays(now);
      final fresh = age <= 3 ? 1.0 : (age <= 14 ? 0.7 : 0.4);
      sum += severity * trust * fresh;
    }
    return math.min(sum, 40);
  }

  FactorResult _terrain(
      MountainRoute r, List<NearbyHazard> hazards, DateTime now) {
    final real = [
      for (final h in hazards)
        if (!h.report.isDemo && h.report.active) h,
    ];
    final crowd = crowdRisk(real, now);
    final difficulty = switch (r.difficulty) {
      Difficulty.easy => 15.0,
      Difficulty.moderate => 40.0,
      Difficulty.hard => 70.0,
      Difficulty.extreme => 95.0,
    };
    final altitude = _scale(r.maxAltitudeM.toDouble(), 1500, 4000);
    return FactorResult(
        RiskFactor.terrain,
        math.min(100, (difficulty + altitude) / 2 + crowd).toDouble(), [
      Note('r.t_diff', {'d': '@diff.${r.difficulty.name}'}),
      Note('r.t_alt', {'m': '${r.maxAltitudeM}'}),
      if (real.isNotEmpty)
        Note('r.t_crowd', {
          'n': '${real.length}',
          'm': '${real.first.distanceM.round()}',
        }),
    ]);
  }

  FactorResult _experience(TouristProfile p, MountainRoute r) {
    final hiking = switch (p.experience) {
      Experience.beginner => 85.0,
      Experience.intermediate => 40.0,
      Experience.experienced => 10.0,
    };
    final fitness = switch (p.fitness) {
      Fitness.low => 90.0,
      Fitness.medium => 45.0,
      Fitness.high => 10.0,
    };
    final altitude = switch (p.altitude) {
      AltitudeExperience.none => 100.0,
      AltitudeExperience.upTo3000 => 50.0,
      AltitudeExperience.above3000 => 10.0,
    };
    final altitudeMatters = r.maxAltitudeM > 2500;
    var value = altitudeMatters
        ? hiking * 0.5 + fitness * 0.2 + altitude * 0.3
        : hiking * 0.7 + fitness * 0.3;
    if (p.groupSize <= 1) value += 10;
    if (p.hasGuide) value *= 0.7;

    final notes = [
      if (p.experience == Experience.beginner) const Note('r.e_beginner'),
      if (p.fitness == Fitness.low) const Note('r.e_fitness'),
      if (altitudeMatters && p.altitude == AltitudeExperience.none)
        const Note('r.e_alt'),
      if (p.groupSize <= 1) const Note('r.e_solo'),
      if (p.hasGuide) const Note('r.e_guide'),
    ];
    return FactorResult(
        RiskFactor.experience,
        value.clamp(0, 100).toDouble(),
        notes.isEmpty ? const [Note('r.e_ok')] : notes);
  }

  FactorResult _gear(List<RequiredItem> required, List<RequiredItem> missing) {
    final total = required.fold(0, (s, i) => s + i.weight);
    final lacking = missing.fold(0, (s, i) => s + i.weight);
    final value = total == 0 ? 0.0 : lacking / total * 100;
    return FactorResult(RiskFactor.equipment, value, [
      missing.isEmpty
          ? const Note('r.q_ok')
          : Note('r.q_missing',
              {'n': '${missing.length}', 'all': '${required.length}'}),
    ]);
  }

  FactorResult _connectivity(MountainRoute r, Set<String> owned) {
    final base = switch (r.coverage) {
      Coverage.good => 10.0,
      Coverage.partial => 50.0,
      Coverage.none => 90.0,
    };
    final satellite = owned.contains('satcom');
    return FactorResult(
        RiskFactor.connectivity, satellite ? base * 0.4 : base, [
      Note('r.c_${r.coverage.name}'),
      if (satellite) const Note('r.c_sat'),
    ]);
  }

  FactorResult _remoteness(MountainRoute r) =>
      FactorResult(RiskFactor.remoteness, _scale(r.hoursToHelp, 0, 10), [
        Note('r.h_help', {'h': r.hoursToHelp.round().toString()}),
      ]);

  List<Note> _critical(RiskInput x, List<RequiredItem> missing) {
    final w = x.weather?.extremes(x.now);
    return [
      if (x.route.notice?.closed ?? false) const Note('crit.closed'),
      if (!x.route.inSeason(x.now)) const Note('crit.season'),
      if (w != null && w.thunder) const Note('crit.storm'),
      if (w != null && w.maxWindKmh >= 70)
        Note('crit.wind', {'w': w.maxWindKmh.round().toString()}),
      if (w != null && w.minTempC <= -20)
        Note('crit.cold', {'t': w.minTempC.round().toString()}),
      if (x.profile.experience == Experience.beginner &&
          !x.profile.hasGuide &&
          x.route.difficulty.index >= Difficulty.hard.index)
        const Note('crit.beginner'),
      if (missing.any((i) => i.critical)) const Note('crit.gear'),
      for (final h in x.hazards)
        if (!h.report.isDemo &&
            h.report.active &&
            h.report.severity == Severity.high &&
            h.distanceM <= 200 &&
            (h.report.verification == Verification.verified ||
                h.report.verification == Verification.communityConfirmed))
          Note('crit.crowd', {'c': '@hz.cat.${h.report.category.name}'}),
    ];
  }

  List<Note> _recommendations(
    RiskInput x,
    List<RequiredItem> missing,
    bool guide,
  ) =>
      [
        if (!x.route.inSeason(x.now)) const Note('rec.season'),
        if (guide) const Note('rec.guide'),
        if (missing.isNotEmpty) const Note('rec.gear'),
        if (x.weather == null || x.weather!.isStale(x.now))
          const Note('rec.weather'),
        if (x.route.maxAltitudeM > 2500 &&
            x.profile.altitude != AltitudeExperience.above3000)
          const Note('rec.acclimatize'),
        if (x.route.permitRequired) const Note('rec.permit'),
        if (x.route.coverage != Coverage.good) const Note('rec.map'),
        if (!x.profile.hasEmergencyContact) const Note('rec.contact'),
        if (x.profile.groupSize <= 1) const Note('rec.together'),
        if (x.hazards.any((h) => !h.report.isDemo && h.report.active))
          const Note('rec.crowd'),
        const Note('rec.tell'),
      ];
}
