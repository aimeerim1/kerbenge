import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../../core/database/app_database.dart';
import '../../mesh_network/domain/mesh_message.dart' show uuidV4;
import '../domain/hazard.dart';

/// Who this phone is to the SafeCrowd server. The token is a random secret
/// made on the phone; the server remembers it the first time it sees the id.
class CrowdIdentity {
  const CrowdIdentity(this.userId, this.token);
  final String userId;
  final String token;
}

/// Local storage of SafeCrowd: works without internet.
abstract class CrowdRepository {
  Future<CrowdIdentity> identity();
  Future<List<HazardReport>> all();

  /// [photo] is copied into the app's own folder.
  Future<HazardReport> create(HazardReport report, {String? photo});
  Future<void> setSync(String id, SyncStatus status, {String? error});
  Future<void> setVote(String id, Vote vote, SyncStatus status);

  /// Stores what the server returned. Keeps this phone's own photo copy and
  /// a vote that has not been sent yet.
  Future<void> saveFromServer(List<HazardReport> reports);

  /// Only a report that the server has never seen can be deleted here.
  Future<void> deleteLocal(String id);

  Future<String?> serverUrl();
  Future<void> setServerUrl(String? url);
  Future<DateTime?> lastUpdate();
  Future<void> setLastUpdate(DateTime time);
}

class SqliteCrowdRepository implements CrowdRepository {
  SqliteCrowdRepository(this._db, this._secure);
  final AppDatabase _db;
  final FlutterSecureStorage _secure;

  static const _idKey = 'crowd_user_id';
  static const _tokenKey = 'crowd_token';

  @override
  Future<CrowdIdentity> identity() async {
    var id = await _secure.read(key: _idKey);
    var token = await _secure.read(key: _tokenKey);
    if (id == null || token == null) {
      final random = math.Random.secure();
      id = uuidV4();
      token = List.generate(32, (_) => random.nextInt(256))
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join();
      await _secure.write(key: _idKey, value: id);
      await _secure.write(key: _tokenKey, value: token);
      // Reports written before there was an identity become this user's.
      final db = await _db.instance;
      await db.update('crowd_hazards', {'user_id': id},
          where: "user_id = 'local'");
    }
    return CrowdIdentity(id, token);
  }

  HazardReport _read(Map<String, Object?> r) => HazardReport(
        id: r['report_id']! as String,
        userId: r['user_id']! as String,
        routeId: r['route_id'] as String?,
        category: categoryOf(r['category'] as String?),
        severity: severityOf(r['severity'] as String?),
        description: r['description']! as String,
        lat: (r['latitude']! as num).toDouble(),
        lng: (r['longitude']! as num).toDouble(),
        accuracyM: (r['location_accuracy'] as num?)?.toDouble(),
        photoPath: r['photo_path'] as String?,
        photoUrl: r['photo_url'] as String?,
        createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at']! as int),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(r['updated_at']! as int),
        verification: verificationOf(r['verification_status'] as String?),
        confirmations: r['confirmation_count']! as int,
        sync: syncOf(r['sync_status'] as String?),
        syncError: r['sync_error'] as String?,
        mine: r['is_mine'] == 1,
        myVote: voteOf(r['my_vote'] as String?),
        voteSync: syncOf(r['vote_sync'] as String?),
        isDemo: r['is_demo'] == 1,
      );

  Map<String, Object?> _row(HazardReport x) => {
        'report_id': x.id,
        'user_id': x.userId,
        'route_id': x.routeId,
        'category': x.category.code,
        'severity': x.severity.name.toUpperCase(),
        'description': x.description,
        'latitude': x.lat,
        'longitude': x.lng,
        'location_accuracy': x.accuracyM,
        'photo_path': x.photoPath,
        'photo_url': x.photoUrl,
        'created_at': x.createdAt.millisecondsSinceEpoch,
        'updated_at': x.updatedAt.millisecondsSinceEpoch,
        'verification_status': verificationCode(x.verification),
        'confirmation_count': x.confirmations,
        'sync_status': syncCode(x.sync),
        'sync_error': x.syncError,
        'is_mine': x.mine ? 1 : 0,
        'my_vote': x.myVote?.name,
        'vote_sync': syncCode(x.voteSync),
        'is_demo': x.isDemo ? 1 : 0,
      };

  @override
  Future<List<HazardReport>> all() async {
    final db = await _db.instance;
    await _seedDemo(db);
    final rows = await db.query('crowd_hazards', orderBy: 'created_at DESC');
    return [for (final r in rows) _read(r)];
  }

  Future<void> _seedDemo(Database db) async {
    for (final d in demoHazards(DateTime.now())) {
      await db.insert('crowd_hazards', _row(d),
          conflictAlgorithm: ConflictAlgorithm.ignore);
    }
  }

  @override
  Future<HazardReport> create(HazardReport report, {String? photo}) async {
    String? saved;
    if (photo != null) {
      // The databases folder belongs to the app and is not cleared like a
      // cache.
      final folder = Directory(p.join(await getDatabasesPath(), 'photos'));
      await folder.create(recursive: true);
      saved = p.join(folder.path, '${report.id}${p.extension(photo)}');
      await File(photo).copy(saved);
    }
    final x = HazardReport(
      id: report.id,
      userId: report.userId,
      routeId: report.routeId,
      category: report.category,
      severity: report.severity,
      description: report.description,
      lat: report.lat,
      lng: report.lng,
      accuracyM: report.accuracyM,
      photoPath: saved,
      createdAt: report.createdAt,
      updatedAt: report.updatedAt,
      mine: true,
    );
    final db = await _db.instance;
    await db.insert('crowd_hazards', _row(x),
        conflictAlgorithm: ConflictAlgorithm.ignore);
    return x;
  }

