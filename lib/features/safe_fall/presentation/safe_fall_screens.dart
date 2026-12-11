import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/native/native_bridge.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/ethno.dart';
import '../../../core/widgets/ui.dart';
import '../../localization/localization.dart';
import '../../mesh_network/data/mesh_repository.dart';
import '../../mesh_network/domain/mesh_message.dart';
import '../../mesh_network/presentation/mesh_panel.dart';
import '../../profile/data/profile_repository.dart';
import '../application/safe_fall_controller.dart';

/// Full red screen: 30 seconds to answer, then the SOS status. Kept plain on
/// purpose: it must be readable at a glance.
class FallAlertScreen extends ConsumerStatefulWidget {
  const FallAlertScreen({super.key});

  @override
  ConsumerState<FallAlertScreen> createState() => _FallAlertScreenState();
}

class _FallAlertScreenState extends ConsumerState<FallAlertScreen> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final s = ref.watch(safeFallProvider);
    final alert = s.alert;
    final fall = ref.read(safeFallProvider.notifier);
    ref.listen(safeFallProvider, (before, now) {
      if (now.alert == null && before?.alert != null && mounted) {
        Navigator.of(context).maybePop();
      }
    });
    if (alert == null) {
      return const Scaffold(backgroundColor: AppColors.emergency);
    }
    final left = alert.deadline.difference(DateTime.now());
    final seconds = left.isNegative ? 0 : (left.inMilliseconds / 1000).ceil();
    const white = TextStyle(color: Colors.white);

    return PopScope(
      canPop: s.sosStarted,
      child: Scaffold(
        backgroundColor: AppColors.emergency,
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
            children: [
              const HornBand(height: 14, color: Colors.white),
              const SizedBox(height: 16),
              if (alert.test)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    color: Colors.white,
                    child: Text(t('fall.test_badge'),
                        style: const TextStyle(
                            color: AppColors.emergency,
                            fontWeight: FontWeight.w800)),
                  ),
                ),
              const SizedBox(height: 8),
              BigText(t(s.sosStarted ? 'fall.sos_title' : 'fall.title'),
                  size: 40, color: Colors.white),
              const SizedBox(height: 8),
              Text(t(s.sosStarted ? 'fall.sos_text_screen' : 'fall.question'),
                  style: white.copyWith(fontSize: 18)),
              const SizedBox(height: 24),
              if (!s.sosStarted) ...[
                Center(
                  child: SizedBox.square(
                    dimension: 190,
                    child: Stack(alignment: Alignment.center, children: [
                      SizedBox.expand(
                        child: CircularProgressIndicator(
                          value: left.inMilliseconds /
                              fallCountdown.inMilliseconds,
                          strokeWidth: 12,
                          color: Colors.white,
                          backgroundColor: Colors.white24,
                        ),
                      ),
                      Text('$seconds',
                          key: const Key('fall_seconds'),
                          style: const TextStyle(
                              fontFamily: 'Display',
                              fontWeight: FontWeight.w700,
                              fontSize: 72,
                              color: Colors.white)),
                    ]),
                  ),
                ),
                const SizedBox(height: 28),
                FilledButton(
                  key: const Key('fall_ok'),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: AppColors.emergency,
                    minimumSize: const Size.fromHeight(72),
                    textStyle: const TextStyle(
                        fontSize: 22, fontWeight: FontWeight.w800),
                  ),
                  onPressed: () {
                    fall.cancel();
                    Navigator.of(context).maybePop();
                  },
                  child: Text(t('fall.ok')),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  key: const Key('fall_help'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white, width: 2),
                    minimumSize: const Size.fromHeight(56),
                  ),
                  onPressed: fall.sendSos,
                  child: Text(t('fall.help_now')),
                ),
                const SizedBox(height: 16),
                Text(t('fall.what_next'), style: white),
              ] else
                _SosStatus(s),
            ],
          ),
        ),
      ),
    );
  }
}

class _SosStatus extends ConsumerWidget {
  const _SosStatus(this.s);
  final SafeFallState s;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final fall = ref.read(safeFallProvider.notifier);
    final messages = ref.watch(meshMessagesProvider).valueOrNull ?? const [];
    final m = messages.where((x) => x.id == s.sosId).firstOrNull;
    final profile = ref.watch(profileProvider).valueOrNull;
    const white = TextStyle(color: Colors.white);

