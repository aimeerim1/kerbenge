import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/native/native_bridge.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/geo.dart';
import '../../../core/widgets/ethno.dart';
import '../../../core/widgets/ui.dart';
import '../../community/presentation/crowd_screen.dart' show showServerDialog;
import '../../localization/localization.dart';
import '../../mesh_network/domain/mesh_message.dart' show uuidV4;
import '../../profile/data/profile_repository.dart';
import '../../profile/presentation/climber_card.dart';
import '../../risk_assessment/application/risk_providers.dart';
import '../../routes/data/route_repository.dart';
import '../../routes/domain/mountain_route.dart';
import '../../safe_return/domain/safe_return.dart';
import '../application/together_providers.dart';
import '../data/together_api.dart';
import '../domain/group_trip.dart';

String togetherError(Tr t, Object e) {
  if (e is TogetherException) {
    final base = t('tg.err.${e.error.name}');
    return e.detail.isEmpty || e.error != TogetherError.rejected
        ? base
        : '$base (${e.detail})';
  }
  return t('common.error');
}

String _routeName(WidgetRef ref, String id) {
  final t = ref.watch(trProvider);
  final routes = ref.watch(routesProvider).valueOrNull ?? const [];
  return routes.where((r) => r.id == id).firstOrNull?.name.of(t.lang) ?? id;
}

/// The list of groups: mine first, then upcoming ones.
class TogetherScreen extends ConsumerWidget {
  const TogetherScreen({super.key, this.routeId});
  final String? routeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final value = ref.watch(groupTripsProvider(routeId));
    return Scaffold(
      appBar: AppBar(
        title: Text(routeId == null
            ? t('tg.title')
            : '${t('tg.title')}: ${_routeName(ref, routeId!)}'),
        actions: [
          IconButton(
            tooltip: t('hz.server'),
            icon: const Icon(Icons.dns_outlined),
            onPressed: () async {
              await showServerDialog(context, ref);
              ref.invalidate(groupTripsProvider);
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('tg_create'),
        onPressed: () =>
            openScreen(context, CreateTripScreen(routeId: routeId)),
        icon: const Icon(Icons.group_add_outlined),
        label: Text(t('tg.create')),
      ),
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(groupTripsProvider(routeId)),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
          children: [
            const HornBand(height: 16),
            const SizedBox(height: 8),
            Text(t('tg.intro')),
            const SizedBox(height: 8),
            NoticeBox(t('tg.not_guide'),
                color: AppColors.lilac, icon: Icons.info_outline),
            ...value.when(
              loading: () => [
                const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator())),
              ],
              error: (e, _) => [
                const SizedBox(height: 12),
                NoticeBox(togetherError(t, e),
                    color: AppColors.warning, icon: Icons.cloud_off),
                TextButton(
                    onPressed: () => ref.invalidate(groupTripsProvider(routeId)),
                    child: Text(t('common.retry'))),
              ],
              data: (list) {
                final mine = [
                  for (final g in list.trips)
                    if (g.myStatus == MemberStatus.approved ||
                        g.myStatus == MemberStatus.requested)
                      g,
                ];
                final others = [
                  for (final g in list.trips)
                    if (!mine.contains(g) && g.open) g,
                ];
                return [
                  if (list.cachedAt != null)
                    NoticeBox(
                        t('tg.cached', {'t': formatDateTime(list.cachedAt!)}),
                        color: AppColors.warning,
                        icon: Icons.cloud_off),
                  if (mine.isNotEmpty) ...[
                    SectionTitle(t('tg.mine')),
                    for (final g in mine) _TripTile(g),
                  ],
                  SectionTitle(t('tg.upcoming')),
                  if (others.isEmpty)
                    EmptyState(
                        icon: Icons.groups_outlined, text: t('tg.empty')),
                  for (final g in others) _TripTile(g),
                ];
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _TripTile extends ConsumerWidget {
  const _TripTile(this.g);
  final GroupTrip g;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    return Card(
      key: Key('tg_trip_${g.id}'),
      child: InkWell(
        onTap: () => openScreen(context, TripDetailScreen(tripId: g.id)),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                  width: 72,
                  height: 72,
                  child: MountainArt(seed: g.routeId, height: 72)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_routeName(ref, g.routeId),
                    style: Theme.of(context).textTheme.titleMedium),
                Text('${formatDateTime(g.startAt)} · ${g.meetPoint}',
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 4, children: [
                  _Chip(t('tg.places', {'n': '${g.going}', 'k': '${g.maxPeople}'}),
                      g.full ? AppColors.warning : AppColors.emerald),
                  _Chip(t('tg.pace.${g.pace}'), AppColors.lilac),
                  _Chip(t('exp.${g.minExperience}'), AppColors.ochre),
                  if (g.womenOnly) _Chip(t('tg.women'), AppColors.accent),
                  if (g.myStatus != null)
                    _Chip(t('tg.st.${memberStatusCode(g.myStatus!)}'),
                        AppColors.accent),
                  if (g.isOwner && g.requests > 0)
                    _Chip(t('tg.requests', {'n': '${g.requests}'}),
                        AppColors.emergency),
                  if (!g.open) _Chip(t('tg.cancelled'), AppColors.emergency),
                ]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.text, this.color);
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.6)),
        ),
        child: Text(text,
            style: TextStyle(
                color: color, fontSize: 12, fontWeight: FontWeight.w700)),
      );
}

/// "Groups on this route", for the route page.
class RouteGroupsCard extends ConsumerWidget {
  const RouteGroupsCard({super.key, required this.routeId});
  final String routeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final value = ref.watch(groupTripsProvider(routeId));
    final count = value.valueOrNull?.trips.where((g) => g.open).length;
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.groups_outlined, color: AppColors.accent),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value.hasError
                  ? togetherError(t, value.error!)
                  : count == null
                      ? t('tg.loading')
                      : count == 0
                          ? t('tg.route_none')
                          : t('tg.route_count', {'n': '$count'}),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ]),
        const SizedBox(height: 8),
        Wrap(spacing: 8, children: [
          OutlinedButton(
            key: const Key('tg_route_open'),
            onPressed: () =>
                openScreen(context, TogetherScreen(routeId: routeId)),
            child: Text(t('tg.see')),
          ),
          FilledButton.tonal(
            onPressed: () =>
                openScreen(context, CreateTripScreen(routeId: routeId)),
            child: Text(t('tg.create')),
          ),
        ]),
      ]),
    );
  }
}

