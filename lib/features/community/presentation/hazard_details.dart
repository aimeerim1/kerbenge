import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/ethno.dart';
import '../../../core/widgets/ui.dart';
import '../../localization/localization.dart';
import '../../maps/presentation/route_map.dart';
import '../application/crowd_sync.dart';
import '../data/hazard_reports.dart';
import '../domain/hazard.dart';
import 'hazard_widgets.dart';

class HazardDetailsScreen extends ConsumerWidget {
  const HazardDetailsScreen({super.key, required this.reportId});
  final String reportId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    return Scaffold(
      appBar: AppBar(title: Text(t('hz.details_title'))),
      body: AsyncBody<List<HazardReport>>(
        value: ref.watch(hazardReportsProvider),
        onRetry: () => ref.invalidate(hazardReportsProvider),
        builder: (all) {
          final r = all.where((x) => x.id == reportId).firstOrNull;
          if (r == null) {
            return EmptyState(icon: Icons.search_off, text: t('hz.gone'));
          }
          return _Details(r);
        },
      ),
    );
  }
}

class _Details extends ConsumerWidget {
  const _Details(this.r);
  final HazardReport r;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final sync = ref.watch(crowdSyncProvider);
    final coords = '${r.lat.toStringAsFixed(5)}, ${r.lng.toStringAsFixed(5)}';
    final canVote = !r.mine && !r.isDemo;

    Future<void> vote(Vote v) async {
      await ref.read(crowdSyncProvider.notifier).vote(r, v);
      final s = ref.read(crowdSyncProvider);
      if (!context.mounted) return;
      showMessage(
          context,
          s.error == null
              ? t('hz.vote_sent')
              : '${t('hz.vote_saved')} ${t('hz.err.${s.error!.name}')}');
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
      children: [
        const HornBand(height: 16),
        const SizedBox(height: 8),
        HazardPhoto(r, height: 220),
        const SizedBox(height: 14),
        Row(children: [
          CategoryDot(r.category, size: 48),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              BigText(t('hz.cat.${r.category.name}'), size: 28),
              Text('${t('hz.severity')}: ${t('hz.sev.${r.severity.name}')}'),
            ]),
          ),
          if (r.isDemo) const DemoBadge(),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 6, runSpacing: 6, children: [
          VerificationPill(r.verification),
          Pill(
              t('hz.confirms_of',
                  {'n': '${r.confirmations}', 'k': '$confirmationsNeeded'}),
              AppColors.lilac,
              icon: Icons.groups_outlined),
          if (r.mine && !r.isDemo) SyncPill(r.sync),
        ]),
        if (r.isDemo) ...[
          const SizedBox(height: 10),
          NoticeBox(t('hz.demo_note'), color: AppColors.warning),
        ],
        if (r.description.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(r.description, style: Theme.of(context).textTheme.bodyLarge),
        ],
        const SizedBox(height: 14),
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _Row(Icons.event, t('hz.found'), formatDateTime(r.createdAt)),
            _Row(Icons.place_outlined, t('hz.coords'), coords,
                onTap: () async {
              await Clipboard.setData(ClipboardData(text: coords));
              if (context.mounted) showMessage(context, t('mesh.copied'));
            }),
            if (r.accuracyM != null)
              _Row(Icons.gps_fixed, t('hz.accuracy'), '±${r.accuracyM!.round()} m'),
          ]),
        ),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: SizedBox(
            height: 220,
            child: RouteMap(
              routes: const [],
              interactive: false,
              hazardFilter: const HazardFilter(showResolved: true),
              initialTarget: (lat: r.lat, lng: r.lng),
              initialZoom: 14,
            ),
          ),
        ),
        const SizedBox(height: 12),
        NoticeBox(t('hz.not_official'),
            color: AppColors.lilac, icon: Icons.info_outline),
        if (r.mine && r.sync == SyncStatus.failed) ...[
          NoticeBox('${t('hz.sync.FAILED')}: ${r.syncError ?? ''}',
              color: AppColors.emergency, icon: Icons.error_outline),
          FilledButton.icon(
            onPressed: () => ref.read(crowdSyncProvider.notifier).retry(r.id),
            icon: const Icon(Icons.refresh),
            label: Text(t('hz.retry')),
          ),
        ],
        if (canVote) ...[
          SectionTitle(t('hz.your_opinion')),
          if (r.myVote != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                '${t('hz.your_vote')}: ${t('hz.vote.${r.myVote!.name}')}'
                '${r.voteSync == SyncStatus.synced ? '' : ' · ${t('hz.sync.${syncCode(r.voteSync)}')}'}',
              ),
            ),
          _VoteButton(
            key: const Key('vote_confirm'),
            icon: Icons.check_circle_outline,
            label: t('hz.vote.confirm'),
            color: AppColors.accent,
            chosen: r.myVote == Vote.confirm,
            onPressed: sync.running ? null : () => vote(Vote.confirm),
          ),
          _VoteButton(
            key: const Key('vote_resolve'),
            icon: Icons.task_alt,
            label: t('hz.vote.resolve'),
            color: AppColors.emerald,
            chosen: r.myVote == Vote.resolve,
            onPressed: sync.running ? null : () => vote(Vote.resolve),
          ),
          _VoteButton(
            key: const Key('vote_flag'),
            icon: Icons.flag_outlined,
            label: t('hz.vote.flag'),
            color: AppColors.emergency,
            chosen: r.myVote == Vote.flag,
            onPressed: sync.running ? null : () => vote(Vote.flag),
          ),
          Text(t('hz.one_vote'), style: Theme.of(context).textTheme.bodySmall),
        ],
        if (r.mine && r.sync != SyncStatus.synced && !r.isDemo) ...[
          const SizedBox(height: 12),
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: AppColors.emergency),
            onPressed: () async {
              await ref.read(crowdSyncProvider.notifier).deleteLocal(r.id);
              if (context.mounted) Navigator.pop(context);
            },
            icon: const Icon(Icons.delete_outline),
            label: Text(t('hz.delete_local')),
          ),
        ],
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.icon, this.label, this.value, {this.onTap});
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            Icon(icon, size: 20, color: AppColors.ochre),
            const SizedBox(width: 10),
            Text('$label: '),
            Expanded(
              child: Text(value,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
            if (onTap != null) const Icon(Icons.copy, size: 16),
          ]),
        ),
      );
}

class _VoteButton extends StatelessWidget {
  const _VoteButton({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
    required this.chosen,
    required this.onPressed,
  });
  final IconData icon;
  final String label;
  final Color color;
  final bool chosen;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: color,
            backgroundColor: chosen ? color.withValues(alpha: 0.16) : null,
            side: BorderSide(color: color, width: chosen ? 2 : 1),
            minimumSize: const Size.fromHeight(48),
          ),
          onPressed: onPressed,
          icon: Icon(chosen ? Icons.check : icon),
          label: Text(label),
        ),
      );
}
