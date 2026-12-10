import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/ui.dart';
import '../../emergency/presentation/sos_screen.dart';
import '../../localization/localization.dart';
import '../../maps/presentation/offline_maps_screen.dart';
import '../../risk_assessment/presentation/risk_screen.dart';
import '../../routes/data/route_repository.dart';
import '../../routes/domain/mountain_route.dart';

class SafetyScreen extends ConsumerWidget {
  const SafetyScreen({super.key});

  static const _tips = 7;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      children: [
        Text(t('tab.safety'),
            style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 14),
        FilledButton.icon(
          style: FilledButton.styleFrom(
              backgroundColor: AppColors.emergency,
              foregroundColor: Colors.white),
          onPressed: () => openScreen(context, const SosScreen()),
          icon: const Icon(Icons.sos),
          label: Text(t('sos.test_title')),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => openScreen(context, const OfflineMapsScreen()),
          icon: const Icon(Icons.download_for_offline_outlined),
          label: Text(t('home.offline_maps')),
        ),
        SectionTitle(t('safety.assess')),
        AsyncBody<List<MountainRoute>>(
          value: ref.watch(routesProvider),
          onRetry: () => ref.invalidate(routesProvider),
          builder: (routes) => Wrap(spacing: 8, runSpacing: 4, children: [
            for (final r in routes)
              ActionChip(
                label: Text(r.name.of(t.lang)),
                onPressed: () =>
                    openScreen(context, RiskScreen(routeId: r.id)),
              ),
          ]),
        ),
        SectionTitle(t('safety.tips')),
        NoticeBox(t('safety.tips_note')),
        for (var i = 1; i <= _tips; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: AppCard(
              child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.check, color: AppColors.emerald),
                    const SizedBox(width: 12),
                    Expanded(child: Text(t('tip.$i'))),
                  ]),
            ),
          ),
      ],
    );
  }
}
