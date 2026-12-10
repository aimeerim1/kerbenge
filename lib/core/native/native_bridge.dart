import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class MeshEvent {
  const MeshEvent(this.event, this.id, this.text);

  /// found, lost, connected, disconnected or message.
  final String event;
  final String id;
  final String text;
}

/// Android features that are implemented in tool/android/MainActivity.kt.
abstract class NativeBridge {
  /// 0..100, or null when the phone does not report it.
  Future<int?> battery();

  /// Opens the dialer. It never calls by itself.
  Future<bool> dial(String number);

  /// Opens the SMS app with a ready text. It never sends by itself.
  Future<bool> sms(String number, String body);

  Future<bool> meshPermissions();
  Future<void> meshStart(String name);
  Future<void> meshStop();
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

  Future<bool> _open(String method, Map<String, String> args) async {
    try {
      return await _channel.invokeMethod<bool>(method, args) ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> dial(String number) => _open('dial', {'number': number});

  @override
  Future<bool> sms(String number, String body) =>
      _open('sms', {'number': number, 'body': body});

  @override
  Future<bool> meshPermissions() => _open('meshPermissions', const {});

  @override
  Future<void> meshStart(String name) =>
      _channel.invokeMethod<void>('meshStart', {'name': name});

  @override
  Future<void> meshStop() => _channel.invokeMethod<void>('meshStop');

  @override
  Future<bool> meshSend(String id, String text) =>
      _open('meshSend', {'id': id, 'text': text});

  @override
  Stream<MeshEvent> get meshEvents =>
      _events.receiveBroadcastStream().map((e) {
        final m = e as Map;
        return MeshEvent(
            m['event'] as String, m['id'] as String, m['text'] as String);
      });
}

final nativeBridgeProvider =
    Provider<NativeBridge>((ref) => const AndroidBridge());