class CreateTripScreen extends ConsumerStatefulWidget {
  const CreateTripScreen({super.key, this.routeId});
  final String? routeId;

  @override
  ConsumerState<CreateTripScreen> createState() => _CreateTripScreenState();
}

class _CreateTripScreenState extends ConsumerState<CreateTripScreen> {
  String? _routeId;
  late DateTime _start;
  final _meet = TextEditingController();
  final _note = TextEditingController();
  final _phone = TextEditingController();
  String _pace = 'medium';
  String _minExp = 'beginner';
  int _max = 6;
  bool _women = false;
  bool _busy = false;
  final _id = uuidV4();

  @override
  void initState() {
    super.initState();
    _routeId = widget.routeId;
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    _start = DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 7);
    Future.microtask(() async {
      final phone = await ref.read(myTogetherPhoneProvider.future);
      if (mounted && _phone.text.isEmpty) _phone.text = phone;
    });
  }

  @override
  void dispose() {
    _meet.dispose();
    _note.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _start,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 120)),
    );
    if (d != null) {
      setState(() => _start = DateTime(d.year, d.month, d.day, _start.hour, _start.minute));
    }
  }

  Future<void> _pickTime() async {
    final tm = await showTimePicker(
        context: context, initialTime: TimeOfDay.fromDateTime(_start));
    if (tm != null) {
      setState(() => _start =
          DateTime(_start.year, _start.month, _start.day, tm.hour, tm.minute));
    }
  }

  DayPlan? _plan(MountainRoute? r) {
    if (r == null || r.days > 1) return null;
    final sun = sunTimes(r.start.lat, r.start.lng, _start);
    return sun == null ? null : DayPlan(r, _start, sun.sunset);
  }

  Future<void> _create(MountainRoute? route) async {
    final t = ref.read(trProvider);
    final profile = ref.read(profileProvider).valueOrNull;
    final name = profile?.name.trim() ?? '';
    if (route == null) { showMessage(context, t('tg.need_route')); return; }
    if (name.isEmpty) { showMessage(context, t('tg.need_name')); return; }
    if (_meet.text.trim().length < 3) {
      { showMessage(context, t('tg.need_meet')); return; }
    }
    if (!phonePattern.hasMatch(_phone.text.trim())) {
      { showMessage(context, t('tg.need_phone')); return; }
    }
    if (_start.isBefore(DateTime.now())) {
      { showMessage(context, t('tg.past')); return; }
    }
    final stats = ref.read(climberStatsProvider).valueOrNull;
    setState(() => _busy = true);
    try {
      final g = await ref.read(togetherActionsProvider).create(NewTrip(
            id: _id,
            routeId: route.id,
            startAt: _start,
            turnAt: _plan(route)?.turn,
            meetPoint: _meet.text,
            pace: _pace,
            minExperience: _minExp,
            maxPeople: _max,
            womenOnly: _women,
            note: _note.text,
            name: name,
            experience: profile!.experience.name,
            hikes: stats?.hikes ?? 0,
            phone: _phone.text,
          ));
      if (!mounted) return;
      showMessage(context, t('tg.created'));
      Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => TripDetailScreen(tripId: g.id)));
    } catch (e) {
      if (mounted) {
        showMessage(context, togetherError(t, e));
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final routes = ref.watch(routesProvider).valueOrNull ?? const [];
    final route = routes.where((r) => r.id == _routeId).firstOrNull;
    final plan = _plan(route);
    return Scaffold(
      appBar: AppBar(title: Text(t('tg.create'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
        children: [
          const HornBand(height: 16),
          SectionTitle(t('tg.route')),
          DropdownButtonFormField<String>(
            key: const Key('tg_route'),
            initialValue: route?.id,
            isExpanded: true,
            items: [
              for (final r in routes)
                DropdownMenuItem(value: r.id, child: Text(r.name.of(t.lang))),
            ],
            onChanged: (v) => setState(() => _routeId = v),
          ),
          SectionTitle(t('tg.when')),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(Icons.event),
                  label: Text(formatDate(_start))),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                  onPressed: _pickTime,
                  icon: const Icon(Icons.schedule),
                  label: Text(formatTime(_start))),
            ),
          ]),
          if (plan != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: NoticeBox(
                t(plan.inTime ? 'tg.plan_ok' : 'tg.plan_dark', {
                  'turn': formatTime(plan.turn),
                  'home': formatTime(plan.home),
                  'sunset': formatTime(plan.sunset.toLocal()),
                }),
                color: plan.inTime ? AppColors.emerald : AppColors.emergency,
                icon: plan.inTime ? Icons.wb_twilight : Icons.dark_mode,
              ),
            ),
          SectionTitle(t('tg.meet')),
          TextField(
            key: const Key('tg_meet'),
            controller: _meet,
            maxLength: 200,
            decoration: InputDecoration(hintText: t('tg.meet_hint')),
          ),
          SectionTitle(t('tg.who')),
          Text(t('tg.pace')),
          SegmentedButton<String>(
            segments: [
              for (final p in const ['slow', 'medium', 'fast'])
                ButtonSegment(value: p, label: Text(t('tg.pace.$p'))),
            ],
            selected: {_pace},
            onSelectionChanged: (v) => setState(() => _pace = v.first),
          ),
          const SizedBox(height: 10),
          Text(t('tg.min_exp')),
          SegmentedButton<String>(
            segments: [
              for (final e in const ['beginner', 'intermediate', 'experienced'])
                ButtonSegment(value: e, label: Text(t('exp.$e'))),
            ],
            selected: {_minExp},
            onSelectionChanged: (v) => setState(() => _minExp = v.first),
          ),
          const SizedBox(height: 10),
          Text(t('tg.max', {'n': '$_max'})),
          Slider(
            value: _max.toDouble(),
            min: 2,
            max: 15,
            divisions: 13,
            label: '$_max',
            onChanged: (v) => setState(() => _max = v.round()),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(t('tg.women_only')),
            subtitle: Text(t('tg.women_note')),
            value: _women,
            onChanged: (v) => setState(() => _women = v),
          ),
          TextField(
            controller: _note,
            maxLines: 3,
            maxLength: 1000,
            decoration: InputDecoration(labelText: t('tg.note')),
          ),
          TextField(
            key: const Key('tg_phone'),
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(
                labelText: t('tg.phone'), helperText: t('tg.phone_note')),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            key: const Key('tg_create_send'),
            onPressed: _busy ? null : () => _create(route),
            icon: const Icon(Icons.group_add),
            label: Text(t('tg.publish')),
          ),
        ],
      ),
    );
  }
}

