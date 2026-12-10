import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;
import 'package:sqflite/sqflite.dart';

import '../../../core/database/app_database.dart';
import '../../routes/domain/mountain_route.dart';
import '../domain/offline_region.dart';

/// OpenStreetMap data served by OpenFreeMap. tile.openstreetmap.org is NOT
/// used: its policy forbids offline downloads.
const String onlineStyleUrl = 'https://tiles.openfreemap.org/styles/liberty';
const String fallbackStyleAsset = 'assets/map/offline_fallback_style.json';

class OfflineMapException implements Exception {
  const OfflineMapException(this.message);
  final String message;

  @override
  String toString() => message;
}

abstract class OfflineMapService {
  Future<Set<String>> downloadedRouteIds();

  /// [onProgress] receives 0..1.
  Future<void> download(MountainRoute route, void Function(double) onProgress);
  Future<void> delete(String routeId);
}

class MapLibreOfflineMapService implements OfflineMapService {
  MapLibreOfflineMapService(this._db);
  final AppDatabase _db;

  @override
  Future<Set<String>> downloadedRouteIds() async {
    final db = await _db.instance;
    final rows = await db.query('offline_maps');
    return rows.map((r) => r['route_id']! as String).toSet();
  }

  @override
  Future<void> download(
      MountainRoute route, void Function(double) onProgress) async {
    final area = planOfflineArea(route);
    if (area.tileCount > maxOfflineTiles) {
      throw const OfflineMapException('The area is too large');
    }
    try {
      // OpenFreeMap asks apps that download maps to identify themselves.
      await ml.setHttpHeaders({'User-Agent': 'SafeToo/0.1 (hackathon MVP)'});
    } catch (e) {
      debugPrint('User-Agent was not set: $e');
    }
    final done = Completer<void>();
    // Set here so that a failure cannot become an unhandled error if it
    // arrives before downloadOfflineRegion returns.
    unawaited(done.future.catchError((Object _) {}));

    final region = await ml.downloadOfflineRegion(
      ml.OfflineRegionDefinition(
        bounds: ml.LatLngBounds(
          southwest: ml.LatLng(area.south, area.west),
          northeast: ml.LatLng(area.north, area.east),
        ),
        mapStyleUrl: onlineStyleUrl,
        minZoom: area.minZoom.toDouble(),
        maxZoom: area.maxZoom.toDouble(),
      ),
      metadata: {'routeId': route.id},
      onEvent: (status) {
        if (status is ml.InProgress) {
          final need = status.requiredResourceCount;
          onProgress(need > 0 ? status.completedResourceCount / need : 0);
        } else if (status is ml.Success) {
          if (!done.isCompleted) done.complete();
        } else if (status is ml.Error) {
          if (!done.isCompleted) {
            done.completeError(
                OfflineMapException(status.cause.message ?? 'Unknown error'));
          }
        }
      },
    );

    try {
      await done.future.timeout(const Duration(minutes: 10));
    } catch (_) {
      await _removeRegion(region.id);
      rethrow;
    }
    // Recorded only after MapLibre has reported a complete download.
    final db = await _db.instance;
    await db.insert(
      'offline_maps',
      {
        'route_id': route.id,
        'region_id': region.id,
        'downloaded_at': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> delete(String routeId) async {
    final db = await _db.instance;
    final rows = await db
        .query('offline_maps', where: 'route_id = ?', whereArgs: [routeId]);
    if (rows.isNotEmpty) await _removeRegion(rows.first['region_id']! as int);
    await db
        .delete('offline_maps', where: 'route_id = ?', whereArgs: [routeId]);
  }

  Future<void> _removeRegion(int id) async {
    try {
      await ml.deleteOfflineRegion(id);
    } catch (e) {
      debugPrint('Offline region $id was not removed: $e');
    }
  }
}

final offlineMapServiceProvider = Provider<OfflineMapService>(
    (ref) => MapLibreOfflineMapService(ref.watch(databaseProvider)));

final downloadedMapsProvider = FutureProvider<Set<String>>(
    (ref) => ref.watch(offlineMapServiceProvider).downloadedRouteIds());
