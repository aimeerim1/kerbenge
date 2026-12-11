import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../together/presentation/together_screens.dart';
import '../../safe_fall/presentation/safe_fall_screens.dart';
import '../../assistant/presentation/assistant_screen.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/ui.dart';
import '../../battery/domain/safe_battery.dart';
import '../../community/presentation/crowd_screen.dart';
import '../../emergency/presentation/sos_screen.dart';
import '../../localization/localization.dart';
import '../../maps/presentation/offline_maps_screen.dart';
import '../../mesh_network/presentation/mesh_panel.dart';
import '../../navigation/data/trip_controller.dart';
import '../../navigation/presentation/hike_screen.dart';
import '../../risk_assessment/presentation/risk_screen.dart';
import '../../routes/data/route_repository.dart';
import '../../routes/domain/mountain_route.dart';

class SafetyScreen extends ConsumerWidget {
  const SafetyScreen({super.key});

  static const _tips = 7;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final level = ref.watch(batteryLevelProvider).valueOrNull;
    final hiking = ref.watch(tripProvider).valueOrNull != null;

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
          label: const Text('SOS'),
        ),
        const SizedBox(height: 14),
        _Tool(Icons.support_agent, t('ai.title'), t('ai.tool'),
            () => openScreen(context, const AssistantScreen())),
        _Tool(Icons.groups_outlined, t('tg.title'), t('tg.tool'),
            () => openScreen(context, const TogetherScreen())),
        const SafeFallPanel(),
        const SizedBox(height: 8),
        _Tool(Icons.hub_outlined, 'SafeMesh', t('safety.mesh'),
            () => openScreen(context, const MeshScreen())),
        _Tool(Icons.report_outlined, 'SafeCrowd', t('safety.crowd'),
            () => openScreen(context, const CrowdScreen())),
        _Tool(
            Icons.keyboard_return,
            'SafeReturn',
            t(hiking ? 'safety.return_on' : 'safety.return'),
            hiking ? () => openScreen(context, const HikeScreen()) : null),
        _Tool(
            Icons.battery_5_bar,
            'SafeBattery',
            level == null
                ? t('battery.unknown')
                : '${t('battery.left', {
                        'n': '$level',
                        'h': forecastBattery(level)
                            .hoursLeft
                            .toStringAsFixed(0),
                      })}. ${t('battery.tips')}',
            null),
        _Tool(Icons.download_for_offline_outlined, t('home.offline_maps'),
            t('map.hint'),
            () => openScreen(context, const OfflineMapsScreen())),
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

class _Tool extends StatelessWidget {
  const _Tool(this.icon, this.title, this.text, this.onTap);
  final IconData icon;
  final String title;
  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: AppCard(
          onTap: onTap,
          child: Row(children: [
            Icon(icon,
                size: 30, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.titleLarge),
                    Text(text),
                  ]),
            ),
            if (onTap != null) const Icon(Icons.chevron_right),
          ]),
        ),
      );
}
