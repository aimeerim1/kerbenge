import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../../../core/database/app_database.dart';
import '../../../core/location/location_service.dart';

/// Delivery statuses are kept apart on purpose. None of them means that
/// rescuers know: there is no integration with them.
const String statusCreated = 'created_local';

/// Handed over to another phone, which has not confirmed it yet.
const String statusSent = 'sent_local';

/// Another phone confirmed that it has the message.
const String statusConfirmed = 'received_peer';

/// A message from another tourist.
const String statusIncoming = 'incoming';

class SosMessage {
  const SosMessage({
    required this.id,
    required this.senderId,
    required this.type,
    required this.time,
    required this.status,
    required this.expires,
    this.text = '',
    this.lat,
    this.lng,
    this.hops = 0,
  });

  final String id;
  final String senderId;
  final String type;
  final DateTime time;
  final String status;
  final DateTime expires;
  final String text;
  final double? lat;
  final double? lng;
  final int hops;

  bool get incoming => status == statusIncoming;

  String? get coordinates => lat == null || lng == null
      ? null
      : '${lat!.toStringAsFixed(5)}, ${lng!.toStringAsFixed(5)}';
}

abstract class SosRepository {
  Future<String> senderId();
  Future<SosMessage> createTest(String type, LocationFix? fix, String text);

  /// False when this message has already been received.
  Future<bool> saveReceived(SosMessage m);

  /// With [from], changes only a message that still has that status.
  Future<void> setStatus(String id, String status, {String? from});
  Future<List<SosMessage>> loadAll();
}

class SqliteSosRepository implements SosRepository {
  SqliteSosRepository(this._db);
  final AppDatabase _db;

  static String _newId() {
    final r = Random.secure();
    return List.generate(
        16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }

  @override
  Future<String> senderId() async {
    final db = await _db.instance;
    final rows = await db
        .query('app_settings', where: 'key = ?', whereArgs: ['sender_id']);
    if (rows.isNotEmpty) return rows.first['value']! as String;
    final id = _newId();
    await db.insert('app_settings', {'key': 'sender_id', 'value': id});
    return id;
  }

  Map<String, Object?> _row(SosMessage m, double? accuracy) => {
        'message_id': m.id,
        'sender_id': m.senderId,
        'latitude': m.lat,
        'longitude': m.lng,
        'accuracy': accuracy,
        'timestamp': m.time.millisecondsSinceEpoch,
        'message_type': m.type,
        'message_text': m.text,
        'delivery_status': m.status,
        'hop_count': m.hops,
        'expiration_time': m.expires.millisecondsSinceEpoch,
      };

  @override
  Future<SosMessage> createTest(
      String type, LocationFix? fix, String text) async {
    final now = DateTime.now();
    final m = SosMessage(
      id: _newId(),
      senderId: await senderId(),
      type: type,
      time: now,
      status: statusCreated,
      expires: now.add(const Duration(hours: 24)),
      text: text,
      lat: fix?.lat,
      lng: fix?.lng,
    );
    final db = await _db.instance;
    await db.insert('sos_messages', _row(m, fix?.accuracyM));
    return m;
  }

  @override
  Future<bool> saveReceived(SosMessage m) async {
    final db = await _db.instance;
    final same = await db
        .query('sos_messages', where: 'message_id = ?', whereArgs: [m.id]);
    if (same.isNotEmpty) return false;
    await db.insert('sos_messages', _row(m, null),
        conflictAlgorithm: ConflictAlgorithm.ignore);
    return true;
  }

  @override
  Future<void> setStatus(String id, String status, {String? from}) async {
    final db = await _db.instance;
    await db.update('sos_messages', {'delivery_status': status},
        where: from == null
            ? 'message_id = ?'
            : 'message_id = ? AND delivery_status = ?',
        whereArgs: [id, if (from != null) from]);
  }

  @override
  Future<List<SosMessage>> loadAll() async {
    final db = await _db.instance;
    final rows =
        await db.query('sos_messages', orderBy: 'timestamp DESC', limit: 30);
    DateTime at(Object? v) => DateTime.fromMillisecondsSinceEpoch(v! as int);
    return [
      for (final r in rows)
        SosMessage(
          id: r['message_id']! as String,
          senderId: r['sender_id']! as String,
          type: r['message_type']! as String,
          time: at(r['timestamp']),
          status: r['delivery_status']! as String,
          expires: at(r['expiration_time']),
          text: r['message_text']! as String,
          lat: (r['latitude'] as num?)?.toDouble(),
          lng: (r['longitude'] as num?)?.toDouble(),
          hops: r['hop_count']! as int,
        ),
    ];
  }
}

final sosRepositoryProvider = Provider<SosRepository>(
    (ref) => SqliteSosRepository(ref.watch(databaseProvider)));

final sosMessagesProvider = FutureProvider.autoDispose<List<SosMessage>>(
    (ref) => ref.watch(sosRepositoryProvider).loadAll());
