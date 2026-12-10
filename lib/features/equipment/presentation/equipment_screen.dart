import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/ui.dart';
import '../../localization/localization.dart';
import '../../marketplace/data/service_repository.dart';
import '../../marketplace/domain/service_offer.dart';
import '../data/equipment_repository.dart';
import '../domain/equipment_engine.dart';

class EquipmentScreen extends ConsumerWidget {
  const EquipmentScreen({super.key, required this.routeId});
  final String routeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final owned =
        ref.watch(ownedEquipmentProvider).valueOrNull ?? const <String>{};
    final services =
        ref.watch(servicesProvider).valueOrNull ?? const <ServiceOffer>[];

    return Scaffold(
      appBar: AppBar(title: const Text('SafeEquipment')),
      body: AsyncBody<List<RequiredItem>>(
        value: ref.watch(checklistProvider(routeId)),
        onRetry: () => ref.invalidate(checklistProvider(routeId)),
        builder: (items) => ListView(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
          children: [
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(t('gear.hint')),
            ),
            for (final item in items)
              CheckboxListTile(
                value: owned.contains(item.id),
                onChanged: (v) async {
                  try {
                    await ref
                        .read(ownedEquipmentProvider.notifier)
                        .toggle(item.id, v ?? false);
                  } catch (_) {
                    if (context.mounted) showMessage(context, t('common.error'));
                  }
                },
                title: Text(t('gear.${item.id}')),
                subtitle: _subtitle(t, item, owned, services),
              ),
          ],
        ),
      ),
    );
  }

  Widget? _subtitle(Tr t, RequiredItem item, Set<String> owned,
      List<ServiceOffer> services) {
    if (owned.contains(item.id)) return null;
    final offers = services.where((s) => s.covers.contains(item.id));
    final lines = [
      if (item.critical) t('gear.critical'),
      if (offers.isNotEmpty)
        t('gear.offer', {
          's': offers.first.name.of(t.lang),
          'p': groupDigits(offers.first.priceSom),
        }),
    ];
    if (lines.isEmpty) return null;
    return Text(lines.join('\n'),
        style:
            item.critical ? const TextStyle(color: AppColors.emergency) : null);
  }
}
