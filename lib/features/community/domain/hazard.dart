import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/utils/geo.dart';
import '../../routes/domain/mountain_route.dart';

/// SafeCrowd: hazards reported by tourists.
///
/// A report says what one person saw at one moment. Community confirmation
/// is not an official statement that a route is safe or unsafe, and no
/// reports near a route does not mean the route is safe.

enum HazardCategory {
  rockfall,
  ice,
  avalanche,
  bridge,
  trail,
  signal,
  river,
  obstacle,
  other,
}

extension HazardCategoryLook on HazardCategory {
  String get code => name.toUpperCase();

  Color get color => switch (this) {
        HazardCategory.rockfall => const Color(0xFFB4532A),
        HazardCategory.ice => const Color(0xFF5FB4E6),
        HazardCategory.avalanche => const Color(0xFFE8EEF5),
        HazardCategory.bridge => const Color(0xFFD9A441),
        HazardCategory.trail => const Color(0xFFFF8A3D),
        HazardCategory.signal => const Color(0xFF8F86CF),
        HazardCategory.river => const Color(0xFF2F7FD1),
        HazardCategory.obstacle => const Color(0xFF3FAE74),
        HazardCategory.other => const Color(0xFF9E9E9E),
      };

  String get hex =>
      '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  IconData get icon => switch (this) {
        HazardCategory.rockfall => Icons.landslide_outlined,
        HazardCategory.ice => Icons.ac_unit,
        HazardCategory.avalanche => Icons.snowing,
        HazardCategory.bridge => Icons.broken_image_outlined,
        HazardCategory.trail => Icons.hiking,
        HazardCategory.signal => Icons.signal_cellular_off,
        HazardCategory.river => Icons.water,
        HazardCategory.obstacle => Icons.block,
        HazardCategory.other => Icons.report_outlined,
      };
}

HazardCategory categoryOf(String? code) =>
    HazardCategory.values.asNameMap()[(code ?? '').toLowerCase()] ??
    HazardCategory.other;

enum Severity { low, medium, high }

Severity severityOf(String? code) =>
    Severity.values.asNameMap()[(code ?? '').toLowerCase()] ?? Severity.medium;

enum Verification { unverified, communityConfirmed, verified, resolved }

const _verificationCodes = {
  Verification.unverified: 'UNVERIFIED',
  Verification.communityConfirmed: 'COMMUNITY_CONFIRMED',
  Verification.verified: 'VERIFIED',
  Verification.resolved: 'RESOLVED',
};

String verificationCode(Verification v) => _verificationCodes[v]!;

Verification verificationOf(String? code) => _verificationCodes.entries
    .firstWhere((e) => e.value == code,
        orElse: () => const MapEntry(Verification.unverified, 'UNVERIFIED'))
    .key;

/// Kept apart from the verification status: one says what the server knows,
/// the other what the community thinks.
enum SyncStatus { pending, syncing, synced, failed }

String syncCode(SyncStatus s) => s.name.toUpperCase();

SyncStatus syncOf(String? code) =>
    SyncStatus.values.asNameMap()[(code ?? '').toLowerCase()] ??
    SyncStatus.pending;

/// What this user said about someone else's report.
enum Vote { confirm, resolve, flag }

Vote? voteOf(String? code) => Vote.values.asNameMap()[code ?? ''];

/// Three independent confirmations make a report COMMUNITY_CONFIRMED (MVP).
const confirmationsNeeded = 3;

class HazardReport {
  const HazardReport({
    required this.id,
    required this.userId,
    required this.category,
    required this.severity,
    required this.description,
    required this.lat,
    required this.lng,
    required this.createdAt,
    required this.updatedAt,
    this.routeId,
    this.accuracyM,
    this.photoPath,
    this.photoUrl,
    this.verification = Verification.unverified,
    this.confirmations = 0,
    this.sync = SyncStatus.pending,
    this.syncError,
    this.mine = false,
    this.myVote,
    this.voteSync = SyncStatus.synced,
    this.isDemo = false,
  });

