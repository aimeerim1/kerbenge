import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../../community/data/hazard_reports.dart';
import '../domain/group_trip.dart';

enum TogetherError { notConfigured, unreachable, rejected, server }

class TogetherException implements Exception {
  const TogetherException(this.error, [this.detail = '']);
  final TogetherError error;
  final String detail;

  @override
  String toString() => 'TogetherException(${error.name}, $detail)';
}

/// The Бирге part of the SafeToo server (backend/main.py, /api/trips).
abstract class TogetherApi {
  Future<List<GroupTrip>> list(String base, CrowdIdentity me, {String? routeId});
  Future<GroupTrip> get(String base, CrowdIdentity me, String id);
  Future<GroupTrip> create(String base, CrowdIdentity me, NewTrip trip);
  Future<GroupTrip> join(String base, CrowdIdentity me, String id,
      {required String name,
      required String experience,
      required int hikes,
      required String phone,
      required String message,
      required bool adult});
  Future<GroupTrip> decide(
      String base, CrowdIdentity me, String id, String userId, bool approve);
  Future<GroupTrip> leave(String base, CrowdIdentity me, String id);
  Future<GroupTrip> cancel(String base, CrowdIdentity me, String id);
  Future<GroupTrip> checkIn(
      String base, CrowdIdentity me, String id, bool back);
  Future<List<TripChatMessage>> messages(
      String base, CrowdIdentity me, String id);
  Future<List<TripChatMessage>> say(
      String base, CrowdIdentity me, String id, String text);
  Future<void> report(String base, CrowdIdentity me, String id, String reason);
}

class HttpTogetherApi implements TogetherApi {
  HttpTogetherApi(this._client);
  final http.Client _client;

  Future<dynamic> _call(String method, String base, CrowdIdentity me,
      String path, [Object? body]) async {
    final uri = Uri.parse('${base.trim().replaceAll(RegExp(r'/+$'), '')}$path');
    final headers = {
      'Content-Type': 'application/json',
      'X-User-Id': me.userId,
      'X-User-Token': me.token,
    };
    http.Response r;
    try {
      r = await (method == 'GET'
              ? _client.get(uri, headers: headers)
              : _client.post(uri, headers: headers, body: jsonEncode(body ?? {})))
          .timeout(const Duration(seconds: 20));
    } on TimeoutException {
      throw const TogetherException(TogetherError.unreachable);
    } on SocketException {
      throw const TogetherException(TogetherError.unreachable);
    } on http.ClientException {
      throw const TogetherException(TogetherError.unreachable);
    }
    if (r.statusCode >= 500) {
      throw TogetherException(TogetherError.server, '${r.statusCode}');
    }
    if (r.statusCode >= 400) {
      var detail = '';
      try {
        detail = '${jsonDecode(utf8.decode(r.bodyBytes))['detail']}';
      } catch (_) {}
      throw TogetherException(TogetherError.rejected, detail);
    }
    try {
      return jsonDecode(utf8.decode(r.bodyBytes));
    } catch (_) {
      throw const TogetherException(TogetherError.server, 'not JSON');
    }
  }

  GroupTrip _trip(dynamic j) {
    try {
      return GroupTrip.fromJson(j as Map<String, dynamic>);
    } catch (e) {
      throw TogetherException(TogetherError.server, '$e');
    }
  }

  List<TripChatMessage> _chat(dynamic j) => [
        for (final m in (j['items'] as List))
          TripChatMessage.fromJson(m as Map<String, dynamic>),
      ];

  @override
  Future<List<GroupTrip>> list(String base, CrowdIdentity me,
      {String? routeId}) async {
    final j = await _call('GET', base, me,
        '/api/trips${routeId == null ? '' : '?route_id=${Uri.encodeQueryComponent(routeId)}'}');
    final out = <GroupTrip>[];
    for (final x in (j['items'] as List? ?? const [])) {
      try {
        out.add(GroupTrip.fromJson(x as Map<String, dynamic>));
      } catch (_) {}
    }
    return out;
  }

  @override
  Future<GroupTrip> get(String base, CrowdIdentity me, String id) async =>
      _trip(await _call('GET', base, me, '/api/trips/$id'));

  @override
  Future<GroupTrip> create(String base, CrowdIdentity me, NewTrip trip) async =>
      _trip(await _call('POST', base, me, '/api/trips', trip.toJson()));

  @override
  Future<GroupTrip> join(String base, CrowdIdentity me, String id,
          {required String name,
          required String experience,
          required int hikes,
          required String phone,
          required String message,
          required bool adult}) async =>
      _trip(await _call('POST', base, me, '/api/trips/$id/join', {
        'name': name.trim(),
        'experience': experience,
        'hikes': hikes,
        'phone': phone.trim(),
        'message': message.trim(),
        'adult': adult,
      }));

  @override
  Future<GroupTrip> decide(String base, CrowdIdentity me, String id,
          String userId, bool approve) async =>
      _trip(await _call('POST', base, me,
          '/api/trips/$id/members/$userId/${approve ? 'approve' : 'reject'}'));

  @override
  Future<GroupTrip> leave(String base, CrowdIdentity me, String id) async =>
      _trip(await _call('POST', base, me, '/api/trips/$id/leave'));

  @override
  Future<GroupTrip> cancel(String base, CrowdIdentity me, String id) async =>
      _trip(await _call('POST', base, me, '/api/trips/$id/cancel'));

  @override
  Future<GroupTrip> checkIn(
          String base, CrowdIdentity me, String id, bool back) async =>
      _trip(await _call('POST', base, me, '/api/trips/$id/checkin',
          {'kind': back ? 'back' : 'start'}));

  @override
  Future<List<TripChatMessage>> messages(
          String base, CrowdIdentity me, String id) async =>
      _chat(await _call('GET', base, me, '/api/trips/$id/messages'));

  @override
  Future<List<TripChatMessage>> say(
          String base, CrowdIdentity me, String id, String text) async =>
      _chat(await _call(
          'POST', base, me, '/api/trips/$id/messages', {'text': text.trim()}));

  @override
  Future<void> report(
      String base, CrowdIdentity me, String id, String reason) async {
    await _call('POST', base, me, '/api/trips/$id/report', {'reason': reason});
  }
}

final togetherApiProvider =
    Provider<TogetherApi>((ref) => HttpTogetherApi(http.Client()));

/// The phone's copy of my groups, so that the plan and the other members'
/// numbers are there in the mountains without internet. Kept in encrypted
/// storage because it holds other people's phone numbers.
abstract class TogetherCache {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
}

class SecureTogetherCache implements TogetherCache {
  const SecureTogetherCache(this._storage);
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: 'together_$key');

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: 'together_$key', value: value);
}

final togetherCacheProvider = Provider<TogetherCache>(
    (ref) => const SecureTogetherCache(FlutterSecureStorage()));