class TripDetailScreen extends ConsumerWidget {
  const TripDetailScreen({super.key, required this.tripId});
  final String tripId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    return Scaffold(
      appBar: AppBar(title: Text(t('tg.group'))),
      body: AsyncBody<GroupTrip>(
        value: ref.watch(groupTripProvider(tripId)),
        onRetry: () => ref.invalidate(groupTripProvider(tripId)),
        builder: (g) => _TripBody(g),
      ),
    );
  }
}

class _TripBody extends ConsumerStatefulWidget {
  const _TripBody(this.g);
  final GroupTrip g;

  @override
  ConsumerState<_TripBody> createState() => _TripBodyState();
}

class _TripBodyState extends ConsumerState<_TripBody> {
  final _chat = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _chat.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action, [String? done]) async {
    final t = ref.read(trProvider);
    setState(() => _busy = true);
    try {
      await action();
      if (mounted && done != null) showMessage(context, t(done));
    } catch (e) {
      if (mounted) showMessage(context, togetherError(t, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _join() async {
    final t = ref.read(trProvider);
    final profile = ref.read(profileProvider).valueOrNull;
    final name = profile?.name.trim() ?? '';
    if (name.isEmpty) { showMessage(context, t('tg.need_name')); return; }
    final savedPhone = await ref.read(myTogetherPhoneProvider.future);
    if (!mounted) return;
    final r = await showDialog<({String phone, String message, bool adult})>(
      context: context,
      builder: (_) => _JoinDialog(
          phone: savedPhone, adult: (profile?.age ?? 0) >= 18),
    );
    if (r == null || !mounted) return;
    final phoneText = r.phone;
    final messageText = r.message;
    final adult = r.adult;
    if (!adult) { showMessage(context, t('tg.adult_only')); return; }
    if (!phonePattern.hasMatch(phoneText.trim())) {
      { showMessage(context, t('tg.need_phone')); return; }
    }
    await _run(
        () => ref.read(togetherActionsProvider).join(widget.g.id,
            name: name,
            experience: profile!.experience.name,
            hikes: ref.read(climberStatsProvider).valueOrNull?.hikes ?? 0,
            phone: phoneText,
            message: messageText,
            adult: adult),
        'tg.requested');
  }

  Future<void> _report() async {
    final t = ref.read(trProvider);
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => _ReportDialog(t),
    );
    if (reason == null || reason.trim().length < 3) return;
    await _run(() => ref.read(togetherActionsProvider).report(widget.g.id, reason.trim()),
        'tg.reported');
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final g = widget.g;
    final actions = ref.read(togetherActionsProvider);
    final routes = ref.watch(routesProvider).valueOrNull ?? const [];
    final route = routes.where((r) => r.id == g.routeId).firstOrNull;
    final notBack = g.inside ? g.notBack(DateTime.now()) : const <TripMember>[];
    final missing = route == null
        ? null
        : ref.watch(riskProvider(route.id)).valueOrNull?.assessment.missing;

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(groupTripProvider(g.id));
        ref.invalidate(tripMessagesProvider(g.id));
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
        children: [
          const HornBand(height: 16),
          if (g.fromCache)
            NoticeBox(t('tg.cached', {'t': formatDateTime(g.cachedAt!)}),
                color: AppColors.warning, icon: Icons.cloud_off),
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: MountainArt(seed: g.routeId, height: 150),
          ),
          const SizedBox(height: 12),
          BigText(route?.name.of(t.lang) ?? g.routeId, size: 32),
          if (!g.open)
            NoticeBox(t('tg.cancelled'), color: AppColors.emergency),
          const SizedBox(height: 8),
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _Line(Icons.event, t('tg.when'), formatDateTime(g.startAt)),
              _Line(Icons.place_outlined, t('tg.meet'), g.meetPoint),
              if (g.turnAt != null)
                _Line(Icons.keyboard_return, t('tg.turn'), formatTime(g.turnAt!)),
              _Line(Icons.speed, t('tg.pace'), t('tg.pace.${g.pace}')),
              _Line(Icons.school_outlined, t('tg.min_exp'), t('exp.${g.minExperience}')),
              _Line(Icons.groups_outlined, t('tg.people'),
                  t('tg.places', {'n': '${g.going}', 'k': '${g.maxPeople}'})),
              _Line(Icons.person_outline, t('tg.organiser'), g.ownerName),
              if (g.womenOnly) _Line(Icons.female, t('tg.women'), ''),
            ]),
          ),
          if (g.note.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(g.note),
          ],
          const SizedBox(height: 8),
          NoticeBox(t('tg.not_guide'), color: AppColors.lilac, icon: Icons.info_outline),
          if (missing != null && missing.isNotEmpty) ...[
            SectionTitle(t('tg.your_gear')),
            Text(missing.map((m) => t('gear.${m.id}')).join(', ')),
          ],
          // Joining and leaving.
          if (g.myStatus == null || g.myStatus == MemberStatus.left)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: FilledButton.icon(
                key: const Key('tg_join'),
                onPressed: _busy || !g.open || g.full ? null : _join,
                icon: const Icon(Icons.person_add_alt_1),
                label: Text(g.full ? t('tg.full') : t('tg.join')),
              ),
            ),
          if (g.myStatus == MemberStatus.requested)
            NoticeBox(t('tg.st.REQUESTED_long'), color: AppColors.warning),
          if (g.myStatus == MemberStatus.rejected)
            NoticeBox(t('tg.st.REJECTED_long'), color: AppColors.emergency),
          if (notBack.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              key: const Key('tg_not_back'),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.emergency.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.emergency),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t('tg.not_back', {'x': notBack.map((m) => m.name).join(', ')}),
                    style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text(t('tg.not_back_text')),
              ]),
            ),
          ],
          // Check-ins.
          if (g.inside && g.open) ...[
            SectionTitle(t('tg.checkin')),
            Wrap(spacing: 8, runSpacing: 8, children: [
              OutlinedButton.icon(
                key: const Key('tg_start'),
                onPressed: _busy
                    ? null
                    : () => _run(() => actions.checkIn(g.id, back: false), 'tg.checked'),
                icon: const Icon(Icons.flag_outlined),
                label: Text(t('tg.at_start')),
              ),
              FilledButton.icon(
                key: const Key('tg_back'),
                onPressed: _busy
                    ? null
                    : () => _run(() => actions.checkIn(g.id, back: true), 'tg.checked'),
                icon: const Icon(Icons.home_outlined),
                label: Text(t('tg.im_back')),
              ),
            ]),
          ],
          SectionTitle(t('tg.members')),
          for (final m in g.members) _MemberTile(g, m, busy: _busy, run: _run),
          if (g.inside) ...[
            SectionTitle(t('tg.chat')),
            _Chat(g.id),
            Row(children: [
              Expanded(
                child: TextField(
                  key: const Key('tg_chat_input'),
                  controller: _chat,
                  maxLength: 1000,
                  decoration: InputDecoration(hintText: t('mesh.type_here'), counterText: ''),
                ),
              ),
              IconButton.filled(
                key: const Key('tg_chat_send'),
                onPressed: _busy
                    ? null
                    : () {
                        final text = _chat.text.trim();
                        if (text.isEmpty) return;
                        _chat.clear();
                        _run(() => actions.say(g.id, text));
                      },
                icon: const Icon(Icons.send),
              ),
            ]),
          ],
          const SizedBox(height: 16),
          if (g.isOwner && g.open)
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: AppColors.emergency),
              onPressed: _busy ? null : () => _run(() => actions.cancel(g.id), 'tg.cancelled'),
              icon: const Icon(Icons.event_busy),
              label: Text(t('tg.cancel')),
            ),
          if (!g.isOwner &&
              (g.myStatus == MemberStatus.approved || g.myStatus == MemberStatus.requested))
            TextButton.icon(
              key: const Key('tg_leave'),
              onPressed: _busy ? null : () => _run(() => actions.leave(g.id), 'tg.left'),
              icon: const Icon(Icons.logout),
              label: Text(t('tg.leave')),
            ),
          if (!g.isOwner)
            TextButton.icon(
              onPressed: _busy ? null : _report,
              icon: const Icon(Icons.flag_outlined),
              label: Text(t('tg.report')),
            ),
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.icon, this.label, this.value);
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 20, color: AppColors.ochre),
          const SizedBox(width: 10),
          Text(value.isEmpty ? label : '$label: '),
          Expanded(
            child: Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        ]),
      );
}

