import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/ui.dart';
import '../../localization/localization.dart';
import '../application/crowd_sync.dart';
import '../data/crowd_api.dart';
import '../domain/hazard.dart';
import 'hazard_details.dart';

/// A round category sign: the colour of its map marker and its icon.
class CategoryDot extends StatelessWidget {
  const CategoryDot(this.category, {super.key, this.size = 40});
  final HazardCategory category;
  final double size;

  @override
  Widget build(BuildContext context) {
    final light = category.color.computeLuminance() > 0.6;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: category.color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
      ),
      child: Icon(category.icon,
          size: size * 0.55, color: light ? Colors.black87 : Colors.white),
    );
  }
}

Color verificationColor(Verification v) => switch (v) {
      Verification.unverified => AppColors.warning,
      Verification.communityConfirmed => AppColors.accent,
      Verification.verified => AppColors.emerald,
      Verification.resolved => const Color(0xFF9E9E9E),
    };

Color syncColor(SyncStatus s) => switch (s) {
      SyncStatus.pending => AppColors.warning,
      SyncStatus.syncing => AppColors.lilac,
      SyncStatus.synced => AppColors.emerald,
      SyncStatus.failed => AppColors.emergency,
    };

IconData syncIcon(SyncStatus s) => switch (s) {
      SyncStatus.pending => Icons.schedule,
      SyncStatus.syncing => Icons.cloud_upload_outlined,
      SyncStatus.synced => Icons.cloud_done_outlined,
      SyncStatus.failed => Icons.error_outline,
    };

class Pill extends StatelessWidget {
  const Pill(this.text, this.color, {super.key, this.icon});
  final String text;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.6)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 4),
          ],
          Text(text,
              style: TextStyle(
                  color: color, fontSize: 12, fontWeight: FontWeight.w700)),
        ]),
      );
}

class VerificationPill extends ConsumerWidget {
  const VerificationPill(this.v, {super.key});
  final Verification v;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Pill(
      ref.watch(trProvider)('hz.ver.${verificationCode(v)}'),
      verificationColor(v),
      icon: v == Verification.verified ? Icons.verified_outlined : null);
}

class SyncPill extends ConsumerWidget {
  const SyncPill(this.s, {super.key});
  final SyncStatus s;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Pill(
      ref.watch(trProvider)('hz.sync.${syncCode(s)}'), syncColor(s),
      icon: syncIcon(s));
}

/// The photo: this phone's copy first, then the server's.
class HazardPhoto extends ConsumerWidget {
  const HazardPhoto(this.report, {super.key, this.height = 200});
  final HazardReport report;
  final double height;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final local = report.photoPath;
    final base = ref.watch(crowdSyncProvider).serverUrl;
    final remote = photoUrlFor(base, report.photoUrl);
    Widget? image;
    if (local != null) {
      image = Image.file(File(local),
          height: height,
          width: double.infinity,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => const SizedBox.shrink());
    } else if (remote != null) {
      image = Image.network(remote,
          height: height,
          width: double.infinity,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => const SizedBox.shrink());
    }
    if (image == null) return const SizedBox.shrink();
    return ClipRRect(borderRadius: BorderRadius.circular(18), child: image);
  }
}

/// One report in a list.
class HazardTile extends ConsumerWidget {
  const HazardTile(this.report,
      {super.key, this.distanceM, this.showSync = false});
  final HazardReport report;
  final double? distanceM;
  final bool showSync;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final r = report;
    final d = distanceM;
    return Card(
      key: Key('hazard_${r.id}'),
      child: InkWell(
        onTap: () => openScreen(context, HazardDetailsScreen(reportId: r.id)),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CategoryDot(r.category),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Expanded(
                        child: Text(t('hz.cat.${r.category.name}'),
                            style: Theme.of(context).textTheme.titleMedium),
                      ),
                      if (r.isDemo) const DemoBadge(),
                    ]),
                    if (r.description.isNotEmpty)
                      Text(r.description,
                          maxLines: 2, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 6),
                    Text(
                      [
                        t('hz.sev.${r.severity.name}'),
                        formatDateTime(r.createdAt),
                        if (d != null) t('hz.from_route', {'m': '${d.round()}'}),
                        if (r.confirmations > 0)
                          t('hz.confirms', {'n': '${r.confirmations}'}),
                      ].join('  ·  '),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 8),
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      VerificationPill(r.verification),
                      if (showSync && !r.isDemo) SyncPill(r.sync),
                    ]),
                  ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// A hazard warning for a route card. No reports is not proof of safety, so
/// that is said too.
class RouteHazardsCard extends ConsumerWidget {
  const RouteHazardsCard({super.key, required this.routeId});
  final String routeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final near = ref.watch(routeHazardsProvider(routeId)).valueOrNull;
    if (near == null) return const SizedBox.shrink();
    if (near.isEmpty) {
      return NoticeBox(t('hz.route_none'),
          color: AppColors.lilac, icon: Icons.info_outline);
    }
    final high = near.where((h) => h.report.severity == Severity.high).length;
    return Container(
      key: const Key('route_hazards'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.5)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.report_gmailerrorred, color: AppColors.warning),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              t('hz.route_count',
                  {'n': '${near.length}', 'm': '${near.first.distanceM.round()}'}),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ]),
        if (high > 0)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(t('hz.route_high', {'n': '$high'})),
          ),
        const SizedBox(height: 8),
        for (final h in near.take(3))
          InkWell(
            onTap: () => openScreen(
                context, HazardDetailsScreen(reportId: h.report.id)),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(children: [
                CategoryDot(h.report.category, size: 28),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                      '${t('hz.cat.${h.report.category.name}')} · ${h.distanceM.round()} m · ${t('hz.ver.${verificationCode(h.report.verification)}')}${h.report.isDemo ? ' · DEMO' : ''}'),
                ),
                const Icon(Icons.chevron_right, size: 18),
              ]),
            ),
          ),
        const SizedBox(height: 4),
        Text(t('hz.not_official'), style: Theme.of(context).textTheme.bodySmall),
      ]),
    );
  }
}
