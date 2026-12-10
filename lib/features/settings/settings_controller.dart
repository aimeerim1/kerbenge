import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/database/app_database.dart';

const List<String> supportedLanguages = ['ru', 'ky', 'en'];

class AppSettings {
  const AppSettings({this.language = 'ru', this.theme = ThemeMode.system});

  final String language;
  final ThemeMode theme;

  AppSettings copyWith({String? language, ThemeMode? theme}) => AppSettings(
      language: language ?? this.language, theme: theme ?? this.theme);
}

abstract class SettingsRepository {
  Future<AppSettings> load();
  Future<void> save(AppSettings s);
}

class SqliteSettingsRepository implements SettingsRepository {
  SqliteSettingsRepository(this._db);
  final AppDatabase _db;

  @override
  Future<AppSettings> load() async {
    final db = await _db.instance;
    final map = {
      for (final r in await db.query('app_settings'))
        r['key']! as String: r['value']! as String,
    };
    return AppSettings(
      language: supportedLanguages.contains(map['language'])
          ? map['language']!
          : 'ru',
      theme: ThemeMode.values.asNameMap()[map['theme']] ?? ThemeMode.system,
    );
  }

  @override
  Future<void> save(AppSettings s) async {
    final db = await _db.instance;
    for (final e in {'language': s.language, 'theme': s.theme.name}.entries) {
      await db.insert('app_settings', {'key': e.key, 'value': e.value},
          conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }
}

final settingsRepositoryProvider = Provider<SettingsRepository>(
    (ref) => SqliteSettingsRepository(ref.watch(databaseProvider)));

class SettingsController extends AsyncNotifier<AppSettings> {
  @override
  Future<AppSettings> build() => ref.watch(settingsRepositoryProvider).load();

  Future<void> change({String? language, ThemeMode? theme}) async {
    final next = (state.valueOrNull ?? const AppSettings())
        .copyWith(language: language, theme: theme);
    state = AsyncData(next);
    try {
      await ref.read(settingsRepositoryProvider).save(next);
    } catch (e) {
      debugPrint('Settings were not saved: $e');
    }
  }
}

final settingsProvider =
    AsyncNotifierProvider<SettingsController, AppSettings>(
        SettingsController.new);
