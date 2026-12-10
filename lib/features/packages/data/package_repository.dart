import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../../../core/database/app_database.dart';
import '../domain/package_calculator.dart';

abstract class PackageRepository {
  Future<Set<String>?> load(String routeId);
  Future<void> save(String routeId, Set<String> ids, PackageTotals totals);
}

class SqlitePackageRepository implements PackageRepository {
  SqlitePackageRepository(this._db);
  final AppDatabase _db;

  @override
  Future<Set<String>?> load(String routeId) async {
    final db = await _db.instance;
    final rows = await db
        .query('safety_packages', where: 'route_id = ?', whereArgs: [routeId]);
    if (rows.isEmpty) return null;
    return (jsonDecode(rows.first['service_ids']! as String) as List)
        .cast<String>()
        .toSet();
  }

  @override
  Future<void> save(
      String routeId, Set<String> ids, PackageTotals totals) async {
    final db = await _db.instance;
    await db.insert(
      'safety_packages',
      {
        'route_id': routeId,
        'service_ids': jsonEncode(ids.toList()),
        'total_som': totals.total,
        'commission_som': totals.commission,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }
}

final packageRepositoryProvider = Provider<PackageRepository>(
    (ref) => SqlitePackageRepository(ref.watch(databaseProvider)));

final packageCalculatorProvider =
    Provider<PackageCalculator>((ref) => const PackageCalculator());
