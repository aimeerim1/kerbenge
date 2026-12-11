import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/connectivity_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/ethno.dart';
import '../../../core/widgets/ui.dart';
import '../../localization/localization.dart';
import '../../maps/presentation/route_map.dart';
import '../../routes/data/route_repository.dart';
import '../application/crowd_sync.dart';
import '../data/crowd_api.dart';
import '../data/hazard_reports.dart';
import '../domain/hazard.dart';
import 'hazard_details.dart';
import 'hazard_form.dart';
import 'hazard_widgets.dart';
import 'my_reports_screen.dart';

final hazardFilterProvider =
    StateProvider<HazardFilter>((ref) => const HazardFilter());

/// SafeCrowd: the shared hazard map.
class CrowdScreen extends ConsumerWidget {
  const CrowdScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final filter = ref.watch(hazardFilterProvider);
    final routes = ref.watch(routesProvider).valueOrNull ?? const [];
    return Scaffold(
      appBar: AppBar(
        title: const Text('SafeCrowd'),
        actions: [
          IconButton(
            key: const Key('my_reports'),
            tooltip: t('hz.mine'),
            icon: const Icon(Icons.person_pin_circle_outlined),
            onPressed: () => openScreen(context, const MyReportsScreen()),
          ),
          IconButton(
            key: const Key('crowd_server'),
            tooltip: t('hz.server'),
            icon: const Icon(Icons.dns_outlined),
            onPressed: () => showServerDialog(context, ref),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('report_hazard'),
        onPressed: () => openScreen(context, const HazardForm()),
        icon: const Icon(Icons.add_location_alt_outlined),
        label: Text(t('hz.report')),
      ),
      body: Column(children: [
        const HornBand(height: 16),
        const _SyncStrip(),
        _FilterBar(filter),
        Expanded(
          flex: 5,
          child: RouteMap(
            routes: routes,
            hazardFilter: filter,
            topInset: 8,
            onHazardTap: (id) =>
                openScreen(context, HazardDetailsScreen(reportId: id)),
          ),
        ),
        Expanded(
          flex: 4,
          child: AsyncBody<List<HazardReport>>(
            value: ref.watch(hazardReportsProvider),
            onRetry: () => ref.invalidate(hazardReportsProvider),
            builder: (all) {
              final now = DateTime.now();
              final shown = [
                for (final r in all)
                  if (filter.accepts(r, now)) r,
              ];
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 96),
                children: [
                  Text(t('hz.shown', {'n': '${shown.length}'}),
                      style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 6),
                  if (shown.isEmpty)
                    EmptyState(
                        icon: Icons.landscape_outlined,
                        text: t('hz.empty')),
                  for (final r in shown) HazardTile(r),
                ],
              );
            },
          ),
        ),
      ]),
    );
  }
}

class _SyncStrip extends ConsumerWidget {
  const _SyncStrip();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final online = ref.watch(onlineProvider).valueOrNull;
    final sync = ref.watch(crowdSyncProvider);
    final last = sync.lastUpdate;
    final error = sync.error;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
      child: Row(children: [
        Pill(
          t(online == null
              ? 'hz.net_unknown'
              : online
                  ? 'hz.online'
                  : 'hz.offline'),
          online == true ? AppColors.emerald : AppColors.warning,
          icon: online == true ? Icons.wifi : Icons.wifi_off,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            error == CrowdError.notConfigured
                ? t('hz.no_server')
                : last == null
                    ? t('hz.never_updated')
                    : t('hz.updated', {'t': formatDateTime(last)}),
            key: const Key('crowd_updated'),
            style: Theme.of(context).textTheme.bodySmall,
            maxLines: 2,
          ),
        ),
        if (sync.running)
          const Padding(
            padding: EdgeInsets.all(12),
            child: SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2)),
          )
        else
          IconButton(
            key: const Key('crowd_sync'),
            tooltip: t('hz.sync_now'),
            icon: const Icon(Icons.sync),
            onPressed: () async {
              await ref.read(crowdSyncProvider.notifier).sync();
              final s = ref.read(crowdSyncProvider);
              if (context.mounted && s.error != null) {
                showMessage(context, t('hz.err.${s.error!.name}'));
              }
            },
          ),
      ]),
    );
  }
}

