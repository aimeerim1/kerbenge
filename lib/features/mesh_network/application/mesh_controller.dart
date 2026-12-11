import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/location/location_service.dart';
import '../../../core/native/native_bridge.dart';
import '../../profile/data/profile_repository.dart';
import '../data/mesh_repository.dart';
import '../domain/mesh_message.dart';

/// Localization keys: `mesh.mode.<name>`.
enum MeshMode { off, starting, on, noPermission, bluetoothOff, noPlayServices, failed }

/// Localization keys: `mesh.peer.<name>`.
enum PeerState { found, connecting, confirming, connected }

class MeshPeer {
  const MeshPeer(this.id, this.name, this.state);
  final String id;
  final String name;
  final PeerState state;

  MeshPeer to(PeerState s, [String? newName]) =>
      MeshPeer(id, newName ?? name, s);
}

/// A connection both users must accept after comparing [code].
class ConnectionRequest {
  const ConnectionRequest(this.peerId, this.name, this.code, this.incoming);
  final String peerId;
  final String name;
  final String code;
  final bool incoming;
}

class MeshState {
  const MeshState({
    this.mode = MeshMode.off,
    this.bluetooth,
    this.peers = const {},
    this.request,
    this.alert,
    this.error,
  });

  final MeshMode mode;
  final bool? bluetooth;
  final Map<String, MeshPeer> peers;
  final ConnectionRequest? request;

  /// The newest SOS from another phone.
  final MeshMessage? alert;

  /// Localization key of the last problem, if any.
  final String? error;

  bool get active => mode == MeshMode.on || mode == MeshMode.starting;

  List<MeshPeer> get connected =>
      [for (final p in peers.values) if (p.state == PeerState.connected) p];

  MeshState copyWith({
    MeshMode? mode,
    bool? bluetooth,
    Map<String, MeshPeer>? peers,
    ConnectionRequest? request,
    bool clearRequest = false,
    MeshMessage? alert,
    String? error,
    bool clearError = false,
  }) =>
      MeshState(
        mode: mode ?? this.mode,
        bluetooth: bluetooth ?? this.bluetooth,
        peers: peers ?? this.peers,
        request: clearRequest ? null : (request ?? this.request),
        alert: alert ?? this.alert,
        error: clearError ? null : (error ?? this.error),
      );
}

/// SafeMesh: text, location and SOS between phones without internet.
/// Messages wait in SQLite and are sent again whenever a phone connects.
class MeshController extends Notifier<MeshState> {
  StreamSubscription<MeshEvent>? _events;

  NativeBridge get _native => ref.read(nativeBridgeProvider);
  MeshRepository get _repo => ref.read(meshRepositoryProvider);

  @override
  MeshState build() {
    ref.onDispose(() => _events?.cancel());
    return const MeshState();
  }

  void _refresh() => ref.invalidate(meshMessagesProvider);

  Map<String, MeshPeer> _with(MeshPeer p) => {...state.peers, p.id: p};

  /// Re-reads Bluetooth and Play services, for the dashboard.
  Future<MeshDeviceStatus> checkDevice() async {
    final s = await _native.meshStatus();
    state = state.copyWith(bluetooth: s.bluetooth);
    return s;
  }

  Future<void> start() async {
    if (state.active) return;
    state = const MeshState(mode: MeshMode.starting);
    try {
      final device = await checkDevice();
      if (!device.playServices) {
        state = state.copyWith(mode: MeshMode.noPlayServices);
        return;
      }
      if (device.bluetooth == false) {
        state = state.copyWith(mode: MeshMode.bluetoothOff);
        return;
      }
      if (!await _native.meshPermissions()) {
        state = state.copyWith(mode: MeshMode.noPermission);
        return;
      }
      await _events?.cancel();
      _events = _native.meshEvents.listen(_onEvent,
          onError: (Object e) => debugPrint('Mesh events: $e'));
      await _native.meshStart(await _myName());
      state = state.copyWith(mode: MeshMode.on);
    } catch (e) {
      debugPrint('Mesh did not start: $e');
      await _events?.cancel();
      _events = null;
      state = state.copyWith(mode: MeshMode.failed);
    }
  }

