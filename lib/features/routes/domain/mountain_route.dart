/// Domain model of a mountain route. No Flutter imports: pure business data.
library;

enum Difficulty { easy, moderate, hard, extreme }

enum Coverage { good, partial, none }

class RoutePoint {
  const RoutePoint({required this.lat, required this.lng, required this.ele});

  factory RoutePoint.fromJson(Map<String, dynamic> j) => RoutePoint(
        lat: (j['lat'] as num).toDouble(),
        lng: (j['lng'] as num).toDouble(),
        ele: (j['ele'] as num).toDouble(),
      );

  final double lat;
  final double lng;
  final double ele;
}

/// Text in several languages. Falls back to English, then to any value.
class LocalizedText {
  const LocalizedText(this.values);

  factory LocalizedText.fromJson(Map<String, dynamic> j) =>
      LocalizedText(j.map((k, v) => MapEntry(k, v as String)));

  final Map<String, String> values;

  String of(String lang) =>
      values[lang] ?? values['en'] ?? (values.isEmpty ? '' : values.values.first);
}

/// An official notice. [closed] has priority over any risk number.
class OfficialNotice {
  const OfficialNotice({
    required this.closed,
    required this.text,
    required this.source,
  });

  factory OfficialNotice.fromJson(Map<String, dynamic> j) => OfficialNotice(
        closed: j['closed'] as bool,
        text: LocalizedText.fromJson(j['text'] as Map<String, dynamic>),
        source: j['source'] as String,
      );

  final bool closed;
  final LocalizedText text;
  final String source;
}

class MountainRoute {
  const MountainRoute({
    required this.id,
    required this.name,
    required this.region,
    required this.summary,
    required this.distanceKm,
    required this.maxAltitudeM,
    required this.gainM,
    required this.difficulty,
    required this.days,
    required this.coverage,
    required this.hoursToHelp,
    required this.hazards,
    required this.bestMonths,
    required this.points,
    this.permitRequired = false,
    this.notice,
    this.sourcedFields = const [],
    this.sources = const [],
  });

  factory MountainRoute.fromJson(Map<String, dynamic> j) => MountainRoute(
        id: j['id'] as String,
        name: LocalizedText.fromJson(j['name'] as Map<String, dynamic>),
        region: LocalizedText.fromJson(j['region'] as Map<String, dynamic>),
        summary: LocalizedText.fromJson(j['summary'] as Map<String, dynamic>),
        distanceKm: (j['distanceKm'] as num).toDouble(),
        maxAltitudeM: (j['maxAltitudeM'] as num).toInt(),
        gainM: (j['gainM'] as num).toInt(),
        difficulty: Difficulty.values.byName(j['difficulty'] as String),
        days: (j['days'] as num).toInt(),
        coverage: Coverage.values.byName(j['coverage'] as String),
        hoursToHelp: (j['hoursToHelp'] as num).toDouble(),
        hazards: (j['hazards'] as List).cast<String>(),
        bestMonths: (j['bestMonths'] as List).cast<int>(),
        permitRequired: j['permitRequired'] as bool? ?? false,
        notice: j['notice'] == null
            ? null
            : OfficialNotice.fromJson(j['notice'] as Map<String, dynamic>),
        sourcedFields: (j['sourced'] as List? ?? const []).cast<String>(),
        sources: (j['sources'] as List? ?? const []).cast<String>(),
        points: (j['points'] as List)
            .map((p) => RoutePoint.fromJson(p as Map<String, dynamic>))
            .toList(),
      );

  final String id;
  final LocalizedText name;
  final LocalizedText region;
  final LocalizedText summary;
  final double distanceKm;
  final int maxAltitudeM;
  final int gainM;
  final Difficulty difficulty;
  final int days;
  final Coverage coverage;

  /// Estimated hours until organised help can reach the remotest section.
  final double hoursToHelp;
  final List<String> hazards;
  final List<int> bestMonths;
  final List<RoutePoint> points;
  final bool permitRequired;
  final OfficialNotice? notice;

  /// Names of fields confirmed by [sources]; everything else is an estimate.
  final List<String> sourcedFields;
  final List<String> sources;

  RoutePoint get start => points.first;

  RoutePoint get highest =>
      points.reduce((a, b) => a.ele >= b.ele ? a : b);

  bool inSeason(DateTime date) => bestMonths.contains(date.month);
}
