import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:sqflite/sqflite.dart';

import '../../../core/database/app_database.dart';
import '../domain/tourist_profile.dart';

abstract class ProfileRepository {
  Future<TouristProfile> load();
  Future<void> save(TouristProfile profile);
  Future<void> delete();
}

class LocalProfileRepository implements ProfileRepository {
  LocalProfileRepository(this._db, this._secure);

  static const _passportKey = 'passport_number';

  final AppDatabase _db;
  final FlutterSecureStorage _secure;

  @override
  Future<TouristProfile> load() async {
    final db = await _db.instance;
    final rows = await db.query('tourist_profiles', limit: 1);
    if (rows.isEmpty) return TouristProfile.empty;
    final row = rows.first;
    final contacts = await db.query('emergency_contacts', limit: 1);
    return TouristProfile(
      name: row['name']! as String,
      age: row['age'] as int?,
      experience: Experience.values.byName(row['experience']! as String),
      fitness: Fitness.values.byName(row['fitness']! as String),
      altitude: AltitudeExperience.values.byName(row['altitude']! as String),
      hasGuide: row['has_guide'] == 1,
      groupSize: row['group_size']! as int,
      contactName:
          contacts.isEmpty ? '' : contacts.first['name']! as String,
      contactPhone:
          contacts.isEmpty ? '' : contacts.first['phone']! as String,
      passport: await _readPassport(),
    );
  }

  Future<String> _readPassport() async {
    try {
      return await _secure.read(key: _passportKey) ?? '';
    } catch (e) {
      // For example, the key was lost after a backup was restored.
      debugPrint('Secure storage is unreadable: $e');
      return '';
    }
  }

  @override
  Future<void> save(TouristProfile x) async {
    final db = await _db.instance;
    await db.transaction((tx) async {
      await tx.insert(
        'tourist_profiles',
        {
          'id': 1,
          'name': x.name.trim(),
          'age': x.age,
          'experience': x.experience.name,
          'fitness': x.fitness.name,
          'altitude': x.altitude.name,
          'has_guide': x.hasGuide ? 1 : 0,
          'group_size': x.groupSize,
          'updated_at': DateTime.now().millisecondsSinceEpoch,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await tx.delete('emergency_contacts');
      if (x.hasEmergencyContact) {
        await tx.insert('emergency_contacts', {
          'id': 1,
          'name': x.contactName.trim(),
          'phone': x.contactPhone.trim(),
        });
      }
    });
    if (x.passport.trim().isEmpty) {
      await _secure.delete(key: _passportKey);
    } else {
      await _secure.write(key: _passportKey, value: x.passport.trim());
    }
  }

  @override
  Future<void> delete() async {
    final db = await _db.instance;
    await db.delete('tourist_profiles');
    await db.delete('emergency_contacts');
    await _secure.delete(key: _passportKey);
  }
}

final profileRepositoryProvider = Provider<ProfileRepository>((ref) =>
    LocalProfileRepository(
        ref.watch(databaseProvider), const FlutterSecureStorage()));

class ProfileController extends AsyncNotifier<TouristProfile> {
  @override
  Future<TouristProfile> build() => ref.watch(profileRepositoryProvider).load();

  Future<void> save(TouristProfile profile) async {
    await ref.read(profileRepositoryProvider).save(profile);
    state = AsyncData(profile);
  }

  Future<void> delete() async {
    await ref.read(profileRepositoryProvider).delete();
    state = const AsyncData(TouristProfile.empty);
  }
}

final profileProvider =
    AsyncNotifierProvider<ProfileController, TouristProfile>(
        ProfileController.new);
