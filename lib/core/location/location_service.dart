import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

/// Localization keys: `loc.<name>`.
enum LocationProblem { disabled, denied, deniedForever, noSignal }

class LocationException implements Exception {
  const LocationException(this.problem);
  final LocationProblem problem;

  @override
  String toString() => 'LocationException: ${problem.name}';
}

class LocationFix {
  const LocationFix({
    required this.lat,
    required this.lng,
    required this.accuracyM,
    required this.time,
  });

  final double lat;
  final double lng;
  final double accuracyM;
  final DateTime time;

  String get coordinates =>
      '${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}';
}

abstract class LocationService {
  Future<bool> hasPermission();

  /// Asks for permission if needed. Throws [LocationException].
  Future<LocationFix> current();
}

class GeolocatorLocationService implements LocationService {
  const GeolocatorLocationService();

  static bool _granted(LocationPermission p) =>
      p == LocationPermission.always || p == LocationPermission.whileInUse;

  @override
  Future<bool> hasPermission() async {
    try {
      return _granted(await Geolocator.checkPermission());
    } catch (e) {
      debugPrint('Location permission check failed: $e');
      return false;
    }
  }

  @override
  Future<LocationFix> current() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const LocationException(LocationProblem.disabled);
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) {
      throw const LocationException(LocationProblem.deniedForever);
    }
    if (!_granted(permission)) {
      throw const LocationException(LocationProblem.denied);
    }
    try {
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 25),
        ),
      );
      return LocationFix(
        lat: p.latitude,
        lng: p.longitude,
        accuracyM: p.accuracy,
        time: p.timestamp,
      );
    } on LocationException {
      rethrow;
    } catch (e) {
      debugPrint('No GPS fix: $e');
      throw const LocationException(LocationProblem.noSignal);
    }
  }
}

final locationServiceProvider =
    Provider<LocationService>((ref) => const GeolocatorLocationService());

/// Null until the user allows location. The app never asks for it at startup.
class LocationController extends AsyncNotifier<LocationFix?> {
  @override
  Future<LocationFix?> build() async {
    final service = ref.watch(locationServiceProvider);
    return await service.hasPermission() ? service.current() : null;
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard<LocationFix?>(
        () => ref.read(locationServiceProvider).current());
  }
}

final locationProvider =
    AsyncNotifierProvider<LocationController, LocationFix?>(
        LocationController.new);