class _MemberTile extends ConsumerWidget {
  const _MemberTile(this.g, this.m, {required this.busy, required this.run});
  final GroupTrip g;
  final TripMember m;
  final bool busy;
  final Future<void> Function(Future<void> Function() action, [String? done]) run;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final actions = ref.read(togetherActionsProvider);
    final phone = m.phone;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            CircleAvatar(
              backgroundColor: AppColors.shyrdakRed,
              child: Text(m.name.isEmpty ? '?' : m.name.characters.first.toUpperCase(),
                  style: const TextStyle(color: Colors.white)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${m.name}${m.isOwner ? ' · ${t('tg.organiser')}' : ''}',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                Text('${t('exp.${m.experience}')} · ${t('tg.hikes', {'n': '${m.hikes}'})}'
                    ' · ${t('tg.st.${memberStatusCode(m.status)}')}',
                    style: Theme.of(context).textTheme.bodySmall),
                if (m.startedAt != null || m.backAt != null)
                  Text(
                    [
                      if (m.startedAt != null) '${t('tg.at_start')} ${formatTime(m.startedAt!)}',
                      if (m.backAt != null) '${t('tg.im_back')} ${formatTime(m.backAt!)}',
                    ].join(' · '),
                    style: const TextStyle(color: AppColors.emerald, fontSize: 12),
                  ),
              ]),
            ),
            if (phone != null && g.inside)
              IconButton(
                tooltip: phone,
                onPressed: () => ref.read(nativeBridgeProvider).dial(phone),
                icon: const Icon(Icons.call_outlined),
              ),
          ]),
          if (m.message.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('«${m.message}»'),
            ),
          if (g.isOwner && m.status == MemberStatus.requested && !m.isOwner)
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              TextButton(
                key: Key('tg_reject_${m.userId}'),
                onPressed: busy ? null : () => run(() => actions.decide(g.id, m.userId, false)),
                child: Text(t('tg.reject')),
              ),
              FilledButton(
                key: Key('tg_approve_${m.userId}'),
                onPressed: busy ? null : () => run(() => actions.decide(g.id, m.userId, true)),
                child: Text(t('tg.approve')),
              ),
            ]),
        ]),
      ),
    );
  }
}

