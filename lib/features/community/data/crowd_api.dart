import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../domain/hazard.dart';
import 'hazard_reports.dart';

enum CrowdError {
  /// No server address in the settings.
  notConfigured,

  /// No internet or the server did not answer.
  unreachable,

  /// The server refused the data (4xx): sending it again will not help.
  rejected,

  /// The server failed (5xx): try again later.
  server,
}

class CrowdApiException implements Exception {
  const CrowdApiException(this.error, [this.detail = '']);
  final CrowdError error;
  final String detail;

  @override
  String toString() => 'CrowdApiException(${error.name}, $detail)';
}

/// The largest photo the app sends. The server has its own limit.
const maxPhotoBytes = 3 * 1024 * 1024;

/// The SafeCrowd REST API (backend/main.py).
abstract class CrowdApi {
  Future<HazardReport> create(
      String baseUrl, CrowdIdentity me, HazardReport report,
      {List<int>? photo, String? photoType});
  Future<List<HazardReport>> list(String baseUrl, CrowdIdentity me);
  Future<HazardReport> get(String baseUrl, CrowdIdentity me, String id);
  Future<HazardReport> vote(
      String baseUrl, CrowdIdentity me, String id, Vote vote);
}

class HttpCrowdApi implements CrowdApi {
  HttpCrowdApi(this._client);
  final http.Client _client;

  static const _timeout = Duration(seconds: 20);

  Uri _uri(String base, String path) {
    final b = base.trim().replaceAll(RegExp(r'/+$'), '');
    return Uri.parse('$b$path');
  }

  Map<String, String> _headers(CrowdIdentity me) => {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        'X-User-Id': me.userId,
        'X-User-Token': me.token,
      };

  Future<dynamic> _send(Future<http.Response> Function() call) async {
    http.Response r;
    try {
      r = await call().timeout(_timeout);
    } on TimeoutException {
      throw const CrowdApiException(CrowdError.unreachable, 'timeout');
    } on SocketException catch (e) {
      throw CrowdApiException(CrowdError.unreachable, e.message);
    } on http.ClientException catch (e) {
      throw CrowdApiException(CrowdError.unreachable, e.message);
    } on FormatException catch (e) {
      throw CrowdApiException(CrowdError.rejected, e.message);
    }
    if (r.statusCode >= 500) {
      throw CrowdApiException(CrowdError.server, '${r.statusCode}');
    }
    if (r.statusCode >= 400) {
      var detail = '${r.statusCode}';
      try {
        detail = '${r.statusCode} ${jsonDecode(utf8.decode(r.bodyBytes))['detail']}';
      } catch (_) {}
      throw CrowdApiException(CrowdError.rejected, detail);
    }
    try {
      return jsonDecode(utf8.decode(r.bodyBytes));
    } on FormatException {
      throw const CrowdApiException(CrowdError.server, 'not JSON');
    }
  }

  HazardReport _one(dynamic j, CrowdIdentity me) {
    try {
      return HazardReport.fromServer(j as Map<String, dynamic>, me.userId);
    } catch (e) {
      throw CrowdApiException(CrowdError.server, 'bad report: $e');
    }
  }

  @override
  Future<HazardReport> create(
      String baseUrl, CrowdIdentity me, HazardReport report,
      {List<int>? photo, String? photoType}) async {
    final body = {
      ...report.toCreateJson(),
      if (photo != null) 'photo_base64': base64Encode(photo),
      if (photo != null) 'photo_type': photoType ?? 'image/jpeg',
    };
    final j = await _send(() => _client.post(_uri(baseUrl, '/api/hazards'),
        headers: _headers(me), body: jsonEncode(body)));
    return _one(j, me);
  }

  @override
  Future<List<HazardReport>> list(String baseUrl, CrowdIdentity me) async {
    final j = await _send(() =>
        _client.get(_uri(baseUrl, '/api/hazards'), headers: _headers(me)));
    final items = (j is Map ? j['items'] : j) as List? ?? const [];
    final out = <HazardReport>[];
    for (final x in items) {
      try {
        out.add(HazardReport.fromServer(x as Map<String, dynamic>, me.userId));
      } catch (_) {
        // One broken report must not hide the others.
      }
    }
    return out;
  }

  @override
  Future<HazardReport> get(String baseUrl, CrowdIdentity me, String id) async {
    final j = await _send(() => _client.get(
        _uri(baseUrl, '/api/hazards/${Uri.encodeComponent(id)}'),
        headers: _headers(me)));
    return _one(j, me);
  }

  @override
  Future<HazardReport> vote(
      String baseUrl, CrowdIdentity me, String id, Vote vote) async {
    final j = await _send(() => _client.post(
        _uri(baseUrl, '/api/hazards/${Uri.encodeComponent(id)}/${vote.name}'),
        headers: _headers(me),
        body: '{}'));
    return _one(j, me);
  }
}

final crowdApiProvider =
    Provider<CrowdApi>((ref) => HttpCrowdApi(http.Client()));

/// Turns a relative photo address from the server into a full one.
String? photoUrlFor(String? base, String? url) {
  if (url == null || url.isEmpty) return null;
  if (url.startsWith('http://') || url.startsWith('https://')) return url;
  if (base == null || base.isEmpty) return null;
  return '${base.trim().replaceAll(RegExp(r'/+$'), '')}$url';
}
