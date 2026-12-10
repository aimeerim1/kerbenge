import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:sqflite/sqflite.dart';

import '../../../core/database/app_database.dart';
import '../../routes/data/route_repository.dart';
import '../../routes/domain/mountain_route.dart';
import '../domain/weather.dart';
import 'open_meteo_api.dart';

abstract class WeatherRepository {
  /// Fresh forecast, or the last saved one, or null when there is neither.
  Future<WeatherSnapshot?> forRoute(MountainRoute route);
}

class OfflineFirstWeatherRepository implements WeatherRepository {
  OfflineFirstWeatherRepository(this._api, this._db);

  final OpenMeteoApi _api;
  final AppDatabase _db;

  /// A forecast younger than this is reused to save battery and traffic.
  static const _reuseFor = Duration(minutes: 30);

  @override
  Future<WeatherSnapshot?> forRoute(MountainRoute route) async {
    final now = DateTime.now();
    final cached = await _read(route.id);
    if (cached != null && now.difference(cached.fetchedAt) < _reuseFor) {
      return cached;
    }
    try {
      final fresh = await _api.fetch(route, now);
      await _write(route.id, fresh);
      return fresh;
    } catch (e) {
      debugPrint('Weather for ${route.id} is unavailable: $e');
      return cached?.asCached();
    }
  }

  Future<WeatherSnapshot?> _read(String routeId) async {
    try {
      final db = await _db.instance;
      final rows = await db
          .query('weather_cache', where: 'route_id = ?', whereArgs: [routeId]);
      if (rows.isEmpty) return null;
      return WeatherSnapshot.fromJson(
          jsonDecode(rows.first['payload'] as String) as Map<String, dynamic>);
    } catch (e) {
      debugPrint('Weather cache is unreadable: $e');
      return null;
    }
  }

  Future<void> _write(String routeId, WeatherSnapshot s) async {
    try {
      final db = await _db.instance;
      await db.insert(
        'weather_cache',
        {
          'route_id': routeId,
          'payload': jsonEncode(s.toJson()),
          'fetched_at': s.fetchedAt.millisecondsSinceEpoch,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (e) {
      debugPrint('Weather was not cached: $e');
    }
  }
}

final weatherRepositoryProvider = Provider<WeatherRepository>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return OfflineFirstWeatherRepository(
      OpenMeteoApi(client), ref.watch(databaseProvider));
});

final weatherProvider =
    FutureProvider.family<WeatherSnapshot?, String>((ref, routeId) async {
  final route = await ref.watch(routeByIdProvider(routeId).future);
  return ref.watch(weatherRepositoryProvider).forRoute(route);
});