class _Chat extends ConsumerWidget {
  const _Chat(this.tripId);
  final String tripId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final value = ref.watch(tripMessagesProvider(tripId));
    return value.when(
      loading: () => const LinearProgressIndicator(),
      error: (e, _) => Text(togetherError(t, e)),
      data: (messages) => messages.isEmpty
          ? Text(t('tg.chat_empty'))
          : Column(children: [
              for (final m in messages.length > 30
                  ? messages.sublist(messages.length - 30)
                  : messages)
                Align(
                  alignment: m.mine ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 3),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: m.mine
                          ? AppColors.accent.withValues(alpha: 0.18)
                          : Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${m.name} · ${formatTime(m.at)}',
                          style: const TextStyle(fontSize: 11, color: AppColors.ochre)),
                      Text(m.text),
                    ]),
                  ),
                ),
            ]),
    );
  }
}

/// The controllers live as long as the dialog, including its closing
/// animation.
class _JoinDialog extends ConsumerStatefulWidget {
  const _JoinDialog({required this.phone, required this.adult});
  final String phone;
  final bool adult;

  @override
  ConsumerState<_JoinDialog> createState() => _JoinDialogState();
}

class _JoinDialogState extends ConsumerState<_JoinDialog> {
  late final _phone = TextEditingController(text: widget.phone);
  final _message = TextEditingController();
  late bool _adult = widget.adult;

