import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/native/native_bridge.dart';

/// SafeBattery: a simple approximate model.

/// Percent per hour while a hike is being recorded, until it is measured.
const double defaultDrainPerHour = 8;

class BatteryForecast {
  const BatteryForecast(this.level, this.hoursLeft);

  final int level;
  final double hoursLeft;

  /// One spare hour must remain after the hike.
  bool enoughFor(double hikeHours) => hoursLeft >= hikeHours + 1;
}

/// [startLevel] and [elapsed] describe the current hike, if there is one.
BatteryForecast forecastBattery(int level, {int? startLevel, Duration? elapsed}) {
  var drain = defaultDrainPerHour;
  if (startLevel != null &&
      elapsed != null &&
      elapsed.inMinutes >= 20 &&
      startLevel - level >= 2) {
    drain = (startLevel - level) / (elapsed.inMinutes / 60);
  }
  return BatteryForecast(level, level / drain);
}

final batteryLevelProvider = FutureProvider.autoDispose<int?>(
    (ref) => ref.watch(nativeBridgeProvider).battery());