  @override
  Future<void> setSync(String id, SyncStatus status, {String? error}) async {
    final db = await _db.instance;
    await db.update(
        'crowd_hazards', {'sync_status': syncCode(status), 'sync_error': error},
        where: 'report_id = ?', whereArgs: [id]);
  }

  @override
  Future<void> setVote(String id, Vote vote, SyncStatus status) async {
    final db = await _db.instance;
    await db.update(
        'crowd_hazards', {'my_vote': vote.name, 'vote_sync': syncCode(status)},
        where: 'report_id = ?', whereArgs: [id]);
  }

  @override
  Future<void> saveFromServer(List<HazardReport> reports) async {
    final db = await _db.instance;
    await db.transaction((tx) async {
      for (final r in reports) {
        final old = await tx.query('crowd_hazards',
            where: 'report_id = ?', whereArgs: [r.id], limit: 1);
        if (old.isEmpty) {
          await tx.insert('crowd_hazards', _row(r));
          continue;
        }
        final o = _read(old.first);
        // Never let someone else's report take over one of ours.
        if (o.mine && r.userId.isNotEmpty && r.userId != o.userId) continue;
        final keepVote = o.voteSync != SyncStatus.synced && o.myVote != null;
        await tx.update(
          'crowd_hazards',
          {
            'verification_status': verificationCode(r.verification),
            'confirmation_count': r.confirmations,
            'photo_url': r.photoUrl,
            'updated_at': r.updatedAt.millisecondsSinceEpoch,
            'sync_status': syncCode(SyncStatus.synced),
            'sync_error': null,
            if (!keepVote) 'my_vote': r.myVote?.name,
            if (!keepVote) 'vote_sync': syncCode(SyncStatus.synced),
          },
          where: 'report_id = ?',
          whereArgs: [r.id],
        );
      }
    });
  }

  @override
  Future<void> deleteLocal(String id) async {
    final db = await _db.instance;
    final rows = await db.query('crowd_hazards',
        where: 'report_id = ? AND is_mine = 1 AND sync_status != ?',
        whereArgs: [id, syncCode(SyncStatus.synced)]);
    if (rows.isEmpty) return;
    await db.delete('crowd_hazards', where: 'report_id = ?', whereArgs: [id]);
    final photo = rows.first['photo_path'] as String?;
    if (photo != null) {
      try {
        final file = File(photo);
        if (await file.exists()) await file.delete();
      } catch (e) {
        debugPrint('Photo was not deleted: $e');
      }
    }
  }

  Future<String?> _setting(String key) async {
    final db = await _db.instance;
    final rows = await db.query('app_settings',
        where: 'key = ?', whereArgs: [key], limit: 1);
    return rows.isEmpty ? null : rows.first['value'] as String?;
  }

  Future<void> _set(String key, String? value) async {
    final db = await _db.instance;
    if (value == null) {
      await db.delete('app_settings', where: 'key = ?', whereArgs: [key]);
    } else {
      await db.insert('app_settings', {'key': key, 'value': value},
          conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  @override
  Future<String?> serverUrl() => _setting('crowd_server_url');

  @override
  Future<void> setServerUrl(String? url) => _set('crowd_server_url', url);

  @override
  Future<DateTime?> lastUpdate() async {
    final v = await _setting('crowd_last_update');
    return v == null ? null : DateTime.tryParse(v);
  }

  @override
  Future<void> setLastUpdate(DateTime time) =>
      _set('crowd_last_update', time.toIso8601String());
}

/// Example reports so that the map is not empty on first start. They are
/// marked DEMO everywhere, cannot be voted on and are never sent.
List<HazardReport> demoHazards(DateTime now) {
  HazardReport demo(String id, HazardCategory c, Severity s, double lat,
          double lng, String route, int daysAgo, String text) =>
      HazardReport(
        id: 'demo-$id',
        userId: 'demo',
        routeId: route,
        category: c,
        severity: s,
        description: text,
        lat: lat,
        lng: lng,
        createdAt: now.subtract(Duration(days: daysAgo)),
        updatedAt: now.subtract(Duration(days: daysAgo)),
        isDemo: true,
      );
  return [
    demo('1', HazardCategory.rockfall, Severity.high, 42.551, 74.506,
        'ala_archa', 2, 'DEMO: камни на тропе после дождя / rocks on the trail'),
    demo('2', HazardCategory.ice, Severity.medium, 42.531, 74.528,
        'ala_archa', 5, 'DEMO: лёд утром выше 3000 м / ice above 3000 m'),
    demo('3', HazardCategory.river, Severity.medium, 42.47, 78.55,
        'altyn_arashan', 9, 'DEMO: высокая вода днём / high water after noon'),
  ];
}

final crowdRepositoryProvider = Provider<CrowdRepository>((ref) =>
    SqliteCrowdRepository(
        ref.watch(databaseProvider), const FlutterSecureStorage()));

final hazardReportsProvider = FutureProvider<List<HazardReport>>(
    (ref) => ref.watch(crowdRepositoryProvider).all());
