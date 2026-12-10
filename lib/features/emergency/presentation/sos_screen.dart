import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/location/location_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/ui.dart';
import '../../localization/localization.dart';
import '../../profile/data/profile_repository.dart';
import '../data/sos_repository.dart';

/// Phase 1: TEST MODE. A message is stored on this phone and goes nowhere.
/// The screen must never suggest that rescuers have been notified.
class SosScreen extends ConsumerStatefulWidget {
  const SosScreen({super.key});

  @override
  ConsumerState<SosScreen> createState() => _SosScreenState();
}

class _SosScreenState extends ConsumerState<SosScreen> {
  static const _types = ['injury', 'lost', 'weather', 'illness', 'other'];
  String _type = _types.first;
  bool _saving = false;

  Future<void> _create() async {
    final t = ref.read(trProvider);
    setState(() => _saving = true);
    var ok = true;
    try {
      // A message without coordinates is still better than none.
      final fix = ref.read(locationProvider).valueOrNull;
      await ref.read(sosRepositoryProvider).createTest(_type, fix);
      ref.invalidate(sosMessagesProvider);
    } catch (e) {
      debugPrint('SOS message was not saved: $e');
      ok = false;
    }
    if (!mounted) return;
    setState(() => _saving = false);
    showMessage(context, t(ok ? 'sos.saved' : 'common.error'));
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final location = ref.watch(locationProvider);
    final fix = location.valueOrNull;
    final error = location.error;
    final profile = ref.watch(profileProvider).valueOrNull;
    final messages =
        ref.watch(sosMessagesProvider).valueOrNull ?? const <SosMessage>[];
    final text = Theme.of(context).textTheme;

    final String status;
    if (location.isLoading) {
      status = t('loc.searching');
    } else if (error is LocationException) {
      status = t('loc.${error.problem.name}');
    } else if (fix == null) {
      status = t('loc.unknown');
    } else {
      status = fix.coordinates;
    }

    return Scaffold(
      appBar: AppBar(title: Text(t('sos.test_title'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          NoticeBox(t('sos.test_mode'),
              color: AppColors.emergency, icon: Icons.science_outlined),
          NoticeBox(t('sos.real_help'),
              color: AppColors.emergency, icon: Icons.call),
          const SizedBox(height: 8),
          AppCard(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t('sos.position'), style: text.titleMedium),
              const SizedBox(height: 6),
              SelectableText(status, style: text.titleLarge),
              if (fix != null)
                Text(t('sos.accuracy', {
                  'm': '${fix.accuracyM.round()}',
                  'd': formatDateTime(fix.time.toLocal()),
                })),
              const SizedBox(height: 8),
              Wrap(spacing: 8, children: [
                TextButton.icon(
                  onPressed: location.isLoading
                      ? null
                      : () => ref.read(locationProvider.notifier).refresh(),
                  icon: const Icon(Icons.my_location),
                  label: Text(t('loc.update')),
                ),
                TextButton.icon(
                  onPressed: fix == null
                      ? null
                      : () async {
                          await Clipboard.setData(
                              ClipboardData(text: fix.coordinates));
                          if (context.mounted) {
                            showMessage(context, t('sos.copied'));
                          }
                        },
                  icon: const Icon(Icons.copy),
                  label: Text(t('sos.copy')),
                ),
              ]),
            ]),
          ),
          const SizedBox(height: 12),
          if (profile != null && profile.hasEmergencyContact)
            AppCard(
              child: Text(t('sos.contact',
                  {'n': profile.contactName, 'p': profile.contactPhone})),
            )
          else
            NoticeBox(t('rec.contact')),
          SectionTitle(t('sos.type')),
          Wrap(spacing: 8, children: [
            for (final type in _types)
              ChoiceChip(
                label: Text(t('sos.$type')),
                selected: _type == type,
                onSelected: (_) => setState(() => _type = type),
              ),
          ]),
          const SizedBox(height: 20),
          Center(
            child: SizedBox(
              width: 190,
              height: 190,
              child: FilledButton(
                key: const Key('sos_button'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.emergency,
                  foregroundColor: Colors.white,
                  shape: const CircleBorder(),
                ),
                onPressed: _saving ? null : _create,
                child: Text(t('sos.button'), textAlign: TextAlign.center),
              ),
            ),
          ),
          if (messages.isNotEmpty) ...[
            SectionTitle(t('sos.history')),
            for (final m in messages)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: AppCard(
                  child: Text(
                      '${formatDateTime(m.time)}  ·  ${t('sos.${m.type}')}\n${t('sos.status.${m.status}')}'),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
