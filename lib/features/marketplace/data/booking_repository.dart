import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';

/// A demo booking: it stays on the phone, no provider is notified.
class Booking {
  const Booking(
      {required this.id, required this.serviceId, required this.date});
  final String id;
  final String serviceId;
  final DateTime date;
}

abstract class BookingRepository {
  Future<List<Booking>> loadAll();
  Future<void> add(String serviceId, DateTime date);
  Future<void> cancel(String id);
}

class SqliteBookingRepository implements BookingRepository {
  SqliteBookingRepository(this._db);
  final AppDatabase _db;

  @override
  Future<List<Booking>> loadAll() async {
    final db = await _db.instance;
    final rows = await db.query('bookings', orderBy: 'created_at DESC');
    return [
      for (final r in rows)
        Booking(
          id: r['id']! as String,
          serviceId: r['service_id']! as String,
          date: DateTime.fromMillisecondsSinceEpoch(
              (r['trip_date'] ?? r['created_at'])! as int),
        ),
    ];
  }

  @override
  Future<void> add(String serviceId, DateTime date) async {
    final db = await _db.instance;
    final now = DateTime.now();
    await db.insert('bookings', {
      'id': '${now.microsecondsSinceEpoch}',
      'service_id': serviceId,
      'status': 'demo',
      'created_at': now.millisecondsSinceEpoch,
      'trip_date': date.millisecondsSinceEpoch,
    });
  }

  @override
  Future<void> cancel(String id) async {
    final db = await _db.instance;
    await db.delete('bookings', where: 'id = ?', whereArgs: [id]);
  }
}

final bookingRepositoryProvider = Provider<BookingRepository>(
    (ref) => SqliteBookingRepository(ref.watch(databaseProvider)));

final bookingsProvider = FutureProvider<List<Booking>>(
    (ref) => ref.watch(bookingRepositoryProvider).loadAll());
