import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safetoo/core/location/location_service.dart';
import 'package:safetoo/core/native/native_bridge.dart';
import 'package:safetoo/core/network/connectivity_service.dart';
import 'package:safetoo/features/authentication/data/auth.dart';
import 'package:safetoo/features/community/data/hazard_reports.dart';
import 'package:safetoo/features/equipment/data/equipment_repository.dart';
import 'package:safetoo/features/maps/data/offline_map_service.dart';
import 'package:safetoo/features/mesh_network/data/mesh_repository.dart';
import 'package:safetoo/features/mesh_network/domain/mesh_message.dart';
import 'package:safetoo/features/maps/presentation/route_map.dart';
import 'package:safetoo/features/marketplace/data/booking_repository.dart';
import 'package:safetoo/features/marketplace/data/service_repository.dart';
import 'package:safetoo/features/marketplace/domain/service_offer.dart';
import 'package:safetoo/features/navigation/data/trip_controller.dart';
import 'package:safetoo/features/navigation/domain/trip.dart';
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

  @override
  Stream<LocationFix> watch(String notificationText) => const Stream.empty();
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

class FakeMeshRepository implements MeshRepository {
  FakeMeshRepository(this.sender);
  final String sender;
  final List<MeshMessage> messages = [];

  @override
  Future<String> senderId() async => sender;

  @override
  Future<bool> insert(MeshMessage m) async {
    if (messages.any((x) => x.id == m.id)) return false;
    messages.add(m);
    return true;
  }

  @override
  Future<void> setStatus(String id, DeliveryStatus status,
      {DeliveryStatus? from}) async {
    final i = messages.indexWhere((m) => m.id == id && !m.incoming);
    if (i >= 0 && (from == null || messages[i].status == from)) {
      messages[i] = messages[i].withStatus(status);
    }
  }

  @override
  Future<List<MeshMessage>> all() async =>
      [...messages]..sort((a, b) => a.time.compareTo(b.time));

  MeshMessage byText(String text) => messages.firstWhere((m) => m.text == text);
}

class FakeAuthRepository implements AuthRepository {
  Session? session = const Session.asGuest();

  @override
  Future<Session?> restore() async => session;

  @override
  Future<Session> register(String name, String login, String password) async =>
      session = Session(name: name, login: login);

  @override
  Future<Session> signIn(String login, String password) async =>
      throw const AuthException('wrong');

  @override
  Future<Session> guest() async => session = const Session.asGuest();

  @override
  Future<void> signOut() async => session = null;

  @override
  Future<void> deleteAccount() async => session = null;
}

/// Behaves like Nearby Connections between two phones next to each other:
/// found, a request with the same code on both, connected only when both
/// accept, messages only while connected.
class FakeNativeBridge implements NativeBridge {
  final events = StreamController<MeshEvent>.broadcast();
  FakeNativeBridge? other;
  String name = '';
  bool started = false;
  bool accepted = false;
  bool connected = false;
  bool? bluetooth = true;
  bool playServices = true;
  int alarms = 0;

  @override
  Future<int?> battery() async => 71;

  @override
  Future<bool> dial(String number) async => true;

  @override
  Future<bool> sms(String number, String body) async => true;

  @override
  Future<void> alarm() async => alarms++;

  @override
  Future<MeshDeviceStatus> meshStatus() async =>
      MeshDeviceStatus(bluetooth: bluetooth, playServices: playServices);

  @override
  Future<bool> openBluetoothSettings() async => true;

  @override
  Future<bool> meshPermissions() async => true;

  @override
  Future<void> meshStart(String n) async {
    name = n;
    started = true;
    final peer = other;
    if (peer != null && peer.started) {
      events.add(MeshEvent('found', 'peer', text: peer.name));
      peer.events.add(MeshEvent('found', 'peer', text: name));
    }
  }

  @override
  Future<void> meshStop() async => started = false;

  @override
  Future<bool> meshConnect(String id) async {
    final peer = other;
    if (peer == null || !peer.started) return false;
    events.add(MeshEvent('request', 'peer', text: peer.name, code: '4821'));
    peer.events.add(MeshEvent('request', 'peer',
        text: name, code: '4821', incoming: true));
    return true;
  }

