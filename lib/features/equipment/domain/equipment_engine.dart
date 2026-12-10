import '../../routes/domain/mountain_route.dart';
import '../../weather/domain/weather.dart';

/// Ids of all equipment. Names are in the localization files: `gear.<id>`.
const List<String> allEquipment = [
  'boots',
  'water',
  'firstaid',
  'headlamp',
  'powerbank',
  'warm',
  'rain',
  'sun',
  'poles',
  'tent',
  'sleeping',
  'crampons',
  'satcom',
];

class RequiredItem {
  const RequiredItem(this.id, {this.critical = false});

  final String id;

  /// Going without it can endanger life on this route.
  final bool critical;

  int get weight => critical ? 2 : 1;
}

/// SafeEquipment: builds the checklist for a route, season and forecast.
class EquipmentEngine {
  const EquipmentEngine();

  List<RequiredItem> checklist(
    MountainRoute route,
    DateTime date,
    WeatherSnapshot? weather,
  ) {
    final x = weather?.extremes(date);
    final high = route.maxAltitudeM > 2500;
    final multiDay = route.days > 1;
    final hard = route.difficulty.index >= Difficulty.hard.index;
    final coldSeason = date.month >= 11 || date.month <= 4;
    final cold = coldSeason || (x != null && x.minTempC < 5);
    // Without a forecast, assume that rain is possible.
    final wet = x == null || x.totalPrecipMm > 1;

    return [
      const RequiredItem('boots'),
      const RequiredItem('water'),
      const RequiredItem('firstaid', critical: true),
      const RequiredItem('headlamp'),
      const RequiredItem('powerbank'),
      if (high || cold || multiDay) RequiredItem('warm', critical: high || cold),
      if (high || wet || multiDay) const RequiredItem('rain'),
      if (high) const RequiredItem('sun'),
      if (hard) const RequiredItem('poles'),
      if (multiDay) RequiredItem('tent', critical: high),
      if (multiDay) RequiredItem('sleeping', critical: high),
      if (high && coldSeason) const RequiredItem('crampons', critical: true),
      if (route.coverage == Coverage.none)
        RequiredItem('satcom', critical: hard),
    ];
  }

  List<RequiredItem> missing(List<RequiredItem> required, Set<String> owned) =>
      required.where((i) => !owned.contains(i.id)).toList();
}
