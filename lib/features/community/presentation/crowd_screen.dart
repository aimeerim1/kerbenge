import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/ui.dart';
import '../../localization/localization.dart';
import '../data/hazard_reports.dart';
import 'hazard_form.dart';

/// SafeCrowd: hazards that tourists have reported.
class CrowdScreen extends ConsumerWidget {
  const CrowdScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('SafeCrowd')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openScreen(context, const HazardForm()),
        icon: const Icon(Icons.add),
        label: Text(t('crowd.new')),
      ),
      body: AsyncBody<List<HazardReport>>(
        value: ref.watch(hazardReportsProvider),
        onRetry: () => ref.invalidate(hazardReportsProvider),
        builder: (reports) => ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
          children: [
            NoticeBox(t('crowd.local')),
            if (reports.isEmpty)
              EmptyState(
                  icon: Icons.landscape_outlined, text: t('crowd.empty')),
            for (final r in reports) ...[
              _ReportCard(r),
              const SizedBox(height: 12),
            ],
          ],
        ),
      ),
    );
  }
}

class _ReportCard extends ConsumerWidget {
  const _ReportCard(this.report);
  final HazardReport report;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final photo = report.photoPath;
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (photo != null)
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Image.file(File(photo),
                height: 160,
                width: double.infinity,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox.shrink()),
          ),
        Row(children: [
          Expanded(
            child: Text(t('report.${report.type}'),
                style: Theme.of(context).textTheme.titleLarge),
          ),
          IconButton(
            tooltip: t('common.delete'),
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              try {
                await ref.read(hazardRepositoryProvider).delete(report);
              } catch (_) {
                if (context.mounted) showMessage(context, t('common.error'));
              }
              ref.invalidate(hazardReportsProvider);
            },
          ),
        ]),
        if (report.description.isNotEmpty) Text(report.description),
        const SizedBox(height: 6),
        Text(
          '${report.lat.toStringAsFixed(5)}, ${report.lng.toStringAsFixed(5)}  ·  ${formatDateTime(report.time)}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 4),
        Text(t('crowd.unverified'),
            style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontWeight: FontWeight.w700)),
      ]),
    );
  }
}
