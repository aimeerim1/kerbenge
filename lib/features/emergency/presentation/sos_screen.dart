import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/location/location_service.dart';
import '../../../core/native/native_bridge.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/ui.dart';
import '../../localization/localization.dart';
import '../../mesh_network/application/mesh_controller.dart';
import '../../mesh_network/data/mesh_repository.dart';
import '../../mesh_network/domain/mesh_message.dart';
import '../../mesh_network/presentation/mesh_panel.dart';
import '../../profile/data/profile_repository.dart';

/// The SOS message is a TEST that goes to nearby phones only (SafeMesh). The call and SMS
/// buttons open the phone's own apps. The screen must never suggest that
/// rescuers have been notified.
class SosScreen extends ConsumerStatefulWidget {
  const SosScreen({super.key});

  @override
  ConsumerState<SosScreen> createState() => _SosScreenState();
}

class _SosScreenState extends ConsumerState<SosScreen> {
  static const _types = ['injury', 'lost', 'weather', 'illness', 'other'];
  String _type = _types.first;
  bool _saving = false;

  final _description = TextEditingController();

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final t = ref.read(trProvider);
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        icon: const Icon(Icons.sos, color: AppColors.emergency, size: 40),
        title: Text(t('sos.confirm_title')),
        content: Text(t('sos.confirm_text')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: Text(t('common.cancel'))),
          FilledButton(
              key: const Key('sos_confirm'),
              style: FilledButton.styleFrom(
                  backgroundColor: AppColors.emergency,
                  foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(t('sos.send'))),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() => _saving = true);
    var key = 'sos.saved';
    try {
      final description = [
        t('sos.$_type'),
        if (_description.text.trim().isNotEmpty) _description.text.trim(),
      ].join('. ');
      await ref.read(meshProvider.notifier).sendSos(description);
      if (ref.read(meshProvider).connected.isNotEmpty) key = 'sos.passed';
    } catch (e) {
      debugPrint('SOS message failed: $e');
      key = 'common.error';
    }
    if (!mounted) return;
    setState(() => _saving = false);
    showMessage(context, t(key));
  }

  Future<void> _open(Future<bool> Function(NativeBridge) action) async {
    final t = ref.read(trProvider);
    final ok = await action(ref.read(nativeBridgeProvider));
    if (!ok && mounted) showMessage(context, t('sos.no_app'));
  }

  Future<void> _dialRescue() async {
    final t = ref.read(trProvider);
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('112'),
        content: Text(t('sos.dial_confirm')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: Text(t('common.cancel'))),
          TextButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(t('sos.open_dialer'))),
        ],
      ),
    );
    if (yes == true) await _open((n) => n.dial('112'));
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final location = ref.watch(locationProvider);
    final fix = location.valueOrNull;
    final error = location.error;
    final profile = ref.watch(profileProvider).valueOrNull;
    final messages = [
      for (final m in ref.watch(meshMessagesProvider).valueOrNull ??
          const <MeshMessage>[])
        if (m.type == MeshType.sos) m,
    ].reversed.toList();
    final MeshMessage? lastOut = messages
        .where((m) => !m.incoming)
        .fold<MeshMessage?>(null, (a, b) => a ?? b);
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
          NoticeBox(t('sos.real_help'),
              color: AppColors.emergency, icon: Icons.call),
          OutlinedButton.icon(
            onPressed: _dialRescue,
            icon: const Icon(Icons.call),
            label: Text(t('sos.dial')),
          ),
          const SizedBox(height: 14),
          AppCard(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t('sos.position')),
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
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t('sos.contact', {
                      'n': profile.contactName,
                      'p': profile.contactPhone,
                    })),
                    Wrap(spacing: 8, children: [
                      TextButton.icon(
                        onPressed: () =>
                            _open((n) => n.dial(profile.contactPhone)),
                        icon: const Icon(Icons.call),
                        label: Text(t('sos.call')),
                      ),
                      TextButton.icon(
                        onPressed: () => _open((n) => n.sms(
                            profile.contactPhone,
                            t('sos.sms', {
                              'w': t('sos.$_type'),
                              'c': fix == null
                                  ? t('loc.unknown')
                                  : '${fix.coordinates} https://maps.google.com/?q=${fix.lat.toStringAsFixed(5)},${fix.lng.toStringAsFixed(5)}',
                            }))),
                        icon: const Icon(Icons.sms_outlined),
                        label: Text(t('sos.sms_button')),
                      ),
                    ]),
                  ]),
            )
          else
            NoticeBox(t('rec.contact')),
          SectionTitle(t('sos.type'), ornament: false),
          Wrap(spacing: 8, children: [
            for (final type in _types)
              ChoiceChip(
                label: Text(t('sos.$type')),
                selected: _type == type,
                onSelected: (_) => setState(() => _type = type),
              ),
          ]),
          const SizedBox(height: 12),
          TextField(
            key: const Key('sos_description'),
            controller: _description,
            maxLines: 3,
            maxLength: 300,
            decoration: InputDecoration(labelText: t('sos.description')),
          ),
          SectionTitle(t('sos.mesh'), ornament: false),
          NoticeBox(t('sos.test_mode'),
              color: AppColors.warning, icon: Icons.science_outlined),
          const MeshPanel(),
          if (lastOut != null) ...[
            const SizedBox(height: 10),
            AppCard(
              child: Row(children: [
                Icon(statusIcon(lastOut.status),
                    color: statusColor(lastOut.status)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(t('sos.last_status'),
                            style: Theme.of(context).textTheme.bodySmall),
                        Text(t('mesh.st.${statusName(lastOut.status)}'),
                            style:
                                const TextStyle(fontWeight: FontWeight.w700)),
                      ]),
                ),
              ]),
            ),
          ],
          const SizedBox(height: 24),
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
            SectionTitle(t('sos.history'), ornament: false),
            for (final m in messages)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: AppCard(
                  child: Text([
                    '${formatDateTime(m.time)}  ·  ${t(m.incoming ? 'mesh.from_other' : 'mesh.from_me')}',
                    if (m.text.isNotEmpty) m.text,
                    m.coordinates ?? t('mesh.no_coords'),
                    t('mesh.st.${statusName(m.status)}'),
                  ].join('\n')),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
