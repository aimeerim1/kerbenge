import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/native/native_bridge.dart';
import '../../emergency/data/sos_repository.dart';
import '../../profile/data/profile_repository.dart';
import '../domain/mesh_message.dart';

enum MeshStatus { off, starting, on, noPermission, failed }

class MeshState {
  const MeshState({
    this.status = MeshStatus.off,
    this.peers = const {},
    this.lastReceived,
  });

  final MeshStatus status;

  /// Connected phones: endpoint id to the owner's name.
  final Map<String, String> peers;

  /// The newest message from another tourist.
  final SosMessage? lastReceived;

  MeshState copyWith({
    MeshStatus? status,
    Map<String, String>? peers,
    SosMessage? lastReceived,
  }) =>
      MeshState(
        status: status ?? this.status,
        peers: peers ?? this.peers,
        lastReceived: lastReceived ?? this.lastReceived,
      );
}

/// SafeMesh: SOS messages between phones without internet. A message is kept
/// and sent again whenever a new phone connects.
class MeshController extends Notifier<MeshState> {
  StreamSubscription<MeshEvent>? _events;

  NativeBridge get _native => ref.read(nativeBridgeProvider);
  SosRepository get _sos => ref.read(sosRepositoryProvider);

  @override
  MeshState build() {
    ref.onDispose(() => _events?.cancel());
    return const MeshState();
  }

  Future<void> start() async {
    if (state.status == MeshStatus.starting || state.status == MeshStatus.on) {
      return;
    }
    state = const MeshState(status: MeshStatus.starting);
    try {
      if (!await _native.meshPermissions()) {
        state = const MeshState(status: MeshStatus.noPermission);
        return;
      }
      final id = await _sos.senderId();
      final name =
          ref.read(profileProvider).valueOrNull?.name.trim() ?? '';
      await _events?.cancel();
      _events = _native.meshEvents.listen(_onEvent,
          onError: (Object e) => debugPrint('Mesh events: $e'));
      // The id comes first: it decides which phone asks for the connection.
      final shown = name.length > 24 ? name.substring(0, 24) : name;
      await _native.meshStart('${id.substring(0, 8)}|$shown');
      state = state.copyWith(status: MeshStatus.on);
    } catch (e) {
      debugPrint('Mesh did not start: $e');
      await _events?.cancel();
      _events = null;
      state = const MeshState(status: MeshStatus.failed);
    }
  }

  Future<void> stop() async {
    await _events?.cancel();
    _events = null;
    try {
      await _native.meshStop();
    } catch (e) {
      debugPrint('Mesh did not stop: $e');
    }
    state = const MeshState();
  }

  /// Sends a new message to every connected phone.
  Future<void> broadcast(SosMessage m) async {
    for (final id in state.peers.keys.toList()) {
      await _send(id, m);
    }
  }

  Future<void> _onEvent(MeshEvent e) async {
    try {
      switch (e.event) {
        case 'connected':
          final bar = e.text.indexOf('|');
          final name = bar < 0 ? e.text : e.text.substring(bar + 1);
          state = state.copyWith(peers: {...state.peers, e.id: name});
          await _sendWaiting(e.id);
        case 'disconnected':
          state = state.copyWith(peers: {...state.peers}..remove(e.id));
        case 'message':
          await _onMessage(e.id, e.text);
      }
    } catch (error) {
      debugPrint('Mesh event failed: $error');
    }
  }

  Future<void> _sendWaiting(String peer) async {
    final now = DateTime.now();
    for (final m in await _sos.loadAll()) {
      if (m.expires.isBefore(now)) continue;
      if (m.incoming ? m.hops < maxHops : m.status != statusConfirmed) {
        await _send(peer, m);
      }
    }
  }

  Future<void> _send(String peer, SosMessage m) async {
    final ok = await _native.meshSend(peer, encodeSos(m));
    if (!ok || m.incoming) return;
    // The confirmation may have arrived first: it must not be overwritten.
    await _sos.setStatus(m.id, statusSent, from: statusCreated);
    ref.invalidate(sosMessagesProvider);
  }

  Future<void> _onMessage(String peer, String raw) async {
    final packet = decodePacket(raw, DateTime.now());
    switch (packet) {
      case null:
        debugPrint('Mesh: an unreadable message was ignored');
      case AckPacket(:final messageId):
        final mine = (await _sos.loadAll())
            .any((m) => m.id == messageId && !m.incoming);
        if (mine) await _sos.setStatus(messageId, statusConfirmed);
        ref.invalidate(sosMessagesProvider);
      case SosPacket(message: final m):
        if (m.senderId == await _sos.senderId()) return; // Our own, returned.
        final isNew = await _sos.saveReceived(m);
        await _native.meshSend(peer, encodeAck(m.id));
        if (!isNew) return;
        ref.invalidate(sosMessagesProvider);
        state = state.copyWith(lastReceived: m);
        if (m.hops < maxHops) {
          for (final other in state.peers.keys.toList()) {
            if (other != peer) await _send(other, m);
          }
        }
    }
  }
}

final meshProvider =
    NotifierProvider<MeshController, MeshState>(MeshController.new);
