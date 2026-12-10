import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/ui.dart';
import '../../localization/localization.dart';
import '../../routes/domain/mountain_route.dart';
import '../data/offline_map_service.dart';

class DownloadMapButton extends ConsumerStatefulWidget {
  const DownloadMapButton({super.key, required this.route});
  final MountainRoute route;

  @override
  ConsumerState<DownloadMapButton> createState() => _DownloadMapButtonState();
}

class _DownloadMapButtonState extends ConsumerState<DownloadMapButton> {
  double? _progress;

  Future<void> _download() async {
    final t = ref.read(trProvider);
    setState(() => _progress = 0);
    var ok = false;
    try {
      await ref.read(offlineMapServiceProvider).download(widget.route, (p) {
        if (mounted) setState(() => _progress = p);
      });
      ok = true;
    } catch (e) {
      debugPrint('Offline map download failed: $e');
    }
    if (!mounted) return;
    setState(() => _progress = null);
    ref.invalidate(downloadedMapsProvider);
    showMessage(context, t(ok ? 'map.ready' : 'map.failed'));
  }

  Future<void> _delete() async {
    final t = ref.read(trProvider);
    try {
      await ref.read(offlineMapServiceProvider).delete(widget.route.id);
      ref.invalidate(downloadedMapsProvider);
    } catch (e) {
      if (mounted) showMessage(context, t('common.error'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final saved = ref.watch(downloadedMapsProvider).valueOrNull ?? const <String>{};
    final progress = _progress;

    if (progress != null) {
      return AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t('map.downloading', {'n': '${(progress * 100).round()}'})),
          const SizedBox(height: 10),
          LinearProgressIndicator(value: progress == 0 ? null : progress),
        ]),
      );
    }
    if (saved.contains(widget.route.id)) {
      return AppCard(
        child: Row(children: [
          const Icon(Icons.offline_pin, color: AppColors.emerald),
          const SizedBox(width: 12),
          Expanded(child: Text(t('map.saved'))),
          IconButton(
              tooltip: t('common.delete'),
              onPressed: _delete,
              icon: const Icon(Icons.delete_outline)),
        ]),
      );
    }
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: _download,
        icon: const Icon(Icons.download),
        label: Text(t('map.download')),
      ),
    );
  }
}
