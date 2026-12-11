import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safetoo/features/together/data/together_api.dart';
import 'package:safetoo/features/together/domain/group_trip.dart';
import 'package:safetoo/features/assistant/application/assistant_controller.dart';
import 'package:safetoo/features/safe_fall/application/safe_fall_controller.dart';
import 'package:safetoo/features/safe_fall/domain/fall_detector.dart';
import 'package:safetoo/core/location/location_service.dart';
import 'package:safetoo/core/media/route_photos.dart';
import 'package:safetoo/core/native/native_bridge.dart';
import 'package:safetoo/core/network/connectivity_service.dart';
import 'package:safetoo/features/authentication/data/auth.dart';
import 'package:safetoo/features/community/application/crowd_sync.dart';
import 'package:safetoo/features/community/data/crowd_api.dart';
import 'package:safetoo/features/community/data/hazard_reports.dart';
import 'package:safetoo/features/community/domain/hazard.dart';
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
  FakeTripRepository([this.done = const []]);
  final List<TripSummary> done;

  @override
  Future<void> start(Trip trip) async {}

  @override
  Future<void> addPoint(Trip trip) async {}

  @override
  Future<void> finish(Trip trip) async {}

  @override
  Future<Trip?> loadOpen() async => null;

  @override
  Future<List<TripSummary>> history() async => done;
}

class FakeSafeFallStore implements SafeFallStore {
  bool on = true;

  @override
  Future<bool> enabled() async => on;

  @override
  Future<void> setEnabled(bool value) async => on = value;
}

class FakeAssistantApi implements AssistantApi {
  String answer = 'Ответ ассистента';
  AssistantException? fail;
  Map<String, Object?>? lastContext;
  List<ChatEntry>? lastHistory;
  String? lastLanguage;

  @override
  Future<String> ask(String baseUrl, CrowdIdentity me,
      {required String language,
      required List<ChatEntry> history,
      required Map<String, Object?> context}) async {
    lastContext = context;
    lastHistory = history;
    lastLanguage = language;
    final f = fail;
    if (f != null) throw f;
    return answer;
  }
}

class MemoryTogetherCache implements TogetherCache {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

/// The Бирге rules of backend/main.py in memory; phones can share one.
class FakeTogetherServer implements TogetherApi {
  bool online = true;
  final Map<String, Map<String, dynamic>> trips = {};
  final Map<String, Map<String, Map<String, dynamic>>> members = {};
  final Map<String, List<Map<String, dynamic>>> chat = {};
  final List<String> reports = [];

  void _check() {
    if (!online) throw const TogetherException(TogetherError.unreachable);
  }

  GroupTrip _out(String id, String me) {
    final t = trips[id]!;
    final ms = members[id]!;
    final mine = ms[me];
    final inside = mine?['status'] == 'APPROVED';
    final owner = t['owner'] == me;
    return GroupTrip.fromJson({
      ...t,
      'trip_id': id,
      'is_owner': owner,
      'my_status': mine?['status'],
      'going': ms.values.where((m) => m['status'] == 'APPROVED').length,
      'requests':
          owner ? ms.values.where((m) => m['status'] == 'REQUESTED').length : 0,
      'owner_name': ms[t['owner']]!['name'],
      'members': [
        for (final e in ms.entries)
          if (e.value['status'] == 'APPROVED' ||
              (owner && e.value['status'] == 'REQUESTED') ||
              e.key == me)
            {
              ...e.value,
              'user_id': e.key,
              'is_owner': e.key == t['owner'],
              'phone': (inside && e.value['status'] == 'APPROVED') || e.key == me
                  ? e.value['phone']
                  : null,
            },
      ],
    });
  }

  @override
  Future<List<GroupTrip>> list(String base, CrowdIdentity me,
      {String? routeId}) async {
    _check();
    return [
      for (final id in trips.keys)
        if (routeId == null || trips[id]!['route_id'] == routeId)
          _out(id, me.userId),
    ];
  }

  @override
  Future<GroupTrip> get(String base, CrowdIdentity me, String id) async {
    _check();
    return _out(id, me.userId);
  }

  @override
  Future<GroupTrip> create(String base, CrowdIdentity me, NewTrip trip) async {
    _check();
    final j = trip.toJson();
    trips[trip.id] = {...j, 'owner': me.userId, 'status': 'OPEN'};
    members[trip.id] = {
      me.userId: {
        'name': trip.name,
        'experience': trip.experience,
        'hikes': trip.hikes,
        'phone': trip.phone,
        'message': '',
        'status': 'APPROVED',
      },
    };
    return _out(trip.id, me.userId);
  }

