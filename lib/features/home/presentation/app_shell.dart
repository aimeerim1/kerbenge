import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../localization/localization.dart';
import '../../marketplace/presentation/marketplace_screen.dart';
import '../../profile/presentation/profile_screen.dart';
import '../../routes/presentation/explore_screen.dart';
import '../../safety/presentation/safety_screen.dart';
import 'home_screen.dart';

final tabProvider = StateProvider<int>((ref) => 0);

class AppShell extends ConsumerWidget {
  const AppShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final tab = ref.watch(tabProvider);
    return Scaffold(
      // Only the visible tab is built: a hidden map would drain the battery.
      body: SafeArea(
        child: switch (tab) {
          0 => const HomeScreen(),
          1 => const ExploreScreen(),
          2 => const SafetyScreen(),
          3 => const MarketplaceScreen(),
          _ => const ProfileScreen(),
        },
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => ref.read(tabProvider.notifier).state = i,
        destinations: [
          NavigationDestination(
              icon: const Icon(Icons.home_outlined),
              selectedIcon: const Icon(Icons.home),
              label: t('tab.home')),
          NavigationDestination(
              icon: const Icon(Icons.explore_outlined),
              selectedIcon: const Icon(Icons.explore),
              label: t('tab.explore')),
          NavigationDestination(
              icon: const Icon(Icons.shield_outlined),
              selectedIcon: const Icon(Icons.shield),
              label: t('tab.safety')),
          NavigationDestination(
              icon: const Icon(Icons.storefront_outlined),
              selectedIcon: const Icon(Icons.storefront),
              label: t('tab.market')),
          NavigationDestination(
              icon: const Icon(Icons.person_outline),
              selectedIcon: const Icon(Icons.person),
              label: t('tab.profile')),
        ],
      ),
    );
  }
}
