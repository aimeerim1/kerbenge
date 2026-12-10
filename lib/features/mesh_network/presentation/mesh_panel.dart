import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/ui.dart';
import '../../localization/localization.dart';
import '../application/mesh_controller.dart';

/// The SafeMesh switch and the list of connected phones.
class MeshPanel extends ConsumerWidget {
  const MeshPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final mesh = ref.watch(meshProvider);
    final active =
        mesh.status == MeshStatus.on || mesh.status == MeshStatus.starting;
    final status = switch (mesh.status) {
      MeshStatus.off => t('mesh.off'),
      MeshStatus.starting => t('mesh.starting'),
      MeshStatus.noPermission => t('mesh.no_permission'),
      MeshStatus.failed => t('mesh.failed'),
      MeshStatus.on => mesh.peers.isEmpty
          ? t('mesh.searching')
          : t('mesh.connected', {'n': '${mesh.peers.length}'}),
    };

    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.hub_outlined,
              color: mesh.peers.isEmpty ? null : AppColors.emerald),
          const SizedBox(width: 12),
          Expanded(
            child: Text('SafeMesh',
                style: Theme.of(context).textTheme.titleLarge),
          ),
          Switch(
            key: const Key('mesh_switch'),
            value: active,
            onChanged: (on) {
              final c = ref.read(meshProvider.notifier);
              if (on) {
                c.start();
              } else {
                c.stop();
              }
            },
          ),
        ]),
        Text(status),
        for (final name in mesh.peers.values)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(children: [
              const Icon(Icons.smartphone, size: 18),
              const SizedBox(width: 8),
              Expanded(child: Text(name.isEmpty ? t('mesh.phone') : name)),
            ]),
          ),
        const SizedBox(height: 8),
        Text(t('mesh.hint'), style: Theme.of(context).textTheme.bodySmall),
      ]),
    );
  }
}

class MeshScreen extends ConsumerWidget {
  const MeshScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('SafeMesh')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        const MeshPanel(),
        SectionTitle(t('mesh.how')),
        for (var i = 1; i <= 4; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: AppCard(child: Text('$i. ${t('mesh.step$i')}')),
          ),
      ]),
    );
  }
}
