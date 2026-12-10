import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../../../core/database/app_database.dart';
import '../../routes/data/route_repository.dart';
import '../../weather/data/weather_repository.dart';
import '../domain/equipment_engine.dart';

abstract class EquipmentRepository {
  Future<Set<String>> loadOwned();
  Future<void> setOwned(String id, bool owned);
}

class SqliteEquipmentRepository implements EquipmentRepository {
  SqliteEquipmentRepository(this._db);
  final AppDatabase _db;

  @override
  Future<Set<String>> loadOwned() async {
    final db = await _db.instance;
    final rows = await db.query('equipment', where: 'owned = 1');
    return rows.map((r) => r['id']! as String).toSet();
  }

  @override
  Future<void> setOwned(String id, bool owned) async {
    final db = await _db.instance;
    await db.insert('equipment', {'id': id, 'owned': owned ? 1 : 0},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }
}

final equipmentRepositoryProvider = Provider<EquipmentRepository>(
    (ref) => SqliteEquipmentRepository(ref.watch(databaseProvider)));

class OwnedEquipmentController extends AsyncNotifier<Set<String>> {
  @override
  Future<Set<String>> build() =>
      ref.watch(equipmentRepositoryProvider).loadOwned();

  Future<void> toggle(String id, bool owned) async {
    await ref.read(equipmentRepositoryProvider).setOwned(id, owned);
    final next = {...state.valueOrNull ?? const <String>{}};
    if (owned) {
      next.add(id);
    } else {
      next.remove(id);
    }
    state = AsyncData(next);
  }
}

final ownedEquipmentProvider =
    AsyncNotifierProvider<OwnedEquipmentController, Set<String>>(
        OwnedEquipmentController.new);

final equipmentEngineProvider =
    Provider<EquipmentEngine>((ref) => const EquipmentEngine());

/// Checklist for a route.
final checklistProvider =
    FutureProvider.family<List<RequiredItem>, String>((ref, routeId) async {
  final route = await ref.watch(routeByIdProvider(routeId).future);
  final weather = await ref.watch(weatherProvider(routeId).future);
  return ref
      .watch(equipmentEngineProvider)
      .checklist(route, DateTime.now(), weather);
});