  @override
  Future<GroupTrip> join(String base, CrowdIdentity me, String id,
      {required String name,
      required String experience,
      required int hikes,
      required String phone,
      required String message,
      required bool adult}) async {
    _check();
    if (!adult) throw const TogetherException(TogetherError.rejected, 'adults');
    members[id]![me.userId] = {
      'name': name,
      'experience': experience,
      'hikes': hikes,
      'phone': phone,
      'message': message,
      'status': 'REQUESTED',
    };
    return _out(id, me.userId);
  }

  @override
  Future<GroupTrip> decide(String base, CrowdIdentity me, String id,
      String userId, bool approve) async {
    _check();
    if (trips[id]!['owner'] != me.userId) {
      throw const TogetherException(TogetherError.rejected, 'organiser only');
    }
    members[id]![userId]!['status'] = approve ? 'APPROVED' : 'REJECTED';
    return _out(id, me.userId);
  }

  @override
  Future<GroupTrip> leave(String base, CrowdIdentity me, String id) async {
    _check();
    members[id]![me.userId]!['status'] = 'LEFT';
    return _out(id, me.userId);
  }

  @override
  Future<GroupTrip> cancel(String base, CrowdIdentity me, String id) async {
    _check();
    trips[id]!['status'] = 'CANCELLED';
    return _out(id, me.userId);
  }

  @override
  Future<GroupTrip> checkIn(
      String base, CrowdIdentity me, String id, bool back) async {
    _check();
    members[id]![me.userId]![back ? 'back_at' : 'started_at'] =
        DateTime.now().toUtc().toIso8601String();
    return _out(id, me.userId);
  }

  @override
  Future<List<TripChatMessage>> messages(
      String base, CrowdIdentity me, String id) async {
    _check();
    return [
      for (final m in chat[id] ?? const <Map<String, dynamic>>[])
        TripChatMessage.fromJson({...m, 'mine': m['user'] == me.userId}),
    ];
  }

  @override
  Future<List<TripChatMessage>> say(
      String base, CrowdIdentity me, String id, String text) async {
    _check();
    (chat[id] ??= []).add({
      'user': me.userId,
      'name': members[id]![me.userId]!['name'],
      'text': text,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    });
    return messages(base, me, id);
  }

  @override
  Future<void> report(
      String base, CrowdIdentity me, String id, String reason) async {
    _check();
    reports.add(reason);
  }
}

class FakeCrowdRepository implements CrowdRepository {
  FakeCrowdRepository(this.me);
  final CrowdIdentity me;
  final Map<String, HazardReport> rows = {};
  String? url;
  DateTime? last;

  @override
  Future<CrowdIdentity> identity() async => me;

  @override
  Future<List<HazardReport>> all() async =>
      rows.values.toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  @override
  Future<HazardReport> create(HazardReport report, {String? photo}) async {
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
      photoPath: photo,
      createdAt: report.createdAt,
      updatedAt: report.updatedAt,
      mine: true,
    );
    rows.putIfAbsent(x.id, () => x);
    return x;
  }

  @override
  Future<void> setSync(String id, SyncStatus status, {String? error}) async {
    final r = rows[id];
    if (r != null) {
      rows[id] = r.copyWith(sync: status, syncError: error, clearError: error == null);
    }
  }

  @override
  Future<void> setVote(String id, Vote vote, SyncStatus status) async {
    final r = rows[id];
    if (r != null) rows[id] = r.copyWith(myVote: vote, voteSync: status);
  }

  @override
  Future<void> saveFromServer(List<HazardReport> reports) async {
    for (final r in reports) {
      final o = rows[r.id];
      if (o == null) {
        rows[r.id] = r;
        continue;
      }
      if (o.mine && r.userId.isNotEmpty && r.userId != o.userId) continue;
      final keepVote = o.voteSync != SyncStatus.synced && o.myVote != null;
      rows[r.id] = o.copyWith(
        verification: r.verification,
        confirmations: r.confirmations,
        photoUrl: r.photoUrl,
        updatedAt: r.updatedAt,
        sync: SyncStatus.synced,
        clearError: true,
        myVote: keepVote ? o.myVote : r.myVote,
        voteSync: keepVote ? o.voteSync : SyncStatus.synced,
      );
    }
  }

  @override
  Future<void> deleteLocal(String id) async {
    final r = rows[id];
    if (r != null && r.mine && r.sync != SyncStatus.synced) rows.remove(id);
  }

  @override
  Future<String?> serverUrl() async => url;

  @override
  Future<void> setServerUrl(String? value) async => url = value;

  @override
  Future<DateTime?> lastUpdate() async => last;

  @override
  Future<void> setLastUpdate(DateTime time) async => last = time;

