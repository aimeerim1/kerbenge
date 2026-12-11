import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/connectivity_service.dart';
import '../../mesh_network/domain/mesh_message.dart' show uuidV4;
import '../../routes/data/route_repository.dart';
import '../data/crowd_api.dart';
import '../data/hazard_reports.dart';
import '../domain/hazard.dart';

/// Fires when the phone joins or leaves a network (Connectivity Plus).
/// Whether there is real internet is then checked by [onlineProvider].
final networkChangesProvider = StreamProvider<void>((ref) =>
    Connectivity().onConnectivityChanged.map((_) {}));

class CrowdSyncState {
  const CrowdSyncState({
    this.running = false,
    this.serverUrl,
    this.lastUpdate,
    this.error,
    this.errorDetail = '',
  });

  final bool running;
  final String? serverUrl;

  /// When the hazard map was last downloaded from the server.
  final DateTime? lastUpdate;
  final CrowdError? error;
  final String errorDetail;

  CrowdSyncState copyWith({
    bool? running,
    String? serverUrl,
    bool clearUrl = false,
    DateTime? lastUpdate,
    CrowdError? error,
    bool clearError = false,
    String? errorDetail,
  }) =>
      CrowdSyncState(
        running: running ?? this.running,
        serverUrl: clearUrl ? null : (serverUrl ?? this.serverUrl),
        lastUpdate: lastUpdate ?? this.lastUpdate,
        error: clearError ? null : (error ?? this.error),
        errorDetail: clearError ? '' : (errorDetail ?? this.errorDetail),
      );
}

/// Sends this phone's reports and votes, then downloads everyone's. Never
/// marks anything as sent without the server's answer.
class CrowdSync extends Notifier<CrowdSyncState> {
  CrowdRepository get _repo => ref.read(crowdRepositoryProvider);
  CrowdApi get _api => ref.read(crowdApiProvider);
  Timer? _soon;

  @override
  CrowdSyncState build() {
    ref.listen(networkChangesProvider, (_, _) => _later());
    ref.listen<AsyncValue<bool>>(onlineProvider, (before, now) {
      if (now.valueOrNull == true && before?.valueOrNull != true) _later();
    });
    ref.onDispose(() => _soon?.cancel());
    Future.microtask(_load);
    return const CrowdSyncState();
  }

  Future<void> _load() async {
    try {
      final url = await _repo.serverUrl();
      final last = await _repo.lastUpdate();
      state = state.copyWith(
          serverUrl: url,
          lastUpdate: last,
          error: url == null ? CrowdError.notConfigured : null);
      if (url != null) await sync();
    } catch (e) {
      debugPrint('SafeCrowd settings: $e');
    }
  }

  void _later() {
    _soon?.cancel();
    _soon = Timer(const Duration(seconds: 2), () => unawaited(sync()));
  }

  Future<void> setServerUrl(String? url) async {
    final clean = url?.trim();
    final value = (clean == null || clean.isEmpty) ? null : clean;
    await _repo.setServerUrl(value);
    state = state.copyWith(
        serverUrl: value, clearUrl: value == null, clearError: true);
    if (value != null) await sync();
  }

  /// Saves a new report on the phone at once, then tries to send it.
  Future<HazardReport> report({
    required HazardCategory category,
    required Severity severity,
    required String description,
    required double lat,
    required double lng,
    double? accuracyM,
    String? routeId,
    String? photo,
  }) async {
    final me = await _repo.identity();
    final now = DateTime.now();
    final saved = await _repo.create(
      HazardReport(
        id: uuidV4(),
        userId: me.userId,
        routeId: routeId,
        category: category,
        severity: severity,
        description: description.trim(),
        lat: lat,
        lng: lng,
        accuracyM: accuracyM,
        createdAt: now,
        updatedAt: now,
        mine: true,
      ),
      photo: photo,
    );
    ref.invalidate(hazardReportsProvider);
    unawaited(sync());
    return saved;
  }

  /// One current vote per report; a new one replaces the old.
  Future<bool> vote(HazardReport r, Vote vote) async {
    if (r.isDemo || r.mine) return false;
    await _repo.setVote(r.id, vote, SyncStatus.pending);
    ref.invalidate(hazardReportsProvider);
    await sync();
    return true;
  }

