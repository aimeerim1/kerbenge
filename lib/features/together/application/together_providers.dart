import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../community/application/crowd_sync.dart';
import '../../community/data/hazard_reports.dart';
import '../data/together_api.dart';
import '../domain/group_trip.dart';

typedef Server = ({String base, CrowdIdentity me});

/// The same server and identity as SafeCrowd.
Future<Server> togetherServer(Ref ref) async {
  final base = ref.read(crowdSyncProvider).serverUrl ??
      await ref.read(crowdRepositoryProvider).serverUrl();
  if (base == null) throw const TogetherException(TogetherError.notConfigured);
  return (base: base, me: await ref.read(crowdRepositoryProvider).identity());
}

class TripList {
  const TripList(this.trips, {this.cachedAt});
  final List<GroupTrip> trips;

  /// Set when the list is the phone's copy (no connection).
  final DateTime? cachedAt;
}

/// Upcoming groups (optionally on one route) and my own groups.
final groupTripsProvider =
    FutureProvider.autoDispose.family<TripList, String?>((ref, routeId) async {
  final cache = ref.read(togetherCacheProvider);
  final key = 'list_${routeId ?? 'all'}';
  try {
    final s = await togetherServer(ref);
    final trips =
        await ref.read(togetherApiProvider).list(s.base, s.me, routeId: routeId);
    try {
      await cache.write(
          key,
          jsonEncode({
            'at': DateTime.now().toIso8601String(),
            'items': [for (final t in trips) t.toJson()],
          }));
    } catch (e) {
      debugPrint('Бирге cache: $e');
    }
    return TripList(trips);
  } on TogetherException catch (e) {
    if (e.error != TogetherError.unreachable) rethrow;
    final saved = await _readCache(cache, key);
    if (saved == null) rethrow;
    return TripList([
      for (final x in saved.$2) GroupTrip.fromJson(x as Map<String, dynamic>),
    ], cachedAt: saved.$1);
  }
});

Future<(DateTime, List<dynamic>)?> _readCache(TogetherCache cache, String key) async {
  try {
    final raw = await cache.read(key);
    if (raw == null) return null;
    final j = jsonDecode(raw) as Map<String, dynamic>;
    return (DateTime.parse(j['at'] as String), j['items'] as List<dynamic>);
  } catch (_) {
    return null;
  }
}

/// One group with its members; the saved copy when there is no connection.
final groupTripProvider =
    FutureProvider.autoDispose.family<GroupTrip, String>((ref, id) async {
  final cache = ref.read(togetherCacheProvider);
  try {
    final s = await togetherServer(ref);
    final trip = await ref.read(togetherApiProvider).get(s.base, s.me, id);
    await _remember(cache, trip);
    return trip;
  } on TogetherException catch (e) {
    if (e.error != TogetherError.unreachable) rethrow;
    final saved = await _readCache(cache, 'trip_$id');
    if (saved == null || saved.$2.isEmpty) rethrow;
    return GroupTrip.fromJson(saved.$2.first as Map<String, dynamic>)
        .cached(saved.$1);
  }
});

Future<void> _remember(TogetherCache cache, GroupTrip trip) async {
  // Only my groups are kept: other people's numbers are in them.
  if (trip.myStatus == null) return;
  try {
    await cache.write(
        'trip_${trip.id}',
        jsonEncode({
          'at': DateTime.now().toIso8601String(),
          'items': [trip.toJson()],
        }));
  } catch (e) {
    debugPrint('Бирге cache: $e');
  }
}

final tripMessagesProvider = FutureProvider.autoDispose
    .family<List<TripChatMessage>, String>((ref, id) async {
  final s = await togetherServer(ref);
  return ref.read(togetherApiProvider).messages(s.base, s.me, id);
});

/// The last phone number the person gave for Бирге (on this phone only).
final myTogetherPhoneProvider = FutureProvider.autoDispose<String>(
    (ref) async => await ref.read(togetherCacheProvider).read('my_phone') ?? '');

/// Actions; each refreshes what it changes.
class TogetherActions {
  TogetherActions(this.ref);
  final Ref ref;

  TogetherApi get _api => ref.read(togetherApiProvider);

  Future<GroupTrip> _done(GroupTrip t) async {
    await _remember(ref.read(togetherCacheProvider), t);
    ref.invalidate(groupTripProvider(t.id));
    ref.invalidate(groupTripsProvider);
    return t;
  }

  Future<void> _rememberPhone(String phone) async {
    try {
      await ref.read(togetherCacheProvider).write('my_phone', phone.trim());
    } catch (_) {}
  }

  Future<GroupTrip> create(NewTrip trip) async {
    final s = await togetherServer(ref);
    await _rememberPhone(trip.phone);
    return _done(await _api.create(s.base, s.me, trip));
  }

  Future<GroupTrip> join(String id,
      {required String name,
      required String experience,
      required int hikes,
      required String phone,
      required String message,
      required bool adult}) async {
    final s = await togetherServer(ref);
    await _rememberPhone(phone);
    return _done(await _api.join(s.base, s.me, id,
        name: name,
        experience: experience,
        hikes: hikes,
        phone: phone,
        message: message,
        adult: adult));
  }

  Future<GroupTrip> decide(String id, String userId, bool approve) async {
    final s = await togetherServer(ref);
    return _done(await _api.decide(s.base, s.me, id, userId, approve));
  }

  Future<GroupTrip> leave(String id) async {
    final s = await togetherServer(ref);
    return _done(await _api.leave(s.base, s.me, id));
  }

  Future<GroupTrip> cancel(String id) async {
    final s = await togetherServer(ref);
    return _done(await _api.cancel(s.base, s.me, id));
  }

  Future<GroupTrip> checkIn(String id, {required bool back}) async {
    final s = await togetherServer(ref);
    return _done(await _api.checkIn(s.base, s.me, id, back));
  }

  Future<void> say(String id, String text) async {
    final s = await togetherServer(ref);
    await _api.say(s.base, s.me, id, text);
    ref.invalidate(tripMessagesProvider(id));
  }

  Future<void> report(String id, String reason) async {
    final s = await togetherServer(ref);
    await _api.report(s.base, s.me, id, reason);
  }
}

final togetherActionsProvider =
    Provider<TogetherActions>((ref) => TogetherActions(ref));
