import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:sqflite/sqflite.dart';

import '../../../core/database/app_database.dart';
import '../../../core/native/native_bridge.dart';
import '../../localization/localization.dart';
import '../../mesh_network/application/mesh_controller.dart';
import '../../navigation/data/trip_controller.dart';
import '../domain/fall_detector.dart';

/// Seconds the person has to answer before SOS starts.
const fallCountdown = Duration(seconds: 30);

/// The phone's motion: accelerometer readings with the latest gyroscope value.
final motionSamplesProvider = Provider<Stream<MotionSample>>((ref) {
  var gyro = 0.0;
  final start = DateTime.now();
  final gyroSub =
      gyroscopeEventStream(samplingPeriod: SensorInterval.gameInterval).listen(
          (e) => gyro = math.sqrt(e.x * e.x + e.y * e.y + e.z * e.z),
          onError: (Object e) => debugPrint('Gyroscope: $e'));
  ref.onDispose(gyroSub.cancel);
  return accelerometerEventStream(samplingPeriod: SensorInterval.gameInterval)
      .map((e) => MotionSample(
          DateTime.now().difference(start).inMilliseconds, e.x, e.y, e.z, gyro));
});

/// Whether SafeFall is switched on (kept on the phone).
abstract class SafeFallStore {
  Future<bool> enabled();
  Future<void> setEnabled(bool value);
}

class SqliteSafeFallStore implements SafeFallStore {
  SqliteSafeFallStore(this._db);
  final AppDatabase _db;

  @override
  Future<bool> enabled() async {
    final db = await _db.instance;
    final rows = await db.query('app_settings',
        where: 'key = ?', whereArgs: ['safefall_enabled'], limit: 1);
    return rows.isEmpty || rows.first['value'] != 'false';
  }

  @override
  Future<void> setEnabled(bool value) async {
    final db = await _db.instance;
    await db.insert('app_settings', {'key': 'safefall_enabled', 'value': '$value'},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }
}

final safeFallStoreProvider = Provider<SafeFallStore>(
    (ref) => SqliteSafeFallStore(ref.watch(databaseProvider)));

class FallAlert {
  const FallAlert({required this.at, required this.deadline, required this.test});
  final DateTime at;
  final DateTime deadline;
  final bool test;
}

class SafeFallState {
  const SafeFallState({
    this.enabled = true,
    this.monitoring = false,
    this.sensorError = false,
    this.alert,
    this.sosId,
    this.sosError = false,
    this.alarmOn = false,
  });

  final bool enabled;

  /// Sensors are being read (SafeFall on and a hike under way).
  final bool monitoring;
  final bool sensorError;
  final FallAlert? alert;

  /// The SafeMesh SOS made after the countdown.
  final String? sosId;
  final bool sosError;
  final bool alarmOn;

  bool get sosStarted => sosId != null || sosError;

  SafeFallState copyWith({
    bool? enabled,
    bool? monitoring,
    bool? sensorError,
    FallAlert? alert,
    bool clearAlert = false,
    String? sosId,
    bool clearSos = false,
    bool? sosError,
    bool? alarmOn,
  }) =>
      SafeFallState(
        enabled: enabled ?? this.enabled,
        monitoring: monitoring ?? this.monitoring,
        sensorError: sensorError ?? this.sensorError,
        alert: clearAlert ? null : (alert ?? this.alert),
        sosId: clearSos ? null : (sosId ?? this.sosId),
        sosError: clearSos ? false : (sosError ?? this.sosError),
        alarmOn: alarmOn ?? this.alarmOn,
      );
}

/// Watches the sensors during a hike. On a possible fall it asks the person
/// for 30 seconds; with no answer it starts the existing SafeMesh SOS with
/// GPS coordinates and sounds the alarm. Nothing here says that anyone has
/// received the SOS: that is shown only from the SafeMesh status.
class SafeFallController extends Notifier<SafeFallState> {
  final _detector = FallDetector();
  StreamSubscription<MotionSample>? _sub;
  Timer? _countdown;
  Timer? _alarm;

