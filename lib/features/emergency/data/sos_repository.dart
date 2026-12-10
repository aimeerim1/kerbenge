import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/location/location_service.dart';

/// Phase 1 only stores test messages: nothing is transmitted.
/// Later phases add 'sent_local' (SafeMesh) and 'delivered_server'.
const String statusCreated = 'created_local';

class SosMessage {
  const SosMessage({
    required this.id,
    required this.type,
    required this.time,
    required this.status,
    this.lat,
    this.lng,
  });

  final String id;
  final String type;
  final DateTime time;
  final String status;
  final double? lat;
  final double? lng;
}

abstract class SosRepository {
  Future<void> createTest(String type, LocationFix? fix);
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

  Future<String> _senderId() async {
    final db = await _db.instance;
    final rows = await db
        .query('app_settings', where: 'key = ?', whereArgs: ['sender_id']);
    if (rows.isNotEmpty) return rows.first['value']! as String;
    final id = _newId();
    await db.insert('app_settings', {'key': 'sender_id', 'value': id});
    return id;
  }

  @override
  Future<void> createTest(String type, LocationFix? fix) async {
    final db = await _db.instance;
    final now = DateTime.now();
    await db.insert('sos_messages', {
      'message_id': _newId(),
      'sender_id': await _senderId(),
      'latitude': fix?.lat,
      'longitude': fix?.lng,
      'accuracy': fix?.accuracyM,
      'timestamp': now.millisecondsSinceEpoch,
      'message_type': type,
      'message_text': 'TEST',
      'delivery_status': statusCreated,
      'hop_count': 0,
      'expiration_time':
          now.add(const Duration(hours: 24)).millisecondsSinceEpoch,
    });
  }

  @override
  Future<List<SosMessage>> loadAll() async {
    final db = await _db.instance;
    final rows =
        await db.query('sos_messages', orderBy: 'timestamp DESC', limit: 20);
    return rows
        .map((r) => SosMessage(
              id: r['message_id']! as String,
              type: r['message_type']! as String,
              time: DateTime.fromMillisecondsSinceEpoch(r['timestamp']! as int),
              status: r['delivery_status']! as String,
              lat: r['latitude'] as double?,
              lng: r['longitude'] as double?,
            ))
        .toList();
  }
}

final sosRepositoryProvider = Provider<SosRepository>(
    (ref) => SqliteSosRepository(ref.watch(databaseProvider)));

final sosMessagesProvider = FutureProvider.autoDispose<List<SosMessage>>(
    (ref) => ref.watch(sosRepositoryProvider).loadAll());
