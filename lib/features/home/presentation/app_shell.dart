import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/ui.dart';
import '../../emergency/presentation/sos_screen.dart';
import '../../localization/localization.dart';
import '../../marketplace/presentation/marketplace_screen.dart';
import '../../mesh_network/application/mesh_controller.dart';
import '../../profile/presentation/profile_screen.dart';
import '../../routes/presentation/explore_screen.dart';
import '../../safety/presentation/safety_screen.dart';
import 'home_screen.dart';

final tabProvider = StateProvider<int>((ref) => 0);

class AppShell extends ConsumerWidget {
  const AppShell({super.key});

  static const _icons = [
    Icons.wb_sunny_outlined,
    Icons.map_outlined,
    Icons.shield_outlined,
    Icons.storefront_outlined,
    Icons.person_outline,
  ];
  static const _labels = [
    'tab.home',
    'tab.explore',
    'tab.safety',
    'tab.market',
    'tab.profile',
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final tab = ref.watch(tabProvider);

    // An SOS from another phone is shown over whatever is open.
    ref.listen(meshProvider.select((m) => m.lastReceived), (_, message) {
      if (message == null) return;
      showDialog<void>(
        context: context,
        builder: (dialog) => AlertDialog(
          icon: const Icon(Icons.sos, color: AppColors.emergency, size: 40),
          title: Text(t('mesh.incoming')),
          content: Text([
            if (message.text.isNotEmpty) message.text,
            t('sos.${message.type}'),
            message.coordinates ?? t('loc.unknown'),
            formatDateTime(message.time),
          ].join('\n')),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialog);
                openScreen(context, const SosScreen());
              },
              child: Text(t('common.open')),
            ),
          ],
        ),
      );
    });

    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      // Only the visible tab is built: a hidden map would drain the battery.
      body: tab == 0
          ? const HomeScreen()
          : SafeArea(
              bottom: false,
              child: switch (tab) {
                1 => const ExploreScreen(),
                2 => const SafetyScreen(),
                3 => const MarketplaceScreen(),
                _ => const ProfileScreen(),
              },
            ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
          child: Card(
            shape: const StadiumBorder(),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(children: [
                for (var i = 0; i < _icons.length; i++)
                  Expanded(
                    child: Semantics(
                      selected: i == tab,
                      button: true,
                      child: InkWell(
                        key: Key('tab_$i'),
                        customBorder: const StadiumBorder(),
                        onTap: () => ref.read(tabProvider.notifier).state = i,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              vertical: 11, horizontal: 4),
                          child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(_icons[i],
                                    color: i == tab ? scheme.primary : null),
                                const SizedBox(height: 3),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(t(_labels[i]),
                                      maxLines: 1,
                                      style: TextStyle(
                                          fontSize: 12,
                                          color: i == tab
                                              ? scheme.primary
                                              : null)),
                                ),
                              ]),
                        ),
                      ),
                    ),
                  ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