  @override
  void dispose() {
    _phone.dispose();
    _message.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    return AlertDialog(
      title: Text(t('tg.join_title')),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(t('tg.join_text')),
          TextField(
            key: const Key('tg_join_phone'),
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(
                labelText: t('tg.phone'), helperText: t('tg.phone_note')),
          ),
          TextField(
            controller: _message,
            maxLength: 500,
            decoration: InputDecoration(labelText: t('tg.join_message')),
          ),
          CheckboxListTile(
            key: const Key('tg_adult'),
            contentPadding: EdgeInsets.zero,
            value: _adult,
            onChanged: (v) => setState(() => _adult = v ?? false),
            title: Text(t('tg.adult')),
          ),
        ]),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(t('common.cancel'))),
        FilledButton(
            key: const Key('tg_join_send'),
            onPressed: () => Navigator.pop(context,
                (phone: _phone.text, message: _message.text, adult: _adult)),
            child: Text(t('tg.join'))),
      ],
    );
  }
}

class _ReportDialog extends StatefulWidget {
  const _ReportDialog(this.t);
  final Tr t;

  @override
  State<_ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<_ReportDialog> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    return AlertDialog(
      title: Text(t('tg.report')),
      content: TextField(
          controller: _c,
          maxLength: 500,
          decoration: InputDecoration(hintText: t('tg.report_hint'))),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(t('common.cancel'))),
        FilledButton(
            onPressed: () => Navigator.pop(context, _c.text),
            child: Text(t('tg.report'))),
      ],
    );
  }
}
