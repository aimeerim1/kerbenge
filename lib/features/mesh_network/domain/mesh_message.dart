import 'dart:convert';
import 'dart:math';

/// SafeMesh messages and their wire format: one small JSON object per packet.

/// A message is passed on at most this many times (A -> B -> C -> D).
const int maxHops = 3;

/// Messages older than this are no longer sent or passed on.
const Duration messageLifetime = Duration(hours: 24);

const int maxTextLength = 500;

enum MeshType { text, sos, location }

/// Kept only in the local database, never sent. None of these means that
/// rescuers know: there is no link to them.
enum DeliveryStatus {
  /// Waiting for a connected phone.
  queued,

  /// Handed to Nearby Connections, no confirmation yet.
  sending,

  /// The other phone confirmed it with an ACK.
  peerReceived,

  /// Sending failed; it is tried again on the next connection.
  failed,

  /// A message from another phone.
  received,
}

String wireType(MeshType t) => t.name.toUpperCase();

String statusName(DeliveryStatus s) => switch (s) {
      DeliveryStatus.queued => 'QUEUED',
      DeliveryStatus.sending => 'SENDING',
      DeliveryStatus.peerReceived => 'PEER_RECEIVED',
      DeliveryStatus.failed => 'FAILED',
      DeliveryStatus.received => 'RECEIVED',
    };

DeliveryStatus statusOf(String s) => DeliveryStatus.values
    .firstWhere((v) => statusName(v) == s, orElse: () => DeliveryStatus.failed);

final _random = Random.secure();

/// A random (version 4) UUID.
String uuidV4() {
  final b = List<int>.generate(16, (_) => _random.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
      '${h.substring(16, 20)}-${h.substring(20)}';
}

final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$');

bool isUuid(String s) => _uuid.hasMatch(s);

class MeshMessage {
  const MeshMessage({
    required this.id,
    required this.senderId,
    required this.senderName,
    required this.type,
    required this.text,
    required this.time,
    required this.expires,
    required this.status,
    required this.incoming,
    this.lat,
    this.lng,
    this.accuracyM,
    this.locationTime,
    this.isTest = false,
    this.hops = 0,
  });

  final String id;
  final String senderId;
  final String senderName;
  final MeshType type;
  final String text;
  final DateTime time;
  final DateTime expires;
  final DeliveryStatus status;
  final bool incoming;
  final double? lat;
  final double? lng;
  final double? accuracyM;
  final DateTime? locationTime;
  final bool isTest;

  /// How many times it has been passed between phones.
  final int hops;

  bool get hasLocation => lat != null && lng != null;
  bool expiredAt(DateTime now) => now.isAfter(expires);

  String? get coordinates => hasLocation
      ? '${lat!.toStringAsFixed(5)}, ${lng!.toStringAsFixed(5)}'
      : null;

  MeshMessage withStatus(DeliveryStatus s) => MeshMessage(
        id: id,
        senderId: senderId,
        senderName: senderName,
        type: type,
        text: text,
        time: time,
        expires: expires,
        status: s,
        incoming: incoming,
        lat: lat,
        lng: lng,
        accuracyM: accuracyM,
        locationTime: locationTime,
        isTest: isTest,
        hops: hops,
      );
}

/// The message as it travels: one more hop than it has had.
String encodeMessage(MeshMessage m) => jsonEncode({
      'message_id': m.id,
      'sender_id': m.senderId,
      'sender_name': m.senderName,
      'message_type': wireType(m.type),
      'message_text': m.text,
      'latitude': m.lat,
      'longitude': m.lng,
      'location_accuracy': m.accuracyM,
      'location_timestamp': m.locationTime?.millisecondsSinceEpoch,
      'timestamp': m.time.millisecondsSinceEpoch,
      'is_test_message': m.isTest,
      'hop_count': m.hops + 1,
      'expiration_time': m.expires.millisecondsSinceEpoch,
    });

String encodeAck(String messageId) =>
    jsonEncode({'message_type': 'ACK', 'message_id': messageId});

sealed class MeshPacket {
  const MeshPacket();
}

class MessagePacket extends MeshPacket {
  const MessagePacket(this.message);
  final MeshMessage message;
}

class AckPacket extends MeshPacket {
  const AckPacket(this.messageId);
  final String messageId;
}

/// Null for anything malformed or expired: the other phone is not trusted.
MeshPacket? decodePacket(String raw, DateTime now) {
  try {
    final j = jsonDecode(raw) as Map<String, dynamic>;
    final id = j['message_id'] as String;
    if (!isUuid(id)) return null;
    final kind = j['message_type'] as String;
    if (kind == 'ACK') return AckPacket(id);
    final type = MeshType.values.where((t) => wireType(t) == kind);
    if (type.isEmpty) return null;

    double? number(String key) => (j[key] as num?)?.toDouble();
    DateTime? date(String key) {
      final v = j[key] as num?;
      return v == null ? null : DateTime.fromMillisecondsSinceEpoch(v.toInt());
    }

    final lat = number('latitude');
    final lng = number('longitude');
    if (lat != null && (lat < -90 || lat > 90)) return null;
    if (lng != null && (lng < -180 || lng > 180)) return null;
    final hops = (j['hop_count'] as num).toInt();
    if (hops < 1 || hops > maxHops) return null;

    final time = date('timestamp')!;
    final expires = date('expiration_time')!;
    if (now.isAfter(expires) || expires.difference(time) > messageLifetime * 2) {
      return null;
    }
    String cut(String s, int n) => s.length > n ? s.substring(0, n) : s;
    final sender = j['sender_id'] as String;
    if (sender.isEmpty || sender.length > 64) return null;
    return MessagePacket(MeshMessage(
      id: id,
      senderId: sender,
      senderName: cut(j['sender_name'] as String? ?? '', 40),
      type: type.first,
      text: cut(j['message_text'] as String? ?? '', maxTextLength),
      time: time,
      expires: expires,
      status: DeliveryStatus.received,
      incoming: true,
      lat: lat,
      lng: lng,
      accuracyM: number('location_accuracy'),
      locationTime: date('location_timestamp'),
      isTest: j['is_test_message'] as bool? ?? false,
      hops: hops,
    ));
  } catch (_) {
    return null;
  }
}