  final String id;
  final String userId;
  final String? routeId;
  final HazardCategory category;
  final Severity severity;
  final String description;
  final double lat;
  final double lng;
  final double? accuracyM;

  /// A copy in the app's own folder.
  final String? photoPath;

  /// Where the server keeps the photo.
  final String? photoUrl;
  final DateTime createdAt;
  final DateTime updatedAt;
  final Verification verification;
  final int confirmations;
  final SyncStatus sync;
  final String? syncError;

  /// Written on this phone by this user.
  final bool mine;
  final Vote? myVote;
  final SyncStatus voteSync;

  /// Example data that ships with the app; never sent to the server.
  final bool isDemo;

  bool get active => verification != Verification.resolved;

  HazardReport copyWith({
    SyncStatus? sync,
    String? syncError,
    bool clearError = false,
    Verification? verification,
    int? confirmations,
    String? photoUrl,
    DateTime? updatedAt,
    Vote? myVote,
    SyncStatus? voteSync,
  }) =>
      HazardReport(
        id: id,
        userId: userId,
        routeId: routeId,
        category: category,
        severity: severity,
        description: description,
        lat: lat,
        lng: lng,
        accuracyM: accuracyM,
        photoPath: photoPath,
        photoUrl: photoUrl ?? this.photoUrl,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        verification: verification ?? this.verification,
        confirmations: confirmations ?? this.confirmations,
        sync: sync ?? this.sync,
        syncError: clearError ? null : (syncError ?? this.syncError),
        mine: mine,
        myVote: myVote ?? this.myVote,
        voteSync: voteSync ?? this.voteSync,
        isDemo: isDemo,
      );

  /// What is sent to POST /api/hazards. The verification status is never
  /// sent: the server decides it.
  Map<String, Object?> toCreateJson() => {
        'report_id': id,
        'route_id': routeId,
        'category': category.code,
        'severity': severity.name.toUpperCase(),
        'description': description,
        'latitude': lat,
        'longitude': lng,
        'location_accuracy': accuracyM,
        'created_at': createdAt.toUtc().toIso8601String(),
      };

  /// A report as the server returns it.
  static HazardReport fromServer(Map<String, dynamic> j, String myUserId) {
    final lat = (j['latitude'] as num).toDouble();
    final lng = (j['longitude'] as num).toDouble();
    if (lat.abs() > 90 || lng.abs() > 180) {
      throw const FormatException('coordinates');
    }
    final id = j['report_id'] as String;
    if (id.isEmpty || id.length > 64) throw const FormatException('id');
    return HazardReport(
      id: id,
      userId: j['user_id'] as String? ?? '',
      routeId: j['route_id'] as String?,
      category: categoryOf(j['category'] as String?),
      severity: severityOf(j['severity'] as String?),
      description: (j['description'] as String? ?? '').trim(),
      lat: lat,
      lng: lng,
      accuracyM: (j['location_accuracy'] as num?)?.toDouble(),
      photoUrl: j['photo_url'] as String?,
      createdAt: DateTime.parse(j['created_at'] as String).toLocal(),
      updatedAt:
          DateTime.parse((j['updated_at'] ?? j['created_at']) as String)
              .toLocal(),
      verification: verificationOf(j['verification_status'] as String?),
      confirmations: (j['confirmation_count'] as num?)?.toInt() ?? 0,
      sync: SyncStatus.synced,
      mine: j['user_id'] == myUserId,
      myVote: voteOf(j['my_vote'] as String?),
    );
  }
}