  @override
  Future<bool> meshAccept(String id) async {
    final peer = other;
    if (peer == null) return false;
    accepted = true;
    if (peer.accepted) {
      connected = peer.connected = true;
      accepted = peer.accepted = false;
      events.add(MeshEvent('connected', 'peer', text: peer.name));
      peer.events.add(MeshEvent('connected', 'peer', text: name));
    }
    return true;
  }

  @override
  Future<bool> meshReject(String id) async {
    final peer = other;
    accepted = false;
    events.add(const MeshEvent('rejected', 'peer'));
    peer?.events.add(const MeshEvent('rejected', 'peer'));
    return true;
  }

  @override
  Future<void> meshDisconnect(String id) async {
    final peer = other;
    connected = false;
    events.add(const MeshEvent('disconnected', 'peer'));
    if (peer != null) {
      peer.connected = false;
      peer.events.add(const MeshEvent('disconnected', 'peer'));
    }
  }

  @override
  Future<bool> meshSend(String id, String text) async {
    final peer = other;
    if (!connected || peer == null) return false;
    peer.events.add(MeshEvent('message', 'peer', text: text));
    return true;
  }

  @override
  Stream<MeshEvent> get meshEvents => events.stream;
}

class FakeBookingRepository implements BookingRepository {
  final List<Booking> all = [];

  @override
  Future<List<Booking>> loadAll() async => [...all];

  @override
  Future<void> add(String serviceId, DateTime date) async => all
      .add(Booking(id: '${all.length}', serviceId: serviceId, date: date));

  @override
  Future<void> cancel(String id) async => all.removeWhere((b) => b.id == id);
}

class FakeTripRepository implements TripRepository {
  @override
  Future<void> start(Trip trip) async {}

  @override
  Future<void> addPoint(Trip trip) async {}

  @override
  Future<void> finish(Trip trip) async {}

  @override
  Future<Trip?> loadOpen() async => null;

  @override
  Future<List<TripSummary>> history() async => [];
}

class FakeHazardRepository implements HazardRepository {
  @override
  Future<List<HazardReport>> loadAll() async => [];

  @override
  Future<void> add(HazardReport report, {String? photo}) async {}

  @override
  Future<void> delete(HazardReport report) async {}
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
  Fakes([String sender = '0a0a0a0a-0a0a-4a0a-8a0a-0a0a0a0a0a0a'])
      : mesh = FakeMeshRepository(sender);

  final profile = FakeProfileRepository();
  final equipment = FakeEquipmentRepository();
  final packages = FakePackageRepository();
  final FakeMeshRepository mesh;
  final auth = FakeAuthRepository();
  final native = FakeNativeBridge();
  final bookings = FakeBookingRepository();

  List<Override> get overrides => [
        authRepositoryProvider.overrideWithValue(auth),
        nativeBridgeProvider.overrideWithValue(native),
        bookingRepositoryProvider.overrideWithValue(bookings),
        tripRepositoryProvider.overrideWithValue(FakeTripRepository()),
        hazardRepositoryProvider.overrideWithValue(FakeHazardRepository()),
        profileRepositoryProvider.overrideWithValue(profile),
        equipmentRepositoryProvider.overrideWithValue(equipment),
        packageRepositoryProvider.overrideWithValue(packages),
        meshRepositoryProvider.overrideWithValue(mesh),
        routeRepositoryProvider.overrideWithValue(FakeRouteRepository()),
        serviceRepositoryProvider.overrideWithValue(FakeServiceRepository()),
        weatherRepositoryProvider.overrideWithValue(FakeWeatherRepository()),
        locationServiceProvider.overrideWithValue(FakeLocationService()),
        settingsRepositoryProvider.overrideWithValue(FakeSettingsRepository()),
        riskHistoryProvider.overrideWithValue(FakeRiskHistory()),
        offlineMapServiceProvider.overrideWithValue(FakeOfflineMaps()),
        onlineProvider.overrideWith((ref) => Stream.value(false)),
        mapsEnabledProvider.overrideWithValue(false),
      ];
}

/// Shows [child] on a tall screen, so that nothing has to be scrolled.
Future<void> pumpApp(WidgetTester tester, Fakes fakes, Widget child,
    {Size size = const Size(800, 5200)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
      ProviderScope(
          key: UniqueKey(), overrides: fakes.overrides, child: child));
  await settle(tester);
}

/// pumpAndSettle would never finish while a skeleton is pulsing.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}