  Future<void> retry(String id) async {
    await _repo.setSync(id, SyncStatus.pending);
    ref.invalidate(hazardReportsProvider);
    await sync();
  }

  Future<void> deleteLocal(String id) async {
    await _repo.deleteLocal(id);
    ref.invalidate(hazardReportsProvider);
  }

  Future<void> sync() async {
    if (state.running) return;
    final base = state.serverUrl ?? await _repo.serverUrl();
    if (base == null) {
      state = state.copyWith(error: CrowdError.notConfigured);
      return;
    }
    state = state.copyWith(running: true, serverUrl: base, clearError: true);
    try {
      final me = await _repo.identity();
      final reports = await _repo.all();
      for (final r in reports) {
        if (!r.mine || r.isDemo || r.sync == SyncStatus.synced) continue;
        // A failed report waits for the person to press "retry".
        if (r.sync == SyncStatus.failed) continue;
        await _push(base, me, r);
      }
      for (final r in reports) {
        if (r.isDemo || r.myVote == null) continue;
        if (r.voteSync != SyncStatus.pending) continue;
        if (r.sync != SyncStatus.synced) continue;
        await _pushVote(base, me, r);
      }
      final everyone = await _api.list(base, me);
      await _repo.saveFromServer(everyone);
      final now = DateTime.now();
      await _repo.setLastUpdate(now);
      state = state.copyWith(lastUpdate: now);
    } on CrowdApiException catch (e) {
      state = state.copyWith(error: e.error, errorDetail: e.detail);
    } catch (e) {
      debugPrint('SafeCrowd sync: $e');
      state =
          state.copyWith(error: CrowdError.server, errorDetail: e.toString());
    } finally {
      state = state.copyWith(running: false);
      ref.invalidate(hazardReportsProvider);
    }
  }

  Future<void> _push(String base, CrowdIdentity me, HazardReport r) async {
    await _repo.setSync(r.id, SyncStatus.syncing);
    try {
      List<int>? photo;
      final path = r.photoPath;
      if (path != null) {
        final file = File(path);
        if (await file.exists()) {
          final bytes = await file.readAsBytes();
          if (bytes.length > maxPhotoBytes) {
            throw const CrowdApiException(CrowdError.rejected, 'photo size');
          }
          photo = bytes;
        }
      }
      final lower = (path ?? '').toLowerCase();
      final server = await _api.create(base, me, r,
          photo: photo,
          photoType: lower.endsWith('.png') ? 'image/png' : 'image/jpeg');
      await _repo.saveFromServer([server]);
    } on CrowdApiException catch (e) {
      if (e.error == CrowdError.unreachable) {
        // Offline: stays in the queue and goes when the internet is back.
        await _repo.setSync(r.id, SyncStatus.pending);
        rethrow;
      }
      await _repo.setSync(r.id, SyncStatus.failed, error: e.detail);
    } catch (e) {
      await _repo.setSync(r.id, SyncStatus.failed, error: '$e');
    }
  }

  Future<void> _pushVote(String base, CrowdIdentity me, HazardReport r) async {
    final vote = r.myVote!;
    try {
      final server = await _api.vote(base, me, r.id, vote);
      await _repo.saveFromServer([server]);
      await _repo.setVote(r.id, vote, SyncStatus.synced);
    } on CrowdApiException catch (e) {
      if (e.error == CrowdError.unreachable) rethrow;
      await _repo.setVote(r.id, vote, SyncStatus.failed);
    }
  }
}

final crowdSyncProvider =
    NotifierProvider<CrowdSync, CrowdSyncState>(CrowdSync.new);

/// Hazards near a route: for the route card and SafeRisk.
final routeHazardsProvider =
    FutureProvider.family<List<NearbyHazard>, String>((ref, routeId) async {
  final reports = await ref.watch(hazardReportsProvider.future);
  final routes = await ref.watch(routesProvider.future);
  final route = routes.where((r) => r.id == routeId).firstOrNull;
  if (route == null) return const [];
  return hazardsNear(route, reports, DateTime.now());
});
