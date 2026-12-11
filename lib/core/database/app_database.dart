import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'schema.dart';

/// Opens the local database once and shares the connection.
class AppDatabase {
  Future<Database>? _opening;

  Future<Database> get instance => _opening ??= _open();

  Future<Database> _open() async {
    try {
      final path = p.join(await getDatabasesPath(), 'safetoo.db');
      return await openDatabase(
        path,
        version: schemaVersion,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onUpgrade: (db, from, _) async {
          if (from < 2) {
            for (final statement in schemaV2) {
              await db.execute(statement);
            }
          }
          if (from < 3) {
            for (final statement in schemaV3) {
              await db.execute(statement);
            }
          }
          if (from < 4) {
            for (final statement in schemaV4) {
              await db.execute(statement);
            }
          }
        },
        onCreate: (db, _) async {
          for (final statement in [...schemaV1, ...schemaV2, ...schemaV3, ...schemaV4]) {
            await db.execute(statement);
          }
        },
      );
    } catch (_) {
      _opening = null; // Let the next call try again.
      rethrow;
    }
  }
}

final databaseProvider = Provider<AppDatabase>((ref) => AppDatabase());
