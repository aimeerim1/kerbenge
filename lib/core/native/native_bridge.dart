import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class MeshEvent {
  const MeshEvent(this.event, this.id,
      {this.text = '', this.code = '', this.incoming = false});

  /// found, lost, request, connected, rejected, disconnected or message.
  final String event;
  final String id;

  /// The other phone's name, or the message.
  final String text;

  /// 4-digit code shown on both phones before they connect.
  final String code;

  /// True when the other phone asked for the connection.
  final bool incoming;
}

class MeshDeviceStatus {
  const MeshDeviceStatus({required this.bluetooth, required this.playServices});

  /// Null when the phone does not report it.
  final bool? bluetooth;
  final bool playServices;
}

/// Android features that are implemented in tool/android/MainActivity.kt.
abstract class NativeBridge {
  /// 0..100, or null when the phone does not report it.
  Future<int?> battery();

  /// Opens the dialer. It never calls by itself.
  Future<bool> dial(String number);

  /// Opens the SMS app with a ready text. It never sends by itself.
  Future<bool> sms(String number, String body);

  /// A short alarm sound.
  Future<void> alarm();

  Future<MeshDeviceStatus> meshStatus();
  Future<bool> openBluetoothSettings();
  Future<bool> meshPermissions();
  Future<void> meshStart(String name);
  Future<void> meshStop();
  Future<bool> meshConnect(String id);
  Future<bool> meshAccept(String id);
  Future<bool> meshReject(String id);
  Future<void> meshDisconnect(String id);
  Future<bool> meshSend(String id, String text);
  Stream<MeshEvent> get meshEvents;
}

class AndroidBridge implements NativeBridge {
  const AndroidBridge();

  static const _channel = MethodChannel('safetoo/native');
  static const _events = EventChannel('safetoo/mesh_events');

  @override
  Future<int?> battery() async {
    try {
      final v = await _channel.invokeMethod<int>('battery');
      return v != null && v >= 0 && v <= 100 ? v : null;
    } catch (_) {
      return null;
    }
  }

  Future<bool> _bool(String method, [Map<String, String> args = const {}]) async {
    try {
      return await _channel.invokeMethod<bool>(method, args) ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> dial(String number) => _bool('dial', {'number': number});

  @override
  Future<bool> sms(String number, String body) =>
      _bool('sms', {'number': number, 'body': body});

  @override
  Future<void> alarm() async {
    try {
      await _channel.invokeMethod<void>('alarm');
    } catch (_) {
      // The visual alert is enough.
    }
  }

  @override
  Future<MeshDeviceStatus> meshStatus() async {
    try {
      final m = await _channel.invokeMethod<Map<Object?, Object?>>('meshStatus');
      return MeshDeviceStatus(
        bluetooth: m?['bluetooth'] as bool?,
        playServices: m?['playServices'] as bool? ?? false,
      );
    } catch (_) {
      return const MeshDeviceStatus(bluetooth: null, playServices: false);
    }
  }

  @override
  Future<bool> openBluetoothSettings() => _bool('openBluetoothSettings');

  @override
  Future<bool> meshPermissions() => _bool('meshPermissions');

  @override
  Future<void> meshStart(String name) =>
      _channel.invokeMethod<void>('meshStart', {'name': name});

  @override
  Future<void> meshStop() => _channel.invokeMethod<void>('meshStop');

  @override
  Future<bool> meshConnect(String id) => _bool('meshConnect', {'id': id});

  @override
  Future<bool> meshAccept(String id) => _bool('meshAccept', {'id': id});

  @override
  Future<bool> meshReject(String id) => _bool('meshReject', {'id': id});

  @override
  Future<void> meshDisconnect(String id) async {
    try {
      await _channel.invokeMethod<void>('meshDisconnect', {'id': id});
    } catch (_) {
      // Already gone.
    }
  }

  @override
  Future<bool> meshSend(String id, String text) =>
      _bool('meshSend', {'id': id, 'text': text});

  @override
  Stream<MeshEvent> get meshEvents =>
      _events.receiveBroadcastStream().map((e) {
        final m = e as Map;
        return MeshEvent(
          m['event'] as String,
          m['id'] as String,
          text: m['text'] as String? ?? '',
          code: m['code'] as String? ?? '',
          incoming: m['incoming'] as bool? ?? false,
        );
      });
}

final nativeBridgeProvider =
    Provider<NativeBridge>((ref) => const AndroidBridge());
