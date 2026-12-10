import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/ui.dart';
import '../../equipment/presentation/equipment_screen.dart';
import '../../localization/localization.dart';
import '../../packages/presentation/package_screen.dart';
import '../../routes/presentation/route_detail_screen.dart';
import '../application/risk_providers.dart';
import '../domain/risk_engine.dart';

class RiskScreen extends ConsumerWidget {
  const RiskScreen({super.key, required this.routeId});
  final String routeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('SafeRisk')),
      body: AsyncBody<RiskView>(
        value: ref.watch(riskProvider(routeId)),
        onRetry: () => ref.invalidate(riskProvider(routeId)),
        skeletonHeight: 240,
        builder: (view) => _Report(view, t),
      ),
    );
  }
}

class _Report extends StatelessWidget {
  const _Report(this.view, this.t);
  final RiskView view;
  final Tr t;

  @override
  Widget build(BuildContext context) {
    final a = view.assessment;
    final text = Theme.of(context).textTheme;
    final color = riskColor(a.level);
    final updated = a.weatherUpdatedAt;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        AppCard(
          child: Column(children: [
            Text(view.route.name.of(t.lang), style: text.titleLarge),
            const SizedBox(height: 14),
            SizedBox(
              width: 140,
              height: 140,
              child: Stack(fit: StackFit.expand, children: [
                CircularProgressIndicator(
                  value: a.score / 100,
                  strokeWidth: 12,
                  color: color,
                  backgroundColor: color.withValues(alpha: 0.15),
                ),
                Center(child: Text('${a.score}', style: text.displaySmall)),
              ]),
            ),
            const SizedBox(height: 14),
            Text(t('risk.${a.level.name}'),
                key: const Key('risk_level'), style: text.titleMedium),
            const SizedBox(height: 8),
            Text(t('risk.disclaimer'),
                textAlign: TextAlign.center, style: text.bodySmall),
            const SizedBox(height: 8),
            Text(
              updated == null
                  ? t('weather.none')
                  : t('weather.updated',
                      {'d': formatDateTime(updated.toLocal())}),
              style: text.bodySmall,
            ),
          ]),
        ),
        const SizedBox(height: 12),
        if (a.weatherStale) NoticeBox(t('weather.stale')),
        for (final w in a.criticalWarnings)
          NoticeBox(t.note(w),
              color: AppColors.emergency, icon: Icons.dangerous_outlined),
        SectionTitle(t('risk.factors')),
        for (final f in a.factors) ...[
          _FactorCard(f, t),
          const SizedBox(height: 10),
        ],
        SectionTitle(t('risk.recommendations')),
        for (final r in a.recommendations)
          NoticeBox(t.note(r),
              color: AppColors.mountainBlue, icon: Icons.check_circle_outline),
        if (a.missing.isNotEmpty) ...[
          SectionTitle(t('risk.missing')),
          AppCard(
            onTap: () =>
                openScreen(context, EquipmentScreen(routeId: view.route.id)),
            child: Text(a.missing.map((i) => t('gear.${i.id}')).join(', ')),
          ),
        ],
        if (view.alternatives.isNotEmpty) ...[
          SectionTitle(t('risk.alternatives')),
          for (final r in view.alternatives)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AppCard(
                onTap: () =>
                    openScreen(context, RouteDetailScreen(routeId: r.id)),
                child: Row(children: [
                  Expanded(child: Text(r.name.of(t.lang))),
                  const Icon(Icons.chevron_right),
                ]),
              ),
            ),
        ],
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: () =>
              openScreen(context, PackageScreen(routeId: view.route.id)),
          icon: const Icon(Icons.inventory_2_outlined),
          label: Text(t('pkg.title')),
        ),
      ],
    );
  }
}

class _FactorCard extends StatelessWidget {
  const _FactorCard(this.result, this.t);
  final FactorResult result;
  final Tr t;

  @override
  Widget build(BuildContext context) {
    final weight = (riskWeights[result.factor]! * 100).round();
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text('${t('factor.${result.factor.name}')} ($weight%)',
                style: Theme.of(context).textTheme.titleMedium),
          ),
          Text('${result.value.round()}/100'),
        ]),
        const SizedBox(height: 8),
        LinearProgressIndicator(
          value: result.value / 100,
          minHeight: 8,
          borderRadius: BorderRadius.circular(4),
          color: riskColor(RiskEngine.levelOf(result.value.round())),
        ),
        const SizedBox(height: 8),
        for (final n in result.notes) Text(t.note(n)),
      ]),
    );
  }
}
