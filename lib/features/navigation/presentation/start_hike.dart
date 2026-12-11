import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/location/location_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/ui.dart';
import '../../localization/localization.dart';
import '../../risk_assessment/application/risk_providers.dart';
import '../../risk_assessment/domain/risk_engine.dart';
import '../../routes/domain/mountain_route.dart';
import '../data/trip_controller.dart';
import 'hike_screen.dart';

/// Starts recording a hike on [route] and opens the hike screen. With many
/// risk factors the tourist must confirm first.
Future<void> startHike(
    BuildContext context, WidgetRef ref, MountainRoute route) async {
  final t = ref.read(trProvider);
  if (route.notice?.closed ?? false) {
    showMessage(context, t('risk.closed'));
    return;
  }
  RiskAssessment? risk;
  try {
    risk = (await ref.read(riskProvider(route.id).future)).assessment;
  } catch (_) {
    risk = null; // The hike can still be recorded.
  }
  if (!context.mounted) return;
  if (risk != null && risk.level.index >= RiskLevel.high.index) {
    final warnings = risk.criticalWarnings;
    final level = risk.level;
    final go = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        icon: const Icon(Icons.warning_amber_rounded,
            color: AppColors.emergency),
        title: Text(t('risk.${level.name}')),
        content: Text(warnings.isEmpty
            ? t('route.confirm_start')
            : warnings.map(t.note).join('\n\n')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(t('route.start_anyway'))),
          FilledButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: Text(t('common.cancel'))),
        ],
      ),
    );
    if (go != true) return;
  }
  try {
    if (ref.read(tripProvider).valueOrNull == null) {
      await ref.read(tripProvider.notifier).start(route.id);
    } else if (context.mounted) {
      showMessage(context, t('hike.already'));
    }
    if (context.mounted) await openScreen(context, const HikeScreen());
  } on LocationException catch (e) {
    if (context.mounted) showMessage(context, t('loc.${e.problem.name}'));
  } catch (e) {
    debugPrint('The hike did not start: $e');
    if (context.mounted) showMessage(context, t('common.error'));
  }
}
