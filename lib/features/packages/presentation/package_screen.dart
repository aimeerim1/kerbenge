import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/ui.dart';
import '../../localization/localization.dart';
import '../../marketplace/data/service_repository.dart';
import '../../marketplace/domain/service_offer.dart';
import '../../risk_assessment/application/risk_providers.dart';
import '../data/package_repository.dart';

class _PackageData {
  const _PackageData(this.offers, this.recommended, this.saved);
  final List<ServiceOffer> offers;
  final Set<String> recommended;
  final Set<String>? saved;
}

final _packageDataProvider = FutureProvider.autoDispose
    .family<_PackageData, String>((ref, routeId) async {
  final offers = await ref.watch(servicesProvider.future);
  final view = await ref.watch(riskProvider(routeId).future);
  final saved = await ref.watch(packageRepositoryProvider).load(routeId);
  return _PackageData(
    offers,
    ref.watch(packageCalculatorProvider).recommend(view.assessment, offers),
    saved,
  );
});

/// SafePackage: services that answer the findings of SafeRisk.
class PackageScreen extends ConsumerStatefulWidget {
  const PackageScreen({super.key, required this.routeId});
  final String routeId;

  @override
  ConsumerState<PackageScreen> createState() => _PackageScreenState();
}

class _PackageScreenState extends ConsumerState<PackageScreen> {
  /// Null until the tourist changes something.
  Set<String>? _edited;

  Future<void> _save(Set<String> ids, List<ServiceOffer> offers) async {
    final t = ref.read(trProvider);
    final totals = ref
        .read(packageCalculatorProvider)
        .totals(offers.where((o) => ids.contains(o.id)));
    var ok = true;
    try {
      await ref
          .read(packageRepositoryProvider)
          .save(widget.routeId, ids, totals);
    } catch (e) {
      debugPrint('Package was not saved: $e');
      ok = false;
    }
    if (mounted) showMessage(context, t(ok ? 'pkg.saved' : 'common.error'));
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final data = ref.watch(_packageDataProvider(widget.routeId));
    return Scaffold(
      appBar: AppBar(title: const Text('SafePackage')),
      body: AsyncBody<_PackageData>(
        value: data,
        onRetry: () => ref.invalidate(_packageDataProvider(widget.routeId)),
        builder: (d) => _content(context, t, d),
      ),
    );
  }

  Widget _content(BuildContext context, Tr t, _PackageData d) {
    final selected = _edited ?? d.saved ?? d.recommended;
    final totals = ref
        .watch(packageCalculatorProvider)
        .totals(d.offers.where((o) => selected.contains(o.id)));
    String som(int n) => t('unit.som', {'n': groupDigits(n)});

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        NoticeBox(t('pkg.demo')),
        NoticeBox(t('pkg.free'),
            color: AppColors.mountainBlue, icon: Icons.favorite_border),
        for (final o in d.offers)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Card(
              child: SwitchListTile(
                key: Key('service_${o.id}'),
                value: selected.contains(o.id),
                onChanged: (on) => setState(() {
                  final next = {...selected};
                  if (on) {
                    next.add(o.id);
                  } else {
                    next.remove(o.id);
                  }
                  _edited = next;
                }),
                title: Text('${o.name.of(t.lang)}: ${som(o.priceSom)}'),
                subtitle: Text([
                  if (d.recommended.contains(o.id)) t('pkg.recommended'),
                  o.description.of(t.lang),
                ].join('\n')),
              ),
            ),
          ),
        const SizedBox(height: 8),
        AppCard(
          child: Column(children: [
            _Line(t('pkg.total'), som(totals.total), bold: true),
            const Divider(),
            _Line(t('pkg.commission'), som(totals.commission)),
            _Line(t('pkg.providers'), som(totals.providers)),
            if (totals.ownSales > 0)
              _Line(t('pkg.own'), som(totals.ownSales)),
          ]),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () => _save(selected, d.offers),
          icon: const Icon(Icons.save_outlined),
          label: Text(t('pkg.save')),
        ),
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value, {this.bold = false});
  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final style = bold
        ? Theme.of(context).textTheme.titleLarge
        : Theme.of(context).textTheme.bodyMedium;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(children: [
        Expanded(child: Text(label, style: style)),
        Text(value, style: style),
      ]),
    );
  }
}
