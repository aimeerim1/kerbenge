import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/ethno.dart';
import '../../../core/widgets/ui.dart';
import '../../home/presentation/today_hero.dart';
import '../../localization/localization.dart';
import '../../routes/data/route_repository.dart';
import '../application/assistant_controller.dart';
import '../domain/offline_guide.dart';

class AssistantScreen extends ConsumerStatefulWidget {
  const AssistantScreen({super.key, this.routeId});

  /// The route to ask about; the Today route when not given.
  final String? routeId;

  @override
  ConsumerState<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends ConsumerState<AssistantScreen> {
  final _input = TextEditingController();

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      final notifier = ref.read(assistantRouteProvider.notifier);
      notifier.state =
          widget.routeId ?? notifier.state ?? ref.read(todayRouteProvider);
    });
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _send([String? text]) async {
    final q = text ?? _input.text;
    if (q.trim().isEmpty) return;
    _input.clear();
    await ref.read(assistantProvider.notifier).ask(q);
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final s = ref.watch(assistantProvider);
    final routes = ref.watch(routesProvider).valueOrNull ?? const [];
    final routeId = ref.watch(assistantRouteProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(t('ai.title')),
        actions: [
          if (s.entries.isNotEmpty)
            IconButton(
              tooltip: t('ai.clear'),
              onPressed: () => ref.read(assistantProvider.notifier).clear(),
              icon: const Icon(Icons.delete_sweep_outlined),
            ),
        ],
      ),
      body: Column(children: [
        const HornBand(height: 14),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
          child: Row(children: [
            const Icon(Icons.terrain, color: AppColors.ochre),
            const SizedBox(width: 8),
            Expanded(
              child: DropdownButton<String?>(
                key: const Key('ai_route'),
                isExpanded: true,
                value: routes.any((r) => r.id == routeId) ? routeId : null,
                hint: Text(t('ai.no_route')),
                items: [
                  DropdownMenuItem(value: null, child: Text(t('ai.no_route'))),
                  for (final r in routes)
                    DropdownMenuItem(value: r.id, child: Text(r.name.of(t.lang))),
                ],
                onChanged: (v) =>
                    ref.read(assistantRouteProvider.notifier).state = v,
              ),
            ),
          ]),
        ),
        Expanded(
          child: ListView(
            key: const Key('ai_list'),
            reverse: true,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            children: [
              if (s.busy)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Align(
                      alignment: Alignment.centerLeft,
                      child: SizedBox.square(
                          dimension: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.5))),
                ),
              for (final e in s.entries.reversed) _Bubble(e),
              if (s.entries.isEmpty) ...[
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final k in const ['q_risk', 'q_gear', 'q_weather', 'q_altitude', 'q_river', 'q_lost'])
                    ActionChip(
                      key: Key('ai_$k'),
                      label: Text(t('ai.$k')),
                      onPressed: () => _send(t('ai.$k')),
                    ),
                ]),
                const SizedBox(height: 12),
                Text(t('ai.intro', {'n': '${guideTopics.length}'})),
                const SizedBox(height: 8),
                NoticeBox(t('ai.disclaimer'),
                    color: AppColors.lilac, icon: Icons.info_outline),
              ],
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
            child: Row(children: [
              Expanded(
                child: TextField(
                  key: const Key('ai_input'),
                  controller: _input,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: 1000,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(),
                  decoration: InputDecoration(
                      hintText: t('ai.hint'), counterText: ''),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                key: const Key('ai_send'),
                onPressed: s.busy ? null : _send,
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
  const _Bubble(this.e);
  final ChatEntry e;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final scheme = Theme.of(context).colorScheme;
    return Align(
      alignment: e.fromUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 5),
        padding: const EdgeInsets.all(12),
        constraints:
            BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.86),
        decoration: BoxDecoration(
          color: e.fromUser
              ? AppColors.accent.withValues(alpha: 0.18)
              : scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
          border: e.source == AnswerSource.offline
              ? Border.all(color: AppColors.ochre.withValues(alpha: 0.7))
              : null,
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (!e.fromUser)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                t(e.source == AnswerSource.offline ? 'ai.offline_label' : 'ai.online_label'),
                style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ochre),
              ),
            ),
          SelectableText(e.text),
        ]),
      ),
    );
  }
}