  HazardReport byText(String text) =>
      rows.values.firstWhere((r) => r.description == text);
}

/// The rules of backend/main.py, in memory. Several phones can share one.
class FakeCrowdServer implements CrowdApi {
  bool online = true;
  final Map<String, Map<String, dynamic>> reports = {};
  final Map<String, Map<String, String>> votes = {};
  int creates = 0;

  void _check() {
    if (!online) {
      throw const CrowdApiException(CrowdError.unreachable, 'offline');
    }
  }

  Map<String, dynamic> _out(String id, String me) {
    final r = reports[id]!;
    final v = votes[id] ?? const {};
    final confirms = v.values.where((x) => x == 'confirm').length;
    final resolves = v.values.where((x) => x == 'resolve').length;
    return {
      ...r,
      'verification_status': resolves >= 3
          ? 'RESOLVED'
          : confirms >= 3
              ? 'COMMUNITY_CONFIRMED'
              : 'UNVERIFIED',
      'confirmation_count': confirms,
      'my_vote': v[me],
    };
  }

  @override
  Future<HazardReport> create(String baseUrl, CrowdIdentity me, HazardReport report,
      {List<int>? photo, String? photoType}) async {
    _check();
    creates++;
    final old = reports[report.id];
    if (old != null && old['user_id'] != me.userId) {
      throw const CrowdApiException(CrowdError.rejected, '409');
    }
    reports.putIfAbsent(
        report.id,
        () => {
              ...report.toCreateJson(),
              'user_id': me.userId,
              'updated_at': DateTime.now().toUtc().toIso8601String(),
              'photo_url': photo == null ? null : '/api/hazards/${report.id}/photo',
            });
    return HazardReport.fromServer(_out(report.id, me.userId), me.userId);
  }

  @override
  Future<List<HazardReport>> list(String baseUrl, CrowdIdentity me) async {
    _check();
    return [
      for (final id in reports.keys)
        HazardReport.fromServer(_out(id, me.userId), me.userId),
    ];
  }

  @override
  Future<HazardReport> get(String baseUrl, CrowdIdentity me, String id) async {
    _check();
    return HazardReport.fromServer(_out(id, me.userId), me.userId);
  }

  @override
  Future<HazardReport> vote(
      String baseUrl, CrowdIdentity me, String id, Vote vote) async {
    _check();
    if (reports[id]?['user_id'] == me.userId) {
      throw const CrowdApiException(CrowdError.rejected, '403');
    }
    (votes[id] ??= {})[me.userId] = vote.name;
    return HazardReport.fromServer(_out(id, me.userId), me.userId);
  }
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
  Fakes([String sender = '0a0a0a0a-0a0a-4a0a-8a0a-0a0a0a0a0a0a', FakeCrowdServer? server])
      : mesh = FakeMeshRepository(sender),
        crowd = FakeCrowdRepository(CrowdIdentity(sender, 'token-$sender')),
        server = server ?? FakeCrowdServer();

  final profile = FakeProfileRepository();
  final equipment = FakeEquipmentRepository();
  final packages = FakePackageRepository();
  final FakeMeshRepository mesh;
  final auth = FakeAuthRepository();
  final native = FakeNativeBridge();
  final bookings = FakeBookingRepository();
  final FakeCrowdRepository crowd;
  final FakeCrowdServer server;
  List<TripSummary> trips = const [];
  bool online = false;
  final motion = StreamController<MotionSample>.broadcast();
  final fallStore = FakeSafeFallStore();
  final assistant = FakeAssistantApi();
  final MemoryTogetherCache togetherCache = MemoryTogetherCache();
  late FakeTogetherServer together = FakeTogetherServer();

  List<Override> get overrides => [
        authRepositoryProvider.overrideWithValue(auth),
        nativeBridgeProvider.overrideWithValue(native),
        bookingRepositoryProvider.overrideWithValue(bookings),
        tripRepositoryProvider.overrideWithValue(FakeTripRepository(trips)),
        crowdRepositoryProvider.overrideWithValue(crowd),
        crowdApiProvider.overrideWithValue(server),
        networkChangesProvider.overrideWith((ref) => const Stream.empty()),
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
        onlineProvider.overrideWith((ref) => Stream.value(online)),
        motionSamplesProvider.overrideWithValue(motion.stream),
        safeFallStoreProvider.overrideWithValue(fallStore),
        assistantApiProvider.overrideWithValue(assistant),
        togetherApiProvider.overrideWithValue(together),
        togetherCacheProvider.overrideWithValue(togetherCache),
        mapsEnabledProvider.overrideWithValue(false),
        routePhotosEnabledProvider.overrideWithValue(false),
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
