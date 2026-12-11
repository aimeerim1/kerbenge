import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/ethno.dart';
import '../../../core/widgets/ui.dart';
import '../../localization/localization.dart';
import '../application/crowd_sync.dart';
import '../data/hazard_reports.dart';
import '../domain/hazard.dart';
import 'hazard_widgets.dart';

/// The reports made on this phone, with what the server and the community
/// know about them.
class MyReportsScreen extends ConsumerWidget {
  const MyReportsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final sync = ref.watch(crowdSyncProvider);
    return Scaffold(
      appBar: AppBar(title: Text(t('hz.mine'))),
      body: AsyncBody<List<HazardReport>>(
        value: ref.watch(hazardReportsProvider),
        onRetry: () => ref.invalidate(hazardReportsProvider),
        builder: (all) {
          final mine = [
            for (final r in all)
              if (r.mine && !r.isDemo) r,
          ];
          final waiting =
              mine.where((r) => r.sync != SyncStatus.synced).length;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            children: [
              const HornBand(height: 16),
              const SizedBox(height: 8),
              Row(children: [
                _Count(t('hz.total'), '${mine.length}'),
                _Count(t('hz.waiting'), '$waiting'),
                _Count(
                    t('hz.confirmed_short'),
                    '${mine.where((r) => r.verification == Verification.communityConfirmed || r.verification == Verification.verified).length}'),
              ]),
              const SizedBox(height: 10),
              if (waiting > 0)
                NoticeBox(t('hz.queue_note', {'n': '$waiting'}),
                    color: AppColors.warning, icon: Icons.schedule),
              if (sync.error != null && waiting > 0)
                Text(t('hz.err.${sync.error!.name}'),
                    style: const TextStyle(color: AppColors.emergency)),
              if (waiting > 0)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    key: const Key('send_all'),
                    onPressed: sync.running
                        ? null
                        : () async {
                            for (final r in mine) {
                              if (r.sync == SyncStatus.failed) {
                                await ref
                                    .read(crowdSyncProvider.notifier)
                                    .retry(r.id);
                              }
                            }
                            await ref.read(crowdSyncProvider.notifier).sync();
                          },
                    icon: const Icon(Icons.cloud_upload_outlined),
                    label: Text(t('hz.send_all')),
                  ),
                ),
              if (mine.isEmpty)
                EmptyState(
                    icon: Icons.add_location_alt_outlined,
                    text: t('hz.mine_empty')),
              for (final r in mine) ...[
                HazardTile(r, showSync: true),
                if (r.sync == SyncStatus.failed)
                  Padding(
                    padding: const EdgeInsets.only(left: 8, bottom: 8),
                    child: Row(children: [
                      Expanded(
                        child: Text(r.syncError ?? '',
                            style: Theme.of(context).textTheme.bodySmall),
                      ),
                      TextButton.icon(
                        key: Key('retry_${r.id}'),
                        onPressed: () =>
                            ref.read(crowdSyncProvider.notifier).retry(r.id),
                        icon: const Icon(Icons.refresh),
                        label: Text(t('hz.retry')),
                      ),
                    ]),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _Count extends StatelessWidget {
  const _Count(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(children: [
              BigText(value, size: 30),
              Text(label,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall),
            ]),
          ),
        ),
      );
}
