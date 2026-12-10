import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/ui.dart';
import '../../localization/localization.dart';
import '../../routes/data/route_repository.dart';
import '../../routes/domain/mountain_route.dart';
import 'download_map_button.dart';
import 'map_screen.dart';

class OfflineMapsScreen extends ConsumerWidget {
  const OfflineMapsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    return Scaffold(
      appBar: AppBar(title: Text(t('home.offline_maps'))),
      body: AsyncBody<List<MountainRoute>>(
        value: ref.watch(routesProvider),
        onRetry: () => ref.invalidate(routesProvider),
        builder: (routes) => ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(t('map.hint')),
            for (final r in routes) ...[
              SectionTitle(
                r.name.of(t.lang),
                trailing: TextButton(
                  onPressed: () => openScreen(context, MapScreen(route: r)),
                  child: Text(t('map.open')),
                ),
              ),
              DownloadMapButton(route: r),
            ],
          ],
        ),
      ),
    );
  }
}
