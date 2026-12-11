import 'dart:math' as math;

import '../../../core/widgets/ornament_art.dart';
import '../../navigation/domain/trip.dart';

/// The climber card: levels and awards for motivation. Only finished hikes
/// recorded by SafeToo count. A level is not a mountaineering qualification.

class ClimberStats {
  const ClimberStats({
    this.hikes = 0,
    this.km = 0,
    this.routes = 0,
    this.highestM,
    this.highestRouteId,
    this.hasContact = false,
    this.hasOfflineMap = false,
  });

  final int hikes;
  final double km;
  final int routes;

  /// The highest point recorded by GPS (accuracy ≤ 40 m).
  final int? highestM;
  final String? highestRouteId;
  final bool hasContact;
  final bool hasOfflineMap;

  static ClimberStats from(
    List<TripSummary> trips, {
    bool hasContact = false,
    bool hasOfflineMap = false,
  }) {
    double? top;
    String? topRoute;
    for (final t in trips) {
      final a = t.maxAltitudeM;
      if (a != null && (top == null || a > top)) {
        top = a;
        topRoute = t.routeId;
      }
    }
    return ClimberStats(
      hikes: trips.length,
      km: trips.fold(0.0, (s, t) => s + t.distanceM) / 1000,
      routes: {for (final t in trips) t.routeId}.length,
      highestM: top?.round(),
      highestRouteId: topRoute,
      hasContact: hasContact,
      hasOfflineMap: hasOfflineMap,
    );
  }
}

class ClimberLevel {
  const ClimberLevel(this.number, this.id, this.hikes, this.altitudeM);
  final int number;

  /// For texts: level.<id>.
  final String id;
  final int hikes;
  final int altitudeM;

  bool reachedBy(ClimberStats s) =>
      s.hikes >= hikes && (altitudeM == 0 || (s.highestM ?? 0) >= altitudeM);
}

const levels = [
  ClimberLevel(1, 'etek', 0, 0),
  ClimberLevel(2, 'jailoo', 1, 0),
  ClimberLevel(3, 'ashuu', 3, 0),
  ClimberLevel(4, 'choku', 6, 3000),
  ClimberLevel(5, 'monggu', 10, 4000),
];

ClimberLevel levelOf(ClimberStats s) =>
    levels.lastWhere((l) => l.reachedBy(s), orElse: () => levels.first);

ClimberLevel? nextLevel(ClimberStats s) {
  final i = levels.indexOf(levelOf(s));
  return i + 1 < levels.length ? levels[i + 1] : null;
}

class Award {
  const Award({
    required this.id,
    required this.shape,
    required this.glyph,
    required this.metal,
    required this.goal,
    required this.value,
    this.label,
  });

  /// For texts: award.<id> and award.<id>_how.
  final String id;
  final MedalShape shape;
  final MedalGlyph glyph;
  final MedalMetal metal;
  final String? label;
  final double goal;
  final double Function(ClimberStats) value;

  double progress(ClimberStats s) => math.min(1, value(s) / goal);
  bool earned(ClimberStats s) => value(s) >= goal;
}

double _b(bool v) => v ? 1 : 0;

final awards = <Award>[
  Award(
      id: 'first',
      shape: MedalShape.rosette,
      glyph: MedalGlyph.horns,
      metal: MedalMetal.bronze,
      goal: 1,
      value: (s) => s.hikes.toDouble()),
  Award(
      id: 'contact',
      shape: MedalShape.shield,
      glyph: MedalGlyph.tunduk,
      metal: MedalMetal.jade,
      goal: 1,
      value: (s) => _b(s.hasContact)),
  Award(
      id: 'offline',
      shape: MedalShape.shield,
      glyph: MedalGlyph.compass,
      metal: MedalMetal.teal,
      goal: 1,
      value: (s) => _b(s.hasOfflineMap)),
  Award(
      id: 'alt3000',
      shape: MedalShape.hexagon,
      glyph: MedalGlyph.peak,
      metal: MedalMetal.bronze,
      label: '3000',
      goal: 3000,
      value: (s) => (s.highestM ?? 0).toDouble()),
  Award(
      id: 'alt3500',
      shape: MedalShape.hexagon,
      glyph: MedalGlyph.peak,
      metal: MedalMetal.silver,
      label: '3500',
      goal: 3500,
      value: (s) => (s.highestM ?? 0).toDouble()),
  Award(
      id: 'km50',
      shape: MedalShape.octagon,
      glyph: MedalGlyph.number,
      metal: MedalMetal.violet,
      label: '50',
      goal: 50,
      value: (s) => s.km),
  Award(
      id: 'alt4000',
      shape: MedalShape.hexagon,
      glyph: MedalGlyph.peak,
      metal: MedalMetal.gold,
      label: '4000',
      goal: 4000,
      value: (s) => (s.highestM ?? 0).toDouble()),
  Award(
      id: 'explorer',
      shape: MedalShape.star,
      glyph: MedalGlyph.compass,
      metal: MedalMetal.gold,
      goal: 5,
      value: (s) => s.routes.toDouble()),
  Award(
      id: 'ten',
      shape: MedalShape.rosette,
      glyph: MedalGlyph.number,
      metal: MedalMetal.silver,
      label: '10',
      goal: 10,
      value: (s) => s.hikes.toDouble()),
];

/// The award that is closest to being earned.
Award? nextAward(ClimberStats s) {
  Award? best;
  for (final a in awards) {
    if (a.earned(s)) continue;
    if (best == null || a.progress(s) > best.progress(s)) best = a;
  }
  return best;
}

/// The SOS ID printed on the card: the start of this phone's SafeMesh id, so
/// that an SOS from this phone can be matched to the card.
String sosIdOf(String senderId) {
  final hex = senderId.replaceAll('-', '').toUpperCase();
  if (hex.length < 8) return hex;
  return '${hex.substring(0, 4)} ${hex.substring(4, 8)}';
}
