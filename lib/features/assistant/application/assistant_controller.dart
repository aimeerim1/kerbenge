import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../core/network/connectivity_service.dart';
import '../../community/application/crowd_sync.dart';
import '../../community/data/hazard_reports.dart';
import '../../equipment/data/equipment_repository.dart';
import '../../localization/localization.dart';
import '../../profile/data/profile_repository.dart';
import '../../risk_assessment/application/risk_providers.dart';
import '../../routes/data/route_repository.dart';
import '../../weather/data/weather_repository.dart';
import '../domain/assistant_context.dart';
import '../domain/offline_guide.dart';

enum AnswerSource { online, offline, notice }

class ChatEntry {
  const ChatEntry(this.fromUser, this.text, {this.source = AnswerSource.online});
  final bool fromUser;
  final String text;
  final AnswerSource source;
}

enum AssistantError { notConfigured, unreachable, server, limit }

class AssistantException implements Exception {
  const AssistantException(this.error);
  final AssistantError error;
}

/// POST /api/assistant on the SafeToo server (backend/main.py). The AI key is
/// kept on the server only.
abstract class AssistantApi {
  Future<String> ask(String baseUrl, CrowdIdentity me,
      {required String language,
      required List<ChatEntry> history,
      required Map<String, Object?> context});
}

class HttpAssistantApi implements AssistantApi {
  HttpAssistantApi(this._client);
  final http.Client _client;

  @override
  Future<String> ask(String baseUrl, CrowdIdentity me,
      {required String language,
      required List<ChatEntry> history,
      required Map<String, Object?> context}) async {
    final base = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    http.Response r;
    try {
      r = await _client
          .post(Uri.parse('$base/api/assistant'),
              headers: {
                'Content-Type': 'application/json',
                'X-User-Id': me.userId,
                'X-User-Token': me.token,
              },
              body: jsonEncode({
                'language': language,
                'messages': [
                  for (final e in history)
                    if (e.source != AnswerSource.notice)
                      {'role': e.fromUser ? 'user' : 'assistant', 'content': e.text},
                ],
                'context': context,
              }))
          .timeout(const Duration(seconds: 60));
    } on TimeoutException {
      throw const AssistantException(AssistantError.unreachable);
    } on SocketException {
      throw const AssistantException(AssistantError.unreachable);
    } on http.ClientException {
      throw const AssistantException(AssistantError.unreachable);
    }
    if (r.statusCode == 503) {
      throw const AssistantException(AssistantError.notConfigured);
    }
    if (r.statusCode == 429) throw const AssistantException(AssistantError.limit);
    if (r.statusCode != 200) throw const AssistantException(AssistantError.server);
    try {
      final answer =
          (jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>)['answer'];
      if (answer is String && answer.trim().isNotEmpty) return answer.trim();
    } catch (_) {}
    throw const AssistantException(AssistantError.server);
  }
}

final assistantApiProvider =
    Provider<AssistantApi>((ref) => HttpAssistantApi(http.Client()));

/// The route the questions are about (the Today route by default).
final assistantRouteProvider = StateProvider<String?>((ref) => null);

class AssistantState {
  const AssistantState({this.entries = const [], this.busy = false});
  final List<ChatEntry> entries;
  final bool busy;
}

/// The conversation stays in memory only: it is not stored or sent anywhere
/// except to the SafeToo server for an answer.
class AssistantController extends Notifier<AssistantState> {
  @override
  AssistantState build() => const AssistantState();

  void clear() => state = const AssistantState();

  Future<Map<String, Object?>> _context(Tr t) async {
    final routeId = ref.read(assistantRouteProvider);
    Future<T?> safe<T>(Future<T> f) async {
      try {
        return await f;
      } catch (e) {
        debugPrint('Assistant context: $e');
        return null;
      }
    }

    final route = routeId == null
        ? null
        : await safe(ref.read(routeByIdProvider(routeId).future));
    final risk = routeId == null
        ? null
        : await safe(ref.read(riskProvider(routeId).future));
    final weather = routeId == null
        ? null
        : await safe(ref.read(weatherProvider(routeId).future));
    return buildAssistantContext(
      t: t,
      route: route,
      profile: await safe(ref.read(profileProvider.future)),
      risk: risk?.assessment,
      weather: weather,
      owned: await safe(ref.read(ownedEquipmentProvider.future)) ?? const {},
    );
  }

  Future<void> ask(String question) async {
    final q = question.trim();
    if (q.isEmpty || state.busy) return;
    final t = ref.read(trProvider);
    final history = [...state.entries, ChatEntry(true, q)];
    state = AssistantState(entries: history, busy: true);
    ChatEntry answer;
    try {
      final base = ref.read(crowdSyncProvider).serverUrl ??
          await ref.read(crowdRepositoryProvider).serverUrl();
      final online = ref.read(onlineProvider).valueOrNull;
      if (base == null) throw const AssistantException(AssistantError.notConfigured);
      if (online == false) throw const AssistantException(AssistantError.unreachable);
      final me = await ref.read(crowdRepositoryProvider).identity();
      final text = await ref.read(assistantApiProvider).ask(base, me,
          language: t.lang,
          history: history.length > 12
              ? history.sublist(history.length - 12)
              : history,
          context: await _context(t));
      answer = ChatEntry(false, text);
    } on AssistantException catch (e) {
      answer = _offline(t, q, e.error);
    } catch (e) {
      debugPrint('Assistant: $e');
      answer = _offline(t, q, AssistantError.server);
    }
    state = AssistantState(entries: [...history, answer]);
  }

  /// Saved guidance only; never a made-up answer.
  ChatEntry _offline(Tr t, String q, AssistantError why) {
    final topic = findTopic(q);
    final reason = t('ai.why.${why.name}');
    if (topic == null) {
      return ChatEntry(false, '$reason\n\n${t('ai.no_topic')}',
          source: AnswerSource.offline);
    }
    return ChatEntry(false, '$reason\n\n${topic.of(t.lang)}\n\n${t('ai.call_112')}',
        source: AnswerSource.offline);
  }
}

final assistantProvider =
    NotifierProvider<AssistantController, AssistantState>(AssistantController.new);
