import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../../../core/database/app_database.dart';
import '../domain/mesh_message.dart';

abstract class MeshRepository {
  /// This phone's id, created once.
  Future<String> senderId();

  /// False when a message with this id is already stored: no duplicates.
  Future<bool> insert(MeshMessage m);

  /// With [from], changes only a message that still has that status.
  Future<void> setStatus(String id, DeliveryStatus status,
      {DeliveryStatus? from});

  /// Newest last.
  Future<List<MeshMessage>> all();
}

class SqliteMeshRepository implements MeshRepository {
  SqliteMeshRepository(this._db);
  final AppDatabase _db;

  @override
  Future<String> senderId() async {
    final db = await _db.instance;
    final rows = await db
        .query('app_settings', where: 'key = ?', whereArgs: ['mesh_sender_id']);
    if (rows.isNotEmpty) return rows.first['value']! as String;
    final id = uuidV4();
    await db.insert('app_settings', {'key': 'mesh_sender_id', 'value': id});
    return id;
  }

  @override
  Future<bool> insert(MeshMessage m) async {
    final db = await _db.instance;
    final same = await db.query('mesh_messages',
        columns: ['message_id'], where: 'message_id = ?', whereArgs: [m.id]);
    if (same.isNotEmpty) return false;
    await db.insert(
      'mesh_messages',
      {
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
        'is_test_message': m.isTest ? 1 : 0,
        'hop_count': m.hops,
        'expiration_time': m.expires.millisecondsSinceEpoch,
        'incoming': m.incoming ? 1 : 0,
        'delivery_status': statusName(m.status),
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    return true;
  }

  @override
  Future<void> setStatus(String id, DeliveryStatus status,
      {DeliveryStatus? from}) async {
    final db = await _db.instance;
    await db.update(
      'mesh_messages',
      {'delivery_status': statusName(status)},
      where: from == null
          ? 'message_id = ? AND incoming = 0'
          : 'message_id = ? AND incoming = 0 AND delivery_status = ?',
      whereArgs: [id, if (from != null) statusName(from)],
    );
  }

  @override
  Future<List<MeshMessage>> all() async {
    final db = await _db.instance;
    final rows = await db.query('mesh_messages',
        orderBy: 'timestamp DESC', limit: 300);
    DateTime at(Object? v) => DateTime.fromMillisecondsSinceEpoch(v! as int);
    return [
      for (final r in rows.reversed)
        MeshMessage(
          id: r['message_id']! as String,
          senderId: r['sender_id']! as String,
          senderName: r['sender_name']! as String,
          type: MeshType.values.firstWhere(
              (t) => wireType(t) == r['message_type'],
              orElse: () => MeshType.text),
          text: r['message_text']! as String,
          time: at(r['timestamp']),
          expires: at(r['expiration_time']),
          status: statusOf(r['delivery_status']! as String),
          incoming: r['incoming'] == 1,
          lat: (r['latitude'] as num?)?.toDouble(),
          lng: (r['longitude'] as num?)?.toDouble(),
          accuracyM: (r['location_accuracy'] as num?)?.toDouble(),
          locationTime: r['location_timestamp'] == null
              ? null
              : at(r['location_timestamp']),
          isTest: r['is_test_message'] == 1,
          hops: r['hop_count']! as int,
        ),
    ];
  }
}

final meshRepositoryProvider = Provider<MeshRepository>(
    (ref) => SqliteMeshRepository(ref.watch(databaseProvider)));

final meshMessagesProvider = FutureProvider<List<MeshMessage>>(
    (ref) => ref.watch(meshRepositoryProvider).all());
