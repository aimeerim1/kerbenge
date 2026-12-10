import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safetoo/core/location/location_service.dart';
import 'package:safetoo/core/network/connectivity_service.dart';
import 'package:safetoo/features/emergency/data/sos_repository.dart';
import 'package:safetoo/features/equipment/data/equipment_repository.dart';
import 'package:safetoo/features/maps/data/offline_map_service.dart';
import 'package:safetoo/features/marketplace/data/service_repository.dart';
import 'package:safetoo/features/marketplace/domain/service_offer.dart';
import 'package:safetoo/features/packages/data/package_repository.dart';
import 'package:safetoo/features/packages/domain/package_calculator.dart';
import 'package:safetoo/features/profile/data/profile_repository.dart';
import 'package:safetoo/features/profile/domain/tourist_profile.dart';
import 'package:safetoo/features/risk_assessment/application/risk_providers.dart';
import 'package:safetoo/features/risk_assessment/domain/risk_engine.dart';
import 'package:safetoo/features/routes/data/route_repository.dart';
import 'package:safetoo/features/routes/domain/mountain_route.dart';
import 'package:safetoo/features/settings/settings_controller.dart';
import 'package:safetoo/features/weather/data/weather_repository.dart';
import 'package:safetoo/features/weather/domain/weather.dart';

/// The real demo data, read from disk.
List<MountainRoute> loadRoutes() => AssetRouteRepository.parse(
    File('assets/data/routes.json').readAsStringSync());

List<ServiceOffer> loadServices() => AssetServiceRepository.parse(
    File('assets/data/services.json').readAsStringSync());

MountainRoute routeById(String id) =>
    loadRoutes().firstWhere((r) => r.id == id);

/// 24 identical hours starting at [now].
WeatherSnapshot makeWeather(
  DateTime now, {
  double temp = 15,
  double wind = 10,
  double rain = 0,
  int code = 0,
  DateTime? fetchedAt,
}) {
  HourPoint at(int h) => HourPoint(
      time: now.add(Duration(hours: h)),
      tempC: temp,
      precipMm: rain,
      windKmh: wind,
      code: code);
  return WeatherSnapshot(
    fetchedAt: fetchedAt ?? now,
    current: at(0),
    hours: [for (var h = 0; h < 24; h++) at(h)],
  );
}

class FakeProfileRepository implements ProfileRepository {
  TouristProfile stored = TouristProfile.empty;

  @override
  Future<TouristProfile> load() async => stored;

  @override
  Future<void> save(TouristProfile profile) async => stored = profile;

  @override
  Future<void> delete() async => stored = TouristProfile.empty;
}

class FakeEquipmentRepository implements EquipmentRepository {
  final Set<String> owned = {};

  @override
  Future<Set<String>> loadOwned() async => {...owned};

  @override
  Future<void> setOwned(String id, bool value) async {
    if (value) {
      owned.add(id);
    } else {
      owned.remove(id);
    }
  }
}

class FakeRouteRepository implements RouteRepository {
  @override
  Future<List<MountainRoute>> loadAll() async => loadRoutes();
}

class FakeServiceRepository implements ServiceRepository {
  @override
  Future<List<ServiceOffer>> loadAll() async => loadServices();
}

class FakeWeatherRepository implements WeatherRepository {
  @override
  Future<WeatherSnapshot?> forRoute(MountainRoute route) async => null;
}

class FakeLocationService implements LocationService {
  @override
  Future<bool> hasPermission() async => false;

  @override
  Future<LocationFix> current() async =>
      throw const LocationException(LocationProblem.denied);
}

class FakeSettingsRepository implements SettingsRepository {
  @override
  Future<AppSettings> load() async => const AppSettings();

  @override
  Future<void> save(AppSettings s) async {}
}

class FakeRiskHistory implements RiskHistoryRepository {
  @override
  Future<void> save(String routeId, RiskAssessment a) async {}
}

class FakePackageRepository implements PackageRepository {
  Set<String>? saved;

  @override
  Future<Set<String>?> load(String routeId) async => saved;

  @override
  Future<void> save(
          String routeId, Set<String> ids, PackageTotals totals) async =>
      saved = ids;
}

class FakeSosRepository implements SosRepository {
  final List<SosMessage> messages = [];

  @override
  Future<void> createTest(String type, LocationFix? fix) async =>
      messages.add(SosMessage(
          id: '${messages.length}',
          type: type,
          time: DateTime(2026, 7, 15),
          status: statusCreated));

  @override
  Future<List<SosMessage>> loadAll() async => [...messages];
}

class FakeOfflineMaps implements OfflineMapService {
  @override
  Future<Set<String>> downloadedRouteIds() async => {};

  @override
  Future<void> download(
      MountainRoute route, void Function(double) onProgress) async {}

  @override
  Future<void> delete(String routeId) async {}
}

class Fakes {
  final profile = FakeProfileRepository();
  final equipment = FakeEquipmentRepository();
  final packages = FakePackageRepository();
  final sos = FakeSosRepository();

  List<Override> get overrides => [
        profileRepositoryProvider.overrideWithValue(profile),
        equipmentRepositoryProvider.overrideWithValue(equipment),
        packageRepositoryProvider.overrideWithValue(packages),
        sosRepositoryProvider.overrideWithValue(sos),
        routeRepositoryProvider.overrideWithValue(FakeRouteRepository()),
        serviceRepositoryProvider.overrideWithValue(FakeServiceRepository()),
        weatherRepositoryProvider.overrideWithValue(FakeWeatherRepository()),
        locationServiceProvider.overrideWithValue(FakeLocationService()),
        settingsRepositoryProvider.overrideWithValue(FakeSettingsRepository()),
        riskHistoryProvider.overrideWithValue(FakeRiskHistory()),
        offlineMapServiceProvider.overrideWithValue(FakeOfflineMaps()),
        onlineProvider.overrideWith((ref) => Stream.value(false)),
      ];
}

/// Shows [child] on a tall screen, so that nothing has to be scrolled.
Future<void> pumpApp(WidgetTester tester, Fakes fakes, Widget child) async {
  tester.view.physicalSize = const Size(800, 3600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
      ProviderScope(overrides: fakes.overrides, child: child));
  await settle(tester);
}

/// pumpAndSettle would never finish while a skeleton is pulsing.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}
