import 'dart:convert';

import '../../emergency/data/sos_repository.dart';

/// Wire format of SafeMesh: one small JSON object per message.

/// A message is passed on at most this many times.
const int maxHops = 3;

const Set<String> sosTypes = {'injury', 'lost', 'weather', 'illness', 'other'};

String encodeSos(SosMessage m) => jsonEncode({
      'kind': 'sos',
      'message_id': m.id,
      'sender_id': m.senderId,
      'latitude': m.lat,
      'longitude': m.lng,
      'timestamp': m.time.millisecondsSinceEpoch,
      'message_type': m.type,
      'message_text': m.text,
      'hop_count': m.hops + 1,
      'expiration_time': m.expires.millisecondsSinceEpoch,
    });

String encodeAck(String messageId) =>
    jsonEncode({'kind': 'ack', 'message_id': messageId});

sealed class MeshPacket {
  const MeshPacket();
}

class SosPacket extends MeshPacket {
  const SosPacket(this.message);
  final SosMessage message;
}

class AckPacket extends MeshPacket {
  const AckPacket(this.messageId);
  final String messageId;
}

/// Null for anything malformed or expired: the sender is not trusted.
MeshPacket? decodePacket(String raw, DateTime now) {
  try {
    final j = jsonDecode(raw) as Map<String, dynamic>;
    final id = j['message_id'] as String;
    if (!RegExp(r'^[0-9a-f]{32}$').hasMatch(id)) return null;
    if (j['kind'] == 'ack') return AckPacket(id);
    if (j['kind'] != 'sos') return null;

    final lat = (j['latitude'] as num?)?.toDouble();
    final lng = (j['longitude'] as num?)?.toDouble();
    if (lat != null && (lat < -90 || lat > 90)) return null;
    if (lng != null && (lng < -180 || lng > 180)) return null;
    final hops = j['hop_count'] as int;
    if (hops < 1 || hops > maxHops) return null;

    final time =
        DateTime.fromMillisecondsSinceEpoch(j['timestamp'] as int);
    final expires =
        DateTime.fromMillisecondsSinceEpoch(j['expiration_time'] as int);
    if (now.isAfter(expires) ||
        expires.difference(time) > const Duration(hours: 48)) {
      return null;
    }
    final type = j['message_type'] as String;
    final text = j['message_text'] as String;
    return SosPacket(SosMessage(
      id: id,
      senderId: j['sender_id'] as String,
      type: sosTypes.contains(type) ? type : 'other',
      time: time,
      expires: expires,
      status: statusIncoming,
      text: text.length > 200 ? text.substring(0, 200) : text,
      lat: lat,
      lng: lng,
      hops: hops,
    ));
  } catch (_) {
    return null;
  }
}
