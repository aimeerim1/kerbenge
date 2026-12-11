import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/ethno.dart';
import '../../../core/widgets/ui.dart';
import '../../localization/localization.dart';
import '../domain/mesh_message.dart';
import 'chat_screen.dart';

/// Full-screen alert when an SOS arrives from another phone.
class IncomingSosScreen extends ConsumerWidget {
  const IncomingSosScreen({super.key, required this.message});
  final MeshMessage message;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final m = message;
    final coords = m.coordinates;
    const white = Colors.white;
    return Scaffold(
      backgroundColor: const Color(0xFFB3261E),
      body: SafeArea(
        child: Column(children: [
          const HornBand(color: Color(0xCCFFE2B8)),
          Expanded(
            child: ListView(padding: const EdgeInsets.all(24), children: [
              const Icon(Icons.sos, color: white, size: 64),
              const SizedBox(height: 8),
              BigText(t('mesh.incoming'), size: 52, color: white),
              if (m.isTest)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(t('mesh.test_note'),
                      style: const TextStyle(color: white)),
                ),
              const SizedBox(height: 20),
              _Line(t('mesh.from'),
                  m.senderName.isEmpty ? t('mesh.phone') : m.senderName),
              if (m.text.isNotEmpty) _Line(t('mesh.what'), m.text),
              _Line(t('mesh.time'), formatDateTime(m.time)),
              _Line(
                t('sos.position'),
                coords == null
                    ? t('mesh.no_coords')
                    : m.accuracyM == null
                        ? coords
                        : '$coords  ±${m.accuracyM!.round()} м',
              ),
              if (m.hops > 1)
                _Line(t('mesh.via'), t('mesh.hops', {'n': '${m.hops}'})),
              const SizedBox(height: 12),
              Text(t('mesh.not_rescuers'),
                  style: const TextStyle(color: white, fontSize: 14)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
            child: Column(children: [
              if (coords != null)
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                      backgroundColor: white,
                      foregroundColor: const Color(0xFFB3261E),
                      minimumSize: const Size.fromHeight(56)),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: coords));
                    if (context.mounted) showMessage(context, t('sos.copied'));
                  },
                  icon: const Icon(Icons.copy),
                  label: Text(t('sos.copy')),
                ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                    foregroundColor: white,
                    side: const BorderSide(color: white),
                    minimumSize: const Size.fromHeight(56)),
                onPressed: () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute<void>(
                        builder: (_) => const ChatScreen())),
                icon: const Icon(Icons.forum_outlined),
                label: Text(t('mesh.reply')),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(t('common.close'),
                    style: const TextStyle(color: white)),
              ),
            ]),
          ),
          const HornBand(color: Color(0xCCFFE2B8)),
        ]),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label,
              style: const TextStyle(color: AppColors.peach, fontSize: 13)),
          SelectableText(value,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 19,
                  fontWeight: FontWeight.w700)),
        ]),
      );
}
