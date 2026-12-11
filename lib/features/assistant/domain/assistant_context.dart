import '../../localization/localization.dart';
import '../../profile/domain/tourist_profile.dart';
import '../../risk_assessment/domain/risk_engine.dart';
import '../../routes/domain/mountain_route.dart';
import '../../weather/domain/weather.dart';

/// What the assistant may know: only data the app really has. No name, phone
/// numbers or passport ever leave the phone.
Map<String, Object?> buildAssistantContext({
  required Tr t,
  MountainRoute? route,
  TouristProfile? profile,
  RiskAssessment? risk,
  WeatherSnapshot? weather,
  Set<String> owned = const {},
  DateTime? now,
}) {
  final at = now ?? DateTime.now();
  return {
    'app': 'SafeToo',
    'language': t.lang,
    'now_utc': at.toUtc().toIso8601String(),
    'route': route == null
        ? null
        : {
            'id': route.id,
            'name': route.name.of(t.lang),
            'region': route.region.of(t.lang),
            'distance_km': route.distanceKm,
            'max_altitude_m': route.maxAltitudeM,
            'gain_m': route.gainM,
            'difficulty': route.difficulty.name,
            'days': route.days,
            'mobile_coverage': route.coverage.name,
            'hours_to_help': route.hoursToHelp,
            'known_hazards': [for (final h in route.hazards) t('hazard.$h')],
            'best_months': route.bestMonths,
            'permit_required': route.permitRequired,
            'official_notice': route.notice?.text.of(t.lang),
            'data_sources': route.sources,
          },
    'tourist': profile == null
        ? null
        : {
            'experience': profile.experience.name,
            'fitness': profile.fitness.name,
            'altitude_experience': profile.altitude.name,
            'age': profile.age,
            'group_size': profile.groupSize,
            'has_guide': profile.hasGuide,
            'has_emergency_contact': profile.hasEmergencyContact,
          },
    'safe_risk': risk == null
        ? null
        : {
            'score_0_100': risk.score,
            'level': risk.level.name,
            'factors': {
              for (final f in risk.factors) f.factor.name: f.value.round(),
            },
            'critical_warnings': [for (final n in risk.criticalWarnings) t.note(n)],
            'recommendations': [for (final n in risk.recommendations) t.note(n)],
            'missing_gear': [
              for (final m in risk.missing)
                '${t('gear.${m.id}')}${m.critical ? ' (critical)' : ''}',
            ],
            'guide_recommended': risk.recommendGuide,
            'weather_stale': risk.weatherStale,
          },
    'weather': weather == null
        ? 'no forecast available'
        : {
            'fetched_utc': weather.fetchedAt.toUtc().toIso8601String(),
            'stale': weather.isStale(at),
            'now': _hour(weather.current),
            'next_24h_every_3h': [
              for (final (i, h) in weather.next24h(at).indexed)
                if (i % 3 == 0) _hour(h),
            ],
            'sunset_utc': weather.sunset?.toUtc().toIso8601String(),
          },
    'owned_gear': [for (final g in owned) t('gear.$g')],
  };
}

Map<String, Object?> _hour(HourPoint h) => {
      'time_utc': h.time.toUtc().toIso8601String(),
      'temp_c': h.tempC,
      'precip_mm': h.precipMm,
      'wind_kmh': h.windKmh,
    };