  @override
  SafeFallState build() {
    ref.listen(tripProvider, (_, _) => _update(), fireImmediately: false);
    ref.onDispose(() {
      _sub?.cancel();
      _countdown?.cancel();
      _alarm?.cancel();
    });
    Future.microtask(() async {
      try {
        final on = await ref.read(safeFallStoreProvider).enabled();
        state = state.copyWith(enabled: on);
      } catch (e) {
        debugPrint('SafeFall setting: $e');
      }
      _update();
    });
    return const SafeFallState();
  }

  bool get _hiking => ref.read(tripProvider).valueOrNull != null;

  void _update() {
    final want = state.enabled && _hiking;
    if (want && _sub == null) {
      _detector.reset();
      try {
        _sub = ref.read(motionSamplesProvider).listen(
          _onSample,
          onError: (Object e) {
            debugPrint('SafeFall sensors: $e');
            state = state.copyWith(sensorError: true, monitoring: false);
            _sub?.cancel();
            _sub = null;
          },
        );
        state = state.copyWith(monitoring: true, sensorError: false);
      } catch (e) {
        debugPrint('SafeFall sensors: $e');
        state = state.copyWith(sensorError: true, monitoring: false);
      }
    } else if (!want && _sub != null) {
      _sub?.cancel();
      _sub = null;
      state = state.copyWith(monitoring: false);
    }
  }

  void _onSample(MotionSample s) {
    if (state.alert != null) return;
    if (_detector.add(s)) _start(test: false);
  }

  Future<void> setEnabled(bool on) async {
    state = state.copyWith(enabled: on);
    try {
      await ref.read(safeFallStoreProvider).setEnabled(on);
    } catch (e) {
      debugPrint('SafeFall setting: $e');
    }
    _update();
  }

  /// Test mode: the same steps as a real fall, marked TEST.
  void simulate() => _start(test: true);

  void _start({required bool test}) {
    if (state.alert != null) return;
    final now = DateTime.now();
    state = state.copyWith(
      alert: FallAlert(at: now, deadline: now.add(fallCountdown), test: test),
      clearSos: true,
    );
    _countdown?.cancel();
    _countdown = Timer(fallCountdown, sendSos);
    unawaited(HapticFeedback.heavyImpact().catchError((Object _) {}));
    _startAlarm(every: const Duration(seconds: 10));
  }

  /// "I am fine".
  void cancel() {
    _countdown?.cancel();
    _stopAlarm();
    state = state.copyWith(clearAlert: true, clearSos: true);
    _detector.reset();
  }

  /// No answer, or "I need help now".
  Future<void> sendSos() async {
    final alert = state.alert;
    if (alert == null || state.sosStarted) return;
    _countdown?.cancel();
    final t = ref.read(trProvider);
    try {
      final m = await ref.read(meshProvider.notifier).sendSos(
          t(alert.test ? 'fall.sos_text_test' : 'fall.sos_text'));
      state = state.copyWith(sosId: m.id);
    } catch (e) {
      debugPrint('SafeFall SOS: $e');
      state = state.copyWith(sosError: true);
    }
    // Loud and often, so that people nearby can find the phone.
    _startAlarm(every: const Duration(seconds: 6));
  }

  void stopAlarm() => _stopAlarm();

  /// Closes the SOS screen; the SOS message stays in SafeMesh.
  void close() {
    _countdown?.cancel();
    _stopAlarm();
    state = state.copyWith(clearAlert: true);
    _detector.reset();
  }

  void _startAlarm({required Duration every}) {
    _alarm?.cancel();
    void ring() {
      unawaited(ref.read(nativeBridgeProvider).alarm().catchError((Object e) {
        debugPrint('Alarm: $e');
      }));
    }

    ring();
    _alarm = Timer.periodic(every, (_) => ring());
    state = state.copyWith(alarmOn: true);
  }

  void _stopAlarm() {
    _alarm?.cancel();
    _alarm = null;
    state = state.copyWith(alarmOn: false);
  }
}

final safeFallProvider =
    NotifierProvider<SafeFallController, SafeFallState>(SafeFallController.new);
