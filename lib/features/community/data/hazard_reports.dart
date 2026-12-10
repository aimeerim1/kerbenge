import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../../core/database/app_database.dart';

const List<String> reportTypes = [
  'rockfall',
  'ice',
  'bridge',
  'trail',
  'signal',
  'obstacle',
  'other',
];

/// SafeCrowd: a hazard that a tourist has seen. Never verified in the MVP,
/// because there is no server and no moderator yet.
class HazardReport {
  const HazardReport({
    required this.id,
    required this.type,
    required this.description,
    required this.lat,
    required this.lng,
    required this.time,
    this.photoPath,
  });

  final String id;
  final String type;
  final String description;
  final double lat;
  final double lng;
  final DateTime time;
  final String? photoPath;
}

abstract class HazardRepository {
  Future<List<HazardReport>> loadAll();

  /// [photo] is copied into the app's own folder.
  Future<void> add(HazardReport report, {String? photo});
  Future<void> delete(HazardReport report);
}

class SqliteHazardRepository implements HazardRepository {
  SqliteHazardRepository(this._db);
  final AppDatabase _db;

  @override
  Future<List<HazardReport>> loadAll() async {
    final db = await _db.instance;
    final rows = await db.query('hazard_reports', orderBy: 'created_at DESC');
    return [
      for (final r in rows)
        HazardReport(
          id: r['id']! as String,
          type: r['type']! as String,
          description: r['description']! as String,
          lat: (r['latitude']! as num).toDouble(),
          lng: (r['longitude']! as num).toDouble(),
          time: DateTime.fromMillisecondsSinceEpoch(r['created_at']! as int),
          photoPath: r['photo_path'] as String?,
        ),
    ];
  }

  @override
  Future<void> add(HazardReport report, {String? photo}) async {
    String? saved;
    if (photo != null) {
      final folder = Directory(p.join(await getDatabasesPath(), 'photos'));
      await folder.create(recursive: true);
      saved = p.join(folder.path, '${report.id}${p.extension(photo)}');
      await File(photo).copy(saved);
    }
    final db = await _db.instance;
    await db.insert('hazard_reports', {
      'id': report.id,
      'type': report.type,
      'description': report.description,
      'photo_path': saved,
      'latitude': report.lat,
      'longitude': report.lng,
      'created_at': report.time.millisecondsSinceEpoch,
      'verification_status': 'unverified',
    });
    // Waits for the server that Phase 3 will add.
    await db.insert(
      'sync_queue',
      {
        'entity': 'hazard_report',
        'entity_id': report.id,
        'payload': '{}',
        'created_at': report.time.millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  @override
  Future<void> delete(HazardReport report) async {
    final db = await _db.instance;
    await db.delete('hazard_reports', where: 'id = ?', whereArgs: [report.id]);
    await db
        .delete('sync_queue', where: 'entity_id = ?', whereArgs: [report.id]);
    final photo = report.photoPath;
    if (photo != null) {
      final file = File(photo);
      if (await file.exists()) await file.delete();
    }
  }
}

final hazardRepositoryProvider = Provider<HazardRepository>(
    (ref) => SqliteHazardRepository(ref.watch(databaseProvider)));

final hazardReportsProvider = FutureProvider<List<HazardReport>>(
    (ref) => ref.watch(hazardRepositoryProvider).loadAll());