    Future<void> sms() async {
      final phone = profile?.contactPhone.trim() ?? '';
      final place = m != null && m.hasLocation
          ? 'https://maps.google.com/?q=${m.lat!.toStringAsFixed(5)},${m.lng!.toStringAsFixed(5)}'
          : t('mesh.no_coords');
      await ref
          .read(nativeBridgeProvider)
          .sms(phone, '${t('fall.sms')} $place');
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
            color: Colors.white, borderRadius: BorderRadius.circular(18)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t('fall.mesh_status'),
              style: const TextStyle(color: Colors.black54)),
          const SizedBox(height: 4),
          if (s.sosError)
            Text(t('fall.sos_failed'),
                style: const TextStyle(
                    color: AppColors.emergency, fontWeight: FontWeight.w800))
          else if (m == null)
            const LinearProgressIndicator()
          else
            Row(children: [
              Icon(statusIcon(m.status), color: statusColor(m.status)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(t('mesh.st.${statusName(m.status)}'),
                    key: const Key('fall_sos_status'),
                    style: const TextStyle(
                        color: Colors.black87,
                        fontSize: 18,
                        fontWeight: FontWeight.w800)),
              ),
            ]),
          if (m != null) ...[
            const SizedBox(height: 6),
            Text(
                m.hasLocation
                    ? '${m.lat!.toStringAsFixed(5)}, ${m.lng!.toStringAsFixed(5)} (±${(m.accuracyM ?? 0).round()} m)'
                    : t('mesh.no_coords'),
                style: const TextStyle(color: Colors.black87)),
          ],
          const SizedBox(height: 8),
          Text(t('mesh.not_rescuers'),
              style: const TextStyle(color: Colors.black87)),
        ]),
      ),
      const SizedBox(height: 16),
      FilledButton.icon(
        key: const Key('fall_call'),
        style: FilledButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: AppColors.emergency,
            minimumSize: const Size.fromHeight(64),
            textStyle:
                const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        onPressed: () => ref.read(nativeBridgeProvider).dial('112'),
        icon: const Icon(Icons.call),
        label: const Text('112'),
      ),
      const SizedBox(height: 10),
      if (profile?.hasEmergencyContact ?? false)
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: const BorderSide(color: Colors.white),
              minimumSize: const Size.fromHeight(52)),
          onPressed: sms,
          icon: const Icon(Icons.sms_outlined),
          label: Text(t('fall.sms_contact',
              {'x': profile!.contactName.trim().isEmpty ? profile.contactPhone : profile.contactName})),
        ),
      const SizedBox(height: 10),
      if (s.alarmOn)
        TextButton.icon(
          key: const Key('fall_stop_alarm'),
          style: TextButton.styleFrom(foregroundColor: Colors.white),
          onPressed: fall.stopAlarm,
          icon: const Icon(Icons.volume_off),
          label: Text(t('fall.stop_alarm')),
        ),
      TextButton(
        key: const Key('fall_close'),
        style: TextButton.styleFrom(foregroundColor: Colors.white),
        onPressed: () {
          fall.close();
          Navigator.of(context).maybePop();
        },
        child: Text(t('fall.close')),
      ),
      const SizedBox(height: 8),
      Text(t('fall.sms_note'), style: white.copyWith(fontSize: 13)),
    ]);
  }
}

/// The SafeFall card on the Safety screen.
class SafeFallPanel extends ConsumerWidget {
  const SafeFallPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final s = ref.watch(safeFallProvider);
    final status = s.sensorError
        ? t('fall.st_no_sensors')
        : !s.enabled
            ? t('fall.st_off')
            : s.monitoring
                ? t('fall.st_on')
                : t('fall.st_waiting');
    return OrnamentCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.personal_injury_outlined,
              color: AppColors.accent, size: 30),
          const SizedBox(width: 10),
          const Expanded(child: BigText('SafeFall', size: 28)),
          Switch(
            key: const Key('fall_switch'),
            value: s.enabled,
            onChanged: (v) => ref.read(safeFallProvider.notifier).setEnabled(v),
          ),
        ]),
        Text(status,
            key: const Key('fall_status'),
            style: TextStyle(
                fontWeight: FontWeight.w700,
                color: s.monitoring
                    ? AppColors.emerald
                    : s.sensorError
                        ? AppColors.emergency
                        : null)),
        const SizedBox(height: 6),
        Text(t('fall.how')),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          key: const Key('fall_test'),
          onPressed: () => ref.read(safeFallProvider.notifier).simulate(),
          icon: const Icon(Icons.science_outlined),
          label: Text(t('fall.test')),
        ),
        const SizedBox(height: 4),
        Text(t('fall.limits'), style: Theme.of(context).textTheme.bodySmall),
      ]),
    );
  }
}