class _FilterBar extends ConsumerWidget {
  const _FilterBar(this.filter);
  final HazardFilter filter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    void set(HazardFilter f) =>
        ref.read(hazardFilterProvider.notifier).state = f;
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: ActionChip(
              key: const Key('hazard_filters'),
              avatar: Icon(Icons.tune,
                  size: 18,
                  color: filter.isDefault ? null : AppColors.accent),
              label: Text(t('hz.filters')),
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (_) => const _FilterSheet(),
              ),
            ),
          ),
          for (final days in const [1, 7, 30])
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: FilterChip(
                label: Text(t('hz.days', {'n': '$days'})),
                selected: filter.maxAgeDays == days,
                onSelected: (on) => set(on
                    ? filter.copyWith(maxAgeDays: days)
                    : filter.copyWith(clearAge: true)),
              ),
            ),
          for (final c in HazardCategory.values)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: FilterChip(
                avatar: Icon(c.icon, size: 16, color: c.color),
                label: Text(t('hz.cat.${c.name}')),
                selected: filter.categories.contains(c),
                onSelected: (on) => set(filter.copyWith(
                    categories: on
                        ? {...filter.categories, c}
                        : ({...filter.categories}..remove(c)))),
              ),
            ),
        ],
      ),
    );
  }
}

class _FilterSheet extends ConsumerWidget {
  const _FilterSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final f = ref.watch(hazardFilterProvider);
    void set(HazardFilter x) => ref.read(hazardFilterProvider.notifier).state = x;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SectionTitle(t('hz.f_category')),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final c in HazardCategory.values)
              FilterChip(
                avatar: CategoryDot(c, size: 22),
                label: Text(t('hz.cat.${c.name}')),
                selected: f.categories.contains(c),
                onSelected: (on) => set(f.copyWith(
                    categories: on
                        ? {...f.categories, c}
                        : ({...f.categories}..remove(c)))),
              ),
          ]),
          SectionTitle(t('hz.f_date')),
          Wrap(spacing: 6, children: [
            ChoiceChip(
                label: Text(t('hz.any_time')),
                selected: f.maxAgeDays == null,
                onSelected: (_) => set(f.copyWith(clearAge: true))),
            for (final d in const [1, 7, 30])
              ChoiceChip(
                  label: Text(t('hz.days', {'n': '$d'})),
                  selected: f.maxAgeDays == d,
                  onSelected: (_) => set(f.copyWith(maxAgeDays: d))),
          ]),
          SectionTitle(t('hz.f_status')),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final v in Verification.values)
              FilterChip(
                label: Text(t('hz.ver.${verificationCode(v)}')),
                selected: f.statuses.contains(v),
                onSelected: (on) => set(f.copyWith(
                    statuses:
                        on ? {...f.statuses, v} : ({...f.statuses}..remove(v)))),
              ),
          ]),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(t('hz.show_demo')),
            value: f.showDemo,
            onChanged: (v) => set(f.copyWith(showDemo: v)),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(t('hz.show_resolved')),
            value: f.showResolved,
            onChanged: (v) => set(f.copyWith(showResolved: v)),
          ),
          const SizedBox(height: 8),
          Row(children: [
            TextButton(
                onPressed: () => set(const HazardFilter()),
                child: Text(t('hz.reset'))),
            const Spacer(),
            FilledButton(
                onPressed: () => Navigator.pop(context),
                child: Text(t('common.close'))),
          ]),
        ]),
      ),
    );
  }
}

/// The address of the SafeCrowd server (backend/README.md).
Future<void> showServerDialog(BuildContext context, WidgetRef ref) async {
  final t = ref.read(trProvider);
  final url = await showDialog<String>(
    context: context,
    builder: (_) =>
        _ServerDialog(t, ref.read(crowdSyncProvider).serverUrl ?? 'http://'),
  );
  if (url == null) return;
  final clean = url.trim();
  final parsed = Uri.tryParse(clean);
  if (clean.isNotEmpty &&
      (parsed == null ||
          !(parsed.scheme == 'http' || parsed.scheme == 'https') ||
          parsed.host.isEmpty)) {
    if (context.mounted) showMessage(context, t('hz.server_bad'));
    return;
  }
  await ref.read(crowdSyncProvider.notifier).setServerUrl(clean);
  final s = ref.read(crowdSyncProvider);
  if (context.mounted && clean.isNotEmpty) {
    showMessage(context,
        s.error == null ? t('hz.server_ok') : t('hz.err.${s.error!.name}'));
  }
}

/// Owns its text controller for as long as the dialog is on screen.
class _ServerDialog extends StatefulWidget {
  const _ServerDialog(this.t, this.initial);
  final Tr t;
  final String initial;

  @override
  State<_ServerDialog> createState() => _ServerDialogState();
}

class _ServerDialogState extends State<_ServerDialog> {
  late final _c = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    return AlertDialog(
      title: Text(t('hz.server')),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(t('hz.server_text')),
        const SizedBox(height: 12),
        TextField(
          key: const Key('server_url'),
          controller: _c,
          keyboardType: TextInputType.url,
          autocorrect: false,
          decoration:
              const InputDecoration(hintText: 'http://192.168.1.10:8000'),
        ),
      ]),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, ''),
            child: Text(t('hz.server_clear'))),
        FilledButton(
            key: const Key('server_save'),
            onPressed: () => Navigator.pop(context, _c.text),
            child: Text(t('common.save'))),
      ],
    );
  }
}
