import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/connectivity_service.dart';
import '../../../core/native/native_bridge.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/ethno.dart';
import '../../../core/widgets/ui.dart';
import '../../emergency/presentation/sos_screen.dart';
import '../../localization/localization.dart';
import '../application/mesh_controller.dart';
import '../domain/mesh_message.dart';
import 'chat_screen.dart';

IconData statusIcon(DeliveryStatus s) => switch (s) {
      DeliveryStatus.queued => Icons.schedule,
      DeliveryStatus.sending => Icons.north_east,
      DeliveryStatus.peerReceived => Icons.done_all,
      DeliveryStatus.failed => Icons.error_outline,
      DeliveryStatus.received => Icons.call_received,
    };

Color statusColor(DeliveryStatus s) => switch (s) {
      DeliveryStatus.peerReceived => AppColors.emerald,
      DeliveryStatus.failed => AppColors.emergency,
      DeliveryStatus.queued || DeliveryStatus.sending => AppColors.warning,
      DeliveryStatus.received => AppColors.lilac,
    };

/// The SafeMesh switch with a one-line status, for other screens.
class MeshPanel extends ConsumerWidget {
  const MeshPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final mesh = ref.watch(meshProvider);
    final connected = mesh.connected.length;
    return AppCard(
      onTap: () => openScreen(context, const MeshScreen()),
      child: Row(children: [
        Icon(Icons.hub_outlined,
            color: connected > 0 ? AppColors.emerald : null),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('SafeMesh', style: Theme.of(context).textTheme.titleLarge),
            Text(mesh.mode == MeshMode.on
                ? (connected == 0
                    ? t('mesh.searching')
                    : t('mesh.connected', {'n': '$connected'}))
                : t('mesh.mode.${mesh.mode.name}')),
          ]),
        ),
        Switch(
          key: const Key('mesh_switch'),
          value: mesh.active,
          onChanged: (on) {
            final c = ref.read(meshProvider.notifier);
            on ? c.start() : c.stop();
          },
        ),
      ]),
    );
  }
}

/// SafeMesh Dashboard.
class MeshScreen extends ConsumerStatefulWidget {
  const MeshScreen({super.key});

  @override
  ConsumerState<MeshScreen> createState() => _MeshScreenState();
}

class _MeshScreenState extends ConsumerState<MeshScreen> {
  @override
  void initState() {
    super.initState();
    // Bluetooth may have changed while the screen was closed.
    Future.microtask(() => ref.read(meshProvider.notifier).checkDevice());
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final mesh = ref.watch(meshProvider);
    final online = ref.watch(onlineProvider).valueOrNull;
    final controller = ref.read(meshProvider.notifier);
    final peers = mesh.peers.values.toList()
      ..sort((a, b) => b.state.index.compareTo(a.state.index));

    final bt = mesh.bluetooth;
    return Scaffold(
      appBar: AppBar(title: const Text('SafeMesh')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
        children: [
          const HornBand(),
          const SizedBox(height: 14),
          OrnamentCard(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    Expanded(
                        child: BigText(t('mesh.mode.${mesh.mode.name}'),
                            size: 30)),
                    Switch(
                      key: const Key('mesh_switch'),
                      value: mesh.active,
                      onChanged: (on) =>
                          on ? controller.start() : controller.stop(),
                    ),
                  ]),
                  const SizedBox(height: 10),
                  _StatusRow(
                    Icons.bluetooth,
                    t('mesh.bluetooth'),
                    t(bt == null
                        ? 'mesh.unknown'
                        : bt
                            ? 'mesh.on'
                            : 'mesh.off_short'),
                    ok: bt ?? true,
                    action: bt == false
                        ? TextButton(
                            onPressed: () => ref
                                .read(nativeBridgeProvider)
                                .openBluetoothSettings(),
                            child: Text(t('mesh.turn_on')),
                          )
                        : null,
                  ),
                  _StatusRow(
                    Icons.public,
                    t('mesh.internet'),
                    t(online == null
                        ? 'net.checking'
                        : online
                            ? 'net.online'
                            : 'net.offline'),
                    ok: true,
                  ),
                  _StatusRow(Icons.smartphone, t('mesh.peers'),
                      '${mesh.connected.length}',
                      ok: mesh.connected.isNotEmpty),
                ]),
          ),
          if (mesh.error != null) ...[
            const SizedBox(height: 10),
            NoticeBox(t(mesh.error!)),
          ],
          SectionTitle(t('mesh.nearby')),
          if (!mesh.active)
            Text(t('mesh.turn_on_hint'))
          else if (peers.isEmpty)
            EmptyState(icon: Icons.radar, text: t('mesh.none'))
          else
            for (final p in peers) _PeerTile(p),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                key: const Key('open_chat'),
                onPressed: () => openScreen(context, const ChatScreen()),
                icon: const Icon(Icons.forum_outlined),
                label: Text(t('mesh.chat')),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                    backgroundColor: AppColors.emergency,
                    foregroundColor: Colors.white),
                onPressed: () => openScreen(context, const SosScreen()),
                icon: const Icon(Icons.sos),
                label: const Text('SOS'),
              ),
            ),
          ]),
          SectionTitle(t('mesh.how')),
          for (var i = 1; i <= 4; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AppCard(child: Text('$i. ${t('mesh.step$i')}')),
            ),
          Text(t('mesh.hint'), style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _StatusRow extends StatelessWidget {
  const _StatusRow(this.icon, this.label, this.value,
      {required this.ok, this.action});
  final IconData icon;
  final String label;
  final String value;
  final bool ok;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          Icon(icon, size: 22, color: ok ? null : AppColors.warning),
          const SizedBox(width: 12),
          Expanded(child: Text(label)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
          if (action != null) action!,
        ]),
      );
}

