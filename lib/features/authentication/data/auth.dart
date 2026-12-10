import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../profile/data/profile_repository.dart';

/// The MVP has no server, so an account lives on this phone only.

class Session {
  const Session({required this.name, required this.login, this.guest = false});
  const Session.asGuest() : this(name: '', login: '', guest: true);

  final String name;
  final String login;
  final bool guest;
}

/// Localization keys: `auth.err_<code>`.
class AuthException implements Exception {
  const AuthException(this.code);
  final String code;

  @override
  String toString() => 'AuthException: $code';
}

abstract class AuthRepository {
  Future<Session?> restore();
  Future<Session> register(String name, String login, String password);
  Future<Session> signIn(String login, String password);
  Future<Session> guest();
  Future<void> signOut();
  Future<void> deleteAccount();
}

/// PBKDF2-HMAC-SHA256 with one 32-byte block.
List<int> pbkdf2(String password, List<int> salt, int rounds) {
  final mac = Hmac(sha256, utf8.encode(password));
  var u = mac.convert([...salt, 0, 0, 0, 1]).bytes;
  final out = Uint8List.fromList(u);
  for (var i = 1; i < rounds; i++) {
    u = mac.convert(u).bytes;
    for (var k = 0; k < out.length; k++) {
      out[k] ^= u[k];
    }
  }
  return out;
}

String normalizeLogin(String raw) {
  final s = raw.trim().toLowerCase();
  return s.contains('@') ? s : s.replaceAll(RegExp(r'[^0-9+]'), '');
}

bool isValidLogin(String raw) {
  final s = normalizeLogin(raw);
  return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]{2,}$').hasMatch(s) ||
      RegExp(r'^\+?[0-9]{9,15}$').hasMatch(s);
}

class LocalAuthRepository implements AuthRepository {
  LocalAuthRepository(this._store);

  static const _account = 'account';
  static const _session = 'session';
  static const _rounds = 60000;

  final FlutterSecureStorage _store;

  // Off the UI thread: hashing takes a noticeable moment on purpose.
  static Future<String> _hash(String password, List<int> salt) =>
      Isolate.run(() => base64Encode(pbkdf2(password, salt, _rounds)));

  Future<Map<String, dynamic>?> _readAccount() async {
    final raw = await _store.read(key: _account);
    return raw == null ? null : jsonDecode(raw) as Map<String, dynamic>;
  }

  Session _toSession(Map<String, dynamic> a) =>
      Session(name: a['name'] as String, login: a['login'] as String);

  @override
  Future<Session?> restore() async {
    final s = await _store.read(key: _session);
    if (s == 'guest') return const Session.asGuest();
    if (s != 'user') return null;
    final a = await _readAccount();
    return a == null ? null : _toSession(a);
  }

  @override
  Future<Session> register(String name, String login, String password) async {
    if (await _readAccount() != null) throw const AuthException('exists');
    final random = Random.secure();
    final salt = List.generate(16, (_) => random.nextInt(256));
    final account = {
      'name': name.trim(),
      'login': normalizeLogin(login),
      'salt': base64Encode(salt),
      'hash': await _hash(password, salt),
    };
    await _store.write(key: _account, value: jsonEncode(account));
    await _store.write(key: _session, value: 'user');
    return _toSession(account);
  }

  @override
  Future<Session> signIn(String login, String password) async {
    final a = await _readAccount();
    if (a == null) throw const AuthException('none');
    final hash = await _hash(password, base64Decode(a['salt'] as String));
    if (a['login'] != normalizeLogin(login) || a['hash'] != hash) {
      throw const AuthException('wrong');
    }
    await _store.write(key: _session, value: 'user');
    return _toSession(a);
  }

  @override
  Future<Session> guest() async {
    await _store.write(key: _session, value: 'guest');
    return const Session.asGuest();
  }

  @override
  Future<void> signOut() => _store.delete(key: _session);

  @override
  Future<void> deleteAccount() async {
    await _store.delete(key: _session);
    await _store.delete(key: _account);
  }
}

final authRepositoryProvider = Provider<AuthRepository>(
    (ref) => LocalAuthRepository(const FlutterSecureStorage()));

/// Null means that the welcome screen must be shown.
class AuthController extends AsyncNotifier<Session?> {
  AuthRepository get _repository => ref.read(authRepositoryProvider);

  @override
  Future<Session?> build() => ref.watch(authRepositoryProvider).restore();

  Future<void> register(String name, String login, String password) async {
    final s = await _repository.register(name, login, password);
    // The questionnaire starts with the name that was just given.
    try {
      final profile = await ref.read(profileProvider.future);
      if (!profile.isFilled) {
        await ref
            .read(profileProvider.notifier)
            .save(profile.withName(name.trim()));
      }
    } catch (_) {
      // The account is ready; the name can be entered in the profile.
    }
    state = AsyncData(s);
  }

  Future<void> signIn(String login, String password) async =>
      state = AsyncData(await _repository.signIn(login, password));

  Future<void> continueAsGuest() async =>
      state = AsyncData(await _repository.guest());

  Future<void> signOut() async {
    await _repository.signOut();
    state = const AsyncData(null);
  }

  Future<void> deleteAccount() async {
    await _repository.deleteAccount();
    await ref.read(profileProvider.notifier).delete();
    state = const AsyncData(null);
  }
}

final authProvider =
    AsyncNotifierProvider<AuthController, Session?>(AuthController.new);
