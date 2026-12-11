import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../../../core/database/app_database.dart';
import '../../community/application/crowd_sync.dart';
import '../../equipment/data/equipment_repository.dart';
import '../../profile/data/profile_repository.dart';
import '../../routes/data/route_repository.dart';
import '../../routes/domain/mountain_route.dart';
import '../../weather/data/weather_repository.dart';
import '../../community/domain/hazard.dart';
import '../domain/risk_engine.dart';

abstract class RiskHistoryRepository {
  Future<void> save(String routeId, RiskAssessment a);
}

class SqliteRiskHistoryRepository implements RiskHistoryRepository {
  SqliteRiskHistoryRepository(this._db);
  final AppDatabase _db;

  @override
  Future<void> save(String routeId, RiskAssessment a) async {
    final db = await _db.instance;
    await db.insert(
      'risk_assessments',
      {
        'route_id': routeId,
        'score': a.score,
        'level': a.level.name,
        'created_at': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }
}

final riskHistoryProvider = Provider<RiskHistoryRepository>(
    (ref) => SqliteRiskHistoryRepository(ref.watch(databaseProvider)));

final riskEngineProvider = Provider<RiskEngine>(
    (ref) => RiskEngine(ref.watch(equipmentEngineProvider)));

class RiskView {
  const RiskView(this.route, this.assessment, this.alternatives);
  final MountainRoute route;
  final RiskAssessment assessment;
  final List<MountainRoute> alternatives;
}

/// Recalculated automatically when the profile, the equipment or the weather
/// changes.
final riskProvider =
    FutureProvider.family<RiskView, String>((ref, routeId) async {
  final engine = ref.watch(riskEngineProvider);
  final history = ref.watch(riskHistoryProvider);
  final profile = await ref.watch(profileProvider.future);
  final owned = await ref.watch(ownedEquipmentProvider.future);
  final routes = await ref.watch(routesProvider.future);
  final weather = await ref.watch(weatherProvider(routeId).future);
  List<NearbyHazard> hazards;
  try {
    hazards = await ref.watch(routeHazardsProvider(routeId).future);
  } catch (e) {
    // SafeCrowd problems must not stop the assessment.
    debugPrint('SafeCrowd for risk: $e');
    hazards = const [];
  }

  final input = RiskInput(
    route: routes.firstWhere((r) => r.id == routeId),
    profile: profile,
    ownedEquipment: owned,
    weather: weather,
    now: DateTime.now(),
    hazards: hazards,
  );
  final result = engine.assess(input);
  try {
    await history.save(routeId, result);
  } catch (e) {
    debugPrint('Risk assessment was not saved: $e');
  }
  return RiskView(
      input.route, result, engine.alternatives(input, routes));
});