class _PeerTile extends ConsumerWidget {
  const _PeerTile(this.peer);
  final MeshPeer peer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final c = ref.read(meshProvider.notifier);
    final Widget action = switch (peer.state) {
      PeerState.found => FilledButton(
          key: Key('connect_${peer.id}'),
          style: FilledButton.styleFrom(minimumSize: const Size(48, 44)),
          onPressed: () => c.connect(peer.id),
          child: Text(t('mesh.connect')),
        ),
      PeerState.connecting || PeerState.confirming => const SizedBox.square(
          dimension: 28, child: CircularProgressIndicator(strokeWidth: 3)),
      PeerState.connected => OutlinedButton(
          style: OutlinedButton.styleFrom(minimumSize: const Size(48, 44)),
          onPressed: () => c.disconnect(peer.id),
          child: Text(t('mesh.disconnect')),
        ),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        child: Row(children: [
          Icon(Icons.smartphone,
              color: peer.state == PeerState.connected
                  ? AppColors.emerald
                  : null),
          const SizedBox(width: 12),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(peer.name.isEmpty ? t('mesh.phone') : peer.name,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(t('mesh.peer.${peer.state.name}')),
            ]),
          ),
          action,
        ]),
      ),
    );
  }
}

/// Both phones show this; both users must compare the code and accept.
Future<void> showConnectionRequest(
    BuildContext context, WidgetRef ref, ConnectionRequest r) async {
  final t = ref.read(trProvider);
  final yes = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialog) => AlertDialog(
      icon: const TundukMark(size: 44, color: AppColors.ochre),
      title: Text(t('mesh.request_title',
          {'x': r.name.isEmpty ? t('mesh.phone') : r.name})),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(t('mesh.request_text'), textAlign: TextAlign.center),
        const SizedBox(height: 16),
        BigText(r.code.isEmpty ? '----' : r.code.split('').join(' '),
            size: 52),
      ]),
      actions: [
        TextButton(
            key: const Key('mesh_reject'),
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(t('mesh.reject'))),
        FilledButton(
            key: const Key('mesh_accept'),
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(t('mesh.accept'))),
      ],
    ),
  );
  final c = ref.read(meshProvider.notifier);
  if (ref.read(meshProvider).request?.peerId != r.peerId) return;
  yes == true ? await c.accept() : await c.reject();
}