  Future<String> _myName() async {
    final name = ref.read(profileProvider).valueOrNull?.name.trim() ?? '';
    final shown = name.isEmpty ? 'SafeToo' : name;
    return shown.length > 30 ? shown.substring(0, 30) : shown;
  }

  Future<void> stop() async {
    await _events?.cancel();
    _events = null;
    try {
      await _native.meshStop();
    } catch (e) {
      debugPrint('Mesh did not stop: $e');
    }
    await _requeue();
    state = MeshState(bluetooth: state.bluetooth);
  }

  Future<void> connect(String peerId) async {
    final peer = state.peers[peerId];
    if (peer == null) return;
    state = state.copyWith(
        peers: _with(peer.to(PeerState.connecting)), clearError: true);
    if (!await _native.meshConnect(peerId)) {
      final now = state.peers[peerId];
      if (now != null && now.state == PeerState.connecting) {
        state = state.copyWith(
            peers: _with(now.to(PeerState.found)), error: 'mesh.err_connect');
      }
    }
  }

  Future<void> accept() async {
    final r = state.request;
    if (r == null) return;
    state = state.copyWith(clearRequest: true);
    if (!await _native.meshAccept(r.peerId)) {
      state = state.copyWith(error: 'mesh.err_connect');
    }
  }

  Future<void> reject() async {
    final r = state.request;
    if (r == null) return;
    state = state.copyWith(clearRequest: true);
    await _native.meshReject(r.peerId);
  }

  Future<void> disconnect(String peerId) => _native.meshDisconnect(peerId);

  Future<void> sendText(String text) async {
    final t = text.trim();
    if (t.isEmpty) return;
    await _send(MeshType.text,
        t.length > maxTextLength ? t.substring(0, maxTextLength) : t);
  }

  /// Null when GPS gives no position; the message is then sent without it.
  Future<LocationFix?> _position() async {
    try {
      return await ref
          .read(locationServiceProvider)
          .current()
          .timeout(const Duration(seconds: 20));
    } catch (e) {
      debugPrint('No position for the message: $e');
      return null;
    }
  }

  /// Returns false when there is no position to send.
  Future<bool> sendLocation() async {
    final fix = await _position();
    if (fix == null) return false;
    await _send(MeshType.location, '', fix: fix);
    return true;
  }

  /// SOS in test mode. Sent without coordinates if GPS has none.
  Future<MeshMessage> sendSos(String description) async =>
      _send(MeshType.sos, description.trim(),
          fix: await _position(), test: true);

  Future<MeshMessage> _send(MeshType type, String text,
      {LocationFix? fix, bool test = false}) async {
    final now = DateTime.now();
    final m = MeshMessage(
      id: uuidV4(),
      senderId: await _repo.senderId(),
      senderName: await _myName(),
      type: type,
      text: text,
      time: now,
      expires: now.add(messageLifetime),
      status: DeliveryStatus.queued,
      incoming: false,
      lat: fix?.lat,
      lng: fix?.lng,
      accuracyM: fix?.accuracyM,
      locationTime: fix?.time,
      isTest: test,
    );
    await _repo.insert(m);
    _refresh();
    await _deliver(m, state.connected.map((p) => p.id).toList());
    return m;
  }

  /// Sends to [peers]. Our own messages get a status; passed-on ones do not.
  Future<void> _deliver(MeshMessage m, List<String> peers) async {
    if (peers.isEmpty) return;
    if (!m.incoming) await _repo.setStatus(m.id, DeliveryStatus.sending);
    var sent = false;
    for (final id in peers) {
      if (await _native.meshSend(id, encodeMessage(m))) sent = true;
    }
    if (!m.incoming && !sent) {
      await _repo.setStatus(m.id, DeliveryStatus.failed);
    }
    _refresh();
  }

