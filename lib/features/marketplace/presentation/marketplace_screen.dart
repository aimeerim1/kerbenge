import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/ui.dart';
import '../../localization/localization.dart';
import '../data/service_repository.dart';
import '../domain/service_offer.dart';

/// Phase 1: catalogue and filter. Booking is Phase 3.
class MarketplaceScreen extends ConsumerStatefulWidget {
  const MarketplaceScreen({super.key});

  @override
  ConsumerState<MarketplaceScreen> createState() => _MarketplaceScreenState();
}

class _MarketplaceScreenState extends ConsumerState<MarketplaceScreen> {
  String? _category;

  static IconData _icon(String category) => switch (category) {
        'guide' => Icons.hiking,
        'gear' => Icons.backpack_outlined,
        'satcom' => Icons.satellite_alt,
        'tracker' => Icons.gps_fixed,
        'insurance' => Icons.health_and_safety_outlined,
        'transport' => Icons.directions_car_outlined,
        'course' => Icons.school_outlined,
        _ => Icons.workspace_premium_outlined,
      };

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final text = Theme.of(context).textTheme;
    return AsyncBody<List<ServiceOffer>>(
      value: ref.watch(servicesProvider),
      onRetry: () => ref.invalidate(servicesProvider),
      builder: (all) {
        final categories = {for (final s in all) s.category};
        final shown = all
            .where((s) => _category == null || s.category == _category)
            .toList();
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            Text(t('tab.market'), style: text.headlineMedium),
            const SizedBox(height: 12),
            NoticeBox(t('market.demo')),
            Wrap(spacing: 8, children: [
              ChoiceChip(
                label: Text(t('explore.all')),
                selected: _category == null,
                onSelected: (_) => setState(() => _category = null),
              ),
              for (final c in categories)
                ChoiceChip(
                  label: Text(t('cat.$c')),
                  selected: _category == c,
                  onSelected: (_) => setState(() => _category = c),
                ),
            ]),
            const SizedBox(height: 12),
            for (final s in shown)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: AppCard(
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(_icon(s.category), size: 32),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(s.name.of(t.lang),
                                    style: text.titleMedium),
                                Text(s.description.of(t.lang)),
                                const SizedBox(height: 6),
                                Wrap(
                                    spacing: 8,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                          t('unit.som', {
                                            'n': groupDigits(s.priceSom)
                                          }),
                                          style: text.titleMedium),
                                      Text(s.provider),
                                      const DemoBadge(),
                                    ]),
                              ]),
                        ),
                      ]),
                ),
              ),
          ],
        );
      },
    );
  }
}