/// Metres from a point to the nearest segment of a route.
double distanceToRouteM(double lat, double lng, MountainRoute route) {
  final pts = route.points;
  if (pts.isEmpty) return double.infinity;
  if (pts.length == 1) return distanceM(lat, lng, pts.first.lat, pts.first.lng);
  // A flat projection is accurate enough over a few kilometres.
  final kx = 111320 * math.cos(lat * math.pi / 180);
  const ky = 110540.0;
  var best = double.infinity;
  for (var i = 0; i < pts.length - 1; i++) {
    final ax = (pts[i].lng - lng) * kx, ay = (pts[i].lat - lat) * ky;
    final bx = (pts[i + 1].lng - lng) * kx, by = (pts[i + 1].lat - lat) * ky;
    final dx = bx - ax, dy = by - ay;
    final len = dx * dx + dy * dy;
    var t = len == 0 ? 0.0 : -(ax * dx + ay * dy) / len;
    t = t.clamp(0.0, 1.0);
    final px = ax + t * dx, py = ay + t * dy;
    best = math.min(best, math.sqrt(px * px + py * py));
  }
  return best;
}

/// A hazard near a route, for the route card and SafeRisk.
class NearbyHazard {
  const NearbyHazard(this.report, this.distanceM);
  final HazardReport report;
  final double distanceM;

  int ageDays(DateTime now) => now.difference(report.createdAt).inDays;
}

/// Reports closer than this to the route line count for it.
const nearRouteM = 500.0;

/// Older unconfirmed reports are probably out of date.
const freshDays = 30;

/// Active, recent enough and near the route, nearest first. Verified or
/// community-confirmed reports stay relevant for longer.
List<NearbyHazard> hazardsNear(
  MountainRoute route,
  Iterable<HazardReport> reports,
  DateTime now,
) {
  final out = <NearbyHazard>[];
  for (final r in reports) {
    if (!r.active) continue;
    final confirmed = r.verification == Verification.verified ||
        r.verification == Verification.communityConfirmed;
    final age = now.difference(r.createdAt).inDays;
    if (age > (confirmed ? freshDays * 3 : freshDays)) continue;
    final d = distanceToRouteM(r.lat, r.lng, route);
    if (d <= nearRouteM) out.add(NearbyHazard(r, d));
  }
  out.sort((a, b) => a.distanceM.compareTo(b.distanceM));
  return out;
}

/// Filters on the hazard map.
class HazardFilter {
  const HazardFilter({
    this.categories = const {},
    this.maxAgeDays,
    this.statuses = const {},
    this.showDemo = true,
    this.showResolved = false,
  });

  /// Empty: every category.
  final Set<HazardCategory> categories;
  final int? maxAgeDays;

  /// Empty: every status.
  final Set<Verification> statuses;
  final bool showDemo;
  final bool showResolved;

  bool get isDefault =>
      categories.isEmpty &&
      maxAgeDays == null &&
      statuses.isEmpty &&
      showDemo &&
      !showResolved;

  bool accepts(HazardReport r, DateTime now) {
    if (!showDemo && r.isDemo) return false;
    if (!showResolved &&
        r.verification == Verification.resolved &&
        !statuses.contains(Verification.resolved)) {
      return false;
    }
    if (categories.isNotEmpty && !categories.contains(r.category)) {
      return false;
    }
    if (statuses.isNotEmpty && !statuses.contains(r.verification)) {
      return false;
    }
    final days = maxAgeDays;
    if (days != null && now.difference(r.createdAt).inHours > days * 24) {
      return false;
    }
    return true;
  }

  HazardFilter copyWith({
    Set<HazardCategory>? categories,
    int? maxAgeDays,
    bool clearAge = false,
    Set<Verification>? statuses,
    bool? showDemo,
    bool? showResolved,
  }) =>
      HazardFilter(
        categories: categories ?? this.categories,
        maxAgeDays: clearAge ? null : (maxAgeDays ?? this.maxAgeDays),
        statuses: statuses ?? this.statuses,
        showDemo: showDemo ?? this.showDemo,
        showResolved: showResolved ?? this.showResolved,
      );
}
