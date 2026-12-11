import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/ethno.dart';
import '../../../core/widgets/ui.dart';
import '../../localization/localization.dart';
import '../application/mesh_controller.dart';
import '../data/mesh_repository.dart';
import '../domain/mesh_message.dart';
import 'mesh_panel.dart';

/// Offline chat with the connected phones.
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _text = TextEditingController();
  bool _locating = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _text.text;
    if (text.trim().isEmpty) return;
    _text.clear();
    try {
      await ref.read(meshProvider.notifier).sendText(text);
    } catch (_) {
      if (mounted) showMessage(context, ref.read(trProvider)('common.error'));
    }
  }

  Future<void> _sendLocation() async {
    final t = ref.read(trProvider);
    setState(() => _locating = true);
    var ok = false;
    try {
      ok = await ref.read(meshProvider.notifier).sendLocation();
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    setState(() => _locating = false);
    if (!ok) showMessage(context, t('loc.noSignal'));
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final mesh = ref.watch(meshProvider);
    final peers = mesh.connected;
    final messages =
        ref.watch(meshMessagesProvider).valueOrNull ?? const <MeshMessage>[];

    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t('mesh.chat')),
          Text(
            peers.isEmpty
                ? t('mesh.no_link')
                : peers.map((p) => p.name).join(', '),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ]),
      ),
      body: Column(children: [
        const HornBand(height: 14),
        if (peers.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: NoticeBox(t('mesh.queued_note')),
          ),
        Expanded(
          child: messages.isEmpty
              ? EmptyState(icon: Icons.forum_outlined, text: t('mesh.empty'))
              : ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  itemCount: messages.length,
                  itemBuilder: (_, i) =>
                      _Bubble(messages[messages.length - 1 - i]),
                ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
            child: Row(children: [
              IconButton.filledTonal(
                key: const Key('send_location'),
                tooltip: t('mesh.send_location'),
                onPressed: _locating ? null : _sendLocation,
                icon: _locating
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.my_location),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  key: const Key('chat_input'),
                  controller: _text,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: maxTextLength,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(),
                  decoration: InputDecoration(
                    hintText: t('mesh.type_here'),
                    counterText: '',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                key: const Key('send_text'),
                tooltip: t('mesh.send'),
                onPressed: _send,
                icon: const Icon(Icons.send),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _Bubble extends ConsumerWidget {
  const _Bubble(this.m);
  final MeshMessage m;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final scheme = Theme.of(context).colorScheme;
    final sos = m.type == MeshType.sos;
    final Color bg = sos
        ? AppColors.emergency
        : m.incoming
            ? scheme.surfaceContainerHighest
            : scheme.secondaryContainer;
    final Color fg = sos ? Colors.white : scheme.onSurface;
    final coords = m.coordinates;

    return Align(
      alignment: m.incoming ? Alignment.centerLeft : Alignment.centerRight,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 300),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(20),
            topRight: const Radius.circular(20),
            bottomLeft: Radius.circular(m.incoming ? 4 : 20),
            bottomRight: Radius.circular(m.incoming ? 20 : 4),
          ),
        ),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: fg),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (m.incoming)
              Text(m.senderName.isEmpty ? t('mesh.phone') : m.senderName,
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 13)),
            if (sos)
              Text(t(m.isTest ? 'mesh.sos_test' : 'mesh.sos'),
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 16)),
            if (m.type == MeshType.location)
              Text(t('mesh.my_location'),
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            if (m.text.isNotEmpty) Text(m.text),
            if (coords != null)
              InkWell(
                onTap: () async {
                  await Clipboard.setData(ClipboardData(text: coords));
                  if (context.mounted) showMessage(context, t('sos.copied'));
                },
                child: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.place_outlined, size: 16, color: fg),
                    const SizedBox(width: 4),
                    Text(coords,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    if (m.accuracyM != null)
                      Text('  ±${m.accuracyM!.round()} м',
                          style: const TextStyle(fontSize: 12)),
                  ]),
                ),
              )
            else if (sos)
              Text(t('mesh.no_coords'), style: const TextStyle(fontSize: 13)),
            const SizedBox(height: 4),
            Row(mainAxisSize: MainAxisSize.min, children: [
              Text(formatTime(m.time),
                  style: TextStyle(fontSize: 12, color: fg.withValues(alpha: 0.8))),
              if (!m.incoming) ...[
                const SizedBox(width: 6),
                Icon(statusIcon(m.status),
                    size: 15, color: sos ? Colors.white : statusColor(m.status)),
                const SizedBox(width: 3),
                Text(t('mesh.st.${statusName(m.status)}'),
                    style: TextStyle(
                        fontSize: 12, color: fg.withValues(alpha: 0.85))),
              ],
            ]),
          ]),
        ),
      ),
    );
  }
}
