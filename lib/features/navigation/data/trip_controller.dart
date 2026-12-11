import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../../../core/database/app_database.dart';
import '../../../core/location/location_service.dart';
import '../../../core/native/native_bridge.dart';
import '../../localization/localization.dart';
import '../domain/trip.dart';

abstract class TripRepository {
  Future<void> start(Trip trip);
  Future<void> addPoint(Trip trip);
  Future<void> finish(Trip trip);

  /// A hike that was interrupted, for example by a restart of the phone.
  Future<Trip?> loadOpen();
  Future<List<TripSummary>> history();
}

class SqliteTripRepository implements TripRepository {
  SqliteTripRepository(this._db);
  final AppDatabase _db;

  @override
  Future<void> start(Trip trip) async {
    final db = await _db.instance;
    await db.insert('trips', {
      'id': trip.id,
      'route_id': trip.routeId,
      'started_at': trip.startedAt.millisecondsSinceEpoch,
      'distance_m': 0.0,
    });
  }

  @override
  Future<void> addPoint(Trip trip) async {
    final p = trip.last;
    if (p == null) return;
    final db = await _db.instance;
    await db.insert('gps_locations', {
      'trip_id': trip.id,
      'latitude': p.lat,
      'longitude': p.lng,
      'altitude': p.altitudeM,
      'accuracy': p.accuracyM,
      'recorded_at': p.time.millisecondsSinceEpoch,
    });
    await db.update('trips', {'distance_m': trip.distanceM},
        where: 'id = ?', whereArgs: [trip.id]);
  }

  @override
  Future<void> finish(Trip trip) async {
    final db = await _db.instance;
    await db.update(
        'trips',
        {
          'finished_at': DateTime.now().millisecondsSinceEpoch,
          'distance_m': trip.distanceM,
        },
        where: 'id = ?',
        whereArgs: [trip.id]);
  }

  @override
  Future<Trip?> loadOpen() async {
    final db = await _db.instance;
    final rows = await db.query('trips',
        where: 'finished_at IS NULL', orderBy: 'started_at DESC', limit: 1);
    if (rows.isEmpty) return null;
    final r = rows.first;
    final points = await db.query('gps_locations',
        where: 'trip_id = ?', whereArgs: [r['id']], orderBy: 'id');
    return Trip(
      id: r['id']! as String,
      routeId: r['route_id']! as String,
      startedAt: DateTime.fromMillisecondsSinceEpoch(r['started_at']! as int),
      distanceM: (r['distance_m']! as num).toDouble(),
      paused: true,
      points: [
        for (final p in points)
          TrackPoint(
            lat: (p['latitude']! as num).toDouble(),
            lng: (p['longitude']! as num).toDouble(),
            altitudeM: (p['altitude'] as num?)?.toDouble(),
            accuracyM: (p['accuracy'] as num?)?.toDouble() ?? 0,
            time:
                DateTime.fromMillisecondsSinceEpoch(p['recorded_at']! as int),
          ),
      ],
    );
  }

  @override
  Future<List<TripSummary>> history() async {
    final db = await _db.instance;
    final rows = await db.rawQuery('''
SELECT trips.*,
  (SELECT MAX(altitude) FROM gps_locations
   WHERE gps_locations.trip_id = trips.id AND accuracy <= 40) AS max_alt
FROM trips WHERE finished_at IS NOT NULL
ORDER BY started_at DESC LIMIT 500''');
    return [
      for (final r in rows)
        TripSummary(
          r['id']! as String,
          r['route_id']! as String,
          DateTime.fromMillisecondsSinceEpoch(r['started_at']! as int),
          (r['distance_m']! as num).toDouble(),
          maxAltitudeM: (r['max_alt'] as num?)?.toDouble(),
        ),
    ];
  }
}

final tripRepositoryProvider = Provider<TripRepository>(
    (ref) => SqliteTripRepository(ref.watch(databaseProvider)));

final tripHistoryProvider = FutureProvider.autoDispose<List<TripSummary>>(
    (ref) => ref.watch(tripRepositoryProvider).history());

class TripController extends AsyncNotifier<Trip?> {
  StreamSubscription<LocationFix>? _positions;

  Trip? get _trip => state.valueOrNull;

  @override
  Future<Trip?> build() async {
    ref.onDispose(() => _positions?.cancel());
    return ref.watch(tripRepositoryProvider).loadOpen();
  }

  /// Throws [LocationException] when location cannot be used.
  Future<void> start(String routeId) async {
    final location = ref.read(locationServiceProvider);
    final repository = ref.read(tripRepositoryProvider);
    if (!await location.hasPermission()) {
      try {
        await location.current(); // Shows the permission request.
      } on LocationException catch (e) {
        // With permission but no signal yet, recording can begin.
        if (e.problem != LocationProblem.noSignal) rethrow;
      }
    }
    final battery = await ref.read(nativeBridgeProvider).battery();
    final now = DateTime.now();
    final trip = Trip(
      id: '${now.microsecondsSinceEpoch}',
      routeId: routeId,
      startedAt: now,
      startBattery: battery,
    );
    await repository.start(trip);
    state = AsyncData(trip);
    _listen();
  }

  void _listen() {
    _positions?.cancel();
    final text = ref.read(trProvider)('hike.recording');
    _positions = ref.read(locationServiceProvider).watch(text).listen(
      _onPosition,
      onError: (Object e) {
        debugPrint('GPS stream: $e');
        final t = _trip;
        if (t != null) state = AsyncData(t.copyWith(gpsLost: true));
      },
    );
  }

  void _onPosition(LocationFix f) {
    final before = _trip;
    if (before == null) return;
    final after = before.add(TrackPoint(
      lat: f.lat,
      lng: f.lng,
      time: f.time,
      accuracyM: f.accuracyM,
      altitudeM: f.altitudeM,
    ));
    if (identical(after, before)) return;
    state = AsyncData(after);
    if (after.points.length != before.points.length) {
      ref.read(tripRepositoryProvider).addPoint(after).catchError((Object e) {
        debugPrint('Point was not saved: $e');
      });
    }
  }

  void togglePause() {
    final t = _trip;
    if (t == null) return;
    state = AsyncData(t.copyWith(paused: !t.paused));
    if (t.paused) {
      _listen();
    } else {
      _positions?.cancel(); // Saves the battery during a rest.
      _positions = null;
    }
  }

  void turnBack() {
    final t = _trip;
    if (t == null || t.returning) return;
    state = AsyncData(
        t.copyWith(turnIndex: t.points.length, ignoredTurnWarning: true));
  }

  void ignoreTurnWarning() {
    final t = _trip;
    if (t != null) state = AsyncData(t.copyWith(ignoredTurnWarning: true));
  }

  Future<void> finish() async {
    final t = _trip;
    if (t == null) return;
    await _positions?.cancel();
    _positions = null;
    await ref.read(tripRepositoryProvider).finish(t);
    state = const AsyncData(null);
    ref.invalidate(tripHistoryProvider);
  }
}

final tripProvider =
    AsyncNotifierProvider<TripController, Trip?>(TripController.new);