  /// Unconfirmed messages go back to the queue when a link is lost.
  Future<void> _requeue() async {
    for (final m in await _repo.all()) {
      if (!m.incoming && m.status == DeliveryStatus.sending) {
        await _repo.setStatus(m.id, DeliveryStatus.queued,
            from: DeliveryStatus.sending);
      }
    }
    _refresh();
  }

  /// Everything a newly connected phone should get.
  Future<void> _sendWaiting(String peer) async {
    final now = DateTime.now();
    for (final m in await _repo.all()) {
      if (m.expiredAt(now)) continue;
      final mine = !m.incoming && m.status != DeliveryStatus.peerReceived;
      final relay = m.incoming && m.type == MeshType.sos && m.hops < maxHops;
      if (mine || relay) await _deliver(m, [peer]);
    }
  }

  Future<void> _onEvent(MeshEvent e) async {
    try {
      final peer = state.peers[e.id];
      switch (e.event) {
        case 'found':
          if (peer == null || peer.state == PeerState.found) {
            state = state.copyWith(
                peers: _with(MeshPeer(e.id, e.text, PeerState.found)));
          }
        case 'lost':
          if (peer != null && peer.state == PeerState.found) {
            state = state.copyWith(peers: {...state.peers}..remove(e.id));
          }
        case 'request':
          state = state.copyWith(
            peers: _with(MeshPeer(e.id, e.text, PeerState.confirming)),
            request: ConnectionRequest(e.id, e.text, e.code, e.incoming),
          );
        case 'connected':
          final name = e.text.isEmpty ? (peer?.name ?? '') : e.text;
          state = state.copyWith(
            peers: _with(MeshPeer(e.id, name, PeerState.connected)),
            clearRequest: state.request?.peerId == e.id,
            clearError: true,
          );
          await _sendWaiting(e.id);
        case 'rejected':
          state = state.copyWith(
            peers: _with(MeshPeer(e.id, peer?.name ?? e.text, PeerState.found)),
            clearRequest: state.request?.peerId == e.id,
            error: 'mesh.err_rejected',
          );
        case 'disconnected':
          if (peer != null) {
            state = state.copyWith(
                peers: _with(peer.to(PeerState.found)),
                clearRequest: state.request?.peerId == e.id);
          }
          await _requeue();
        case 'message':
          await _onMessage(e.id, e.text);
      }
    } catch (error) {
      debugPrint('Mesh event failed: $error');
    }
  }

  Future<void> _onMessage(String peer, String raw) async {
    final packet = decodePacket(raw, DateTime.now());
    switch (packet) {
      case null:
        debugPrint('Mesh: an unreadable message was ignored');
      case AckPacket(:final messageId):
        await _repo.setStatus(messageId, DeliveryStatus.peerReceived);
        _refresh();
      case MessagePacket(message: final m):
        if (m.senderId == await _repo.senderId()) {
          // Our own message, passed back by a third phone: it got there.
          await _native.meshSend(peer, encodeAck(m.id));
          return;
        }
        final isNew = await _repo.insert(m);
        // Confirm every copy, so that the sender stops waiting.
        await _native.meshSend(peer, encodeAck(m.id));
        if (!isNew) return;
        _refresh();
        if (m.type == MeshType.sos) {
          state = state.copyWith(alert: m);
          unawaited(_native.alarm());
          try {
            unawaited(HapticFeedback.heavyImpact().catchError((Object _) {}));
          } catch (_) {
            // No vibration (for example in tests): the alarm and the screen
            // still warn the person.
          }
          if (m.hops < maxHops) {
            final others = [
              for (final p in state.connected)
                if (p.id != peer) p.id,
            ];
            await _deliver(m, others);
          }
        }
    }
  }
}

final meshProvider =
    NotifierProvider<MeshController, MeshState>(MeshController.new);
