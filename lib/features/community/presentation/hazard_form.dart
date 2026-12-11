import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/location/location_service.dart';
import '../../../core/network/connectivity_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/ethno.dart';
import '../../../core/widgets/ui.dart';
import '../../localization/localization.dart';
import '../../maps/presentation/route_map.dart';
import '../../routes/data/route_repository.dart';
import '../application/crowd_sync.dart';
import '../domain/hazard.dart';
import 'hazard_widgets.dart';

/// "Report a hazard": works without internet. The report is saved on the
/// phone first and sent when there is a connection.
class HazardForm extends ConsumerStatefulWidget {
  const HazardForm({super.key, this.routeId});

  /// The route of the hike, if the report is made during one.
  final String? routeId;

  @override
  ConsumerState<HazardForm> createState() => _HazardFormState();
}

class _HazardFormState extends ConsumerState<HazardForm> {
  HazardCategory? _category;
  Severity _severity = Severity.medium;
  final _text = TextEditingController();
  String? _photo;
  double? _lat, _lng, _accuracy;
  bool _manual = false;
  bool _locating = false;
  String? _locError;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(_locate);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _locate() async {
    setState(() {
      _locating = true;
      _locError = null;
    });
    try {
      final fix = await ref.read(locationServiceProvider).current();
      if (!mounted) return;
      setState(() {
        _lat = fix.lat;
        _lng = fix.lng;
        _accuracy = fix.accuracyM;
        _manual = false;
      });
    } on LocationException catch (e) {
      if (mounted) setState(() => _locError = 'loc.${e.problem.name}');
    } catch (_) {
      if (mounted) setState(() => _locError = 'common.error');
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _pickOnMap() async {
    final lat = _lat, lng = _lng;
    final point = await openScreen<({double lat, double lng})>(
      context,
      PickPointScreen(start: lat == null || lng == null ? null : (lat: lat, lng: lng)),
    );
    if (point != null && mounted) {
      setState(() {
        _lat = point.lat;
        _lng = point.lng;
        _accuracy = null;
        _manual = true;
        _locError = null;
      });
    }
  }

  Future<void> _pick(ImageSource source) async {
    final t = ref.read(trProvider);
    try {
      final file = await ImagePicker()
          .pickImage(source: source, maxWidth: 1600, imageQuality: 80);
      if (file != null && mounted) setState(() => _photo = file.path);
    } catch (e) {
      debugPrint('Photo: $e');
      if (mounted) showMessage(context, t('hz.photo_error'));
    }
  }

  Future<String?> _routeFor(double lat, double lng) async {
    if (widget.routeId != null) return widget.routeId;
    try {
      final routes = await ref.read(routesProvider.future);
      String? best;
      var bestM = nearRouteM;
      for (final r in routes) {
        final d = distanceToRouteM(lat, lng, r);
        if (d <= bestM) {
          best = r.id;
          bestM = d;
        }
      }
      return best;
    } catch (_) {
      return null;
    }
  }

  Future<void> _submit() async {
    final t = ref.read(trProvider);
    final category = _category;
    final lat = _lat, lng = _lng;
    if (category == null) {
      showMessage(context, t('hz.need_category'));
      return;
    }
    if (lat == null || lng == null) {
      showMessage(context, t('hz.need_place'));
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(t('hz.check_title')),
        content: SingleChildScrollView(
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  CategoryDot(category, size: 30),
                  const SizedBox(width: 10),
                  Expanded(child: Text(t('hz.cat.${category.name}'))),
                ]),
                const SizedBox(height: 10),
                Text('${t('hz.severity')}: ${t('hz.sev.${_severity.name}')}'),
                const SizedBox(height: 6),
                Text('${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                Text(_manual
                    ? t('hz.place_manual')
                    : t('hz.place_gps', {'m': '${(_accuracy ?? 0).round()}'})),
                const SizedBox(height: 6),
                if (_text.text.trim().isNotEmpty) Text('«${_text.text.trim()}»'),
                Text(_photo == null ? t('hz.no_photo') : t('hz.with_photo')),
                const SizedBox(height: 10),
                Text(t('hz.check_text'),
                    style: Theme.of(d).textTheme.bodySmall),
              ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: Text(t('hz.fix'))),
          FilledButton(
              key: const Key('hazard_confirm'),
              onPressed: () => Navigator.pop(d, true),
              child: Text(t('hz.correct'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(crowdSyncProvider.notifier).report(
            category: category,
            severity: _severity,
            description: _text.text,
            lat: lat,
            lng: lng,
            accuracyM: _manual ? null : _accuracy,
            routeId: await _routeFor(lat, lng),
            photo: _photo,
          );
      if (!mounted) return;
      final online = ref.read(onlineProvider).valueOrNull == true;
      final server = ref.read(crowdSyncProvider).serverUrl != null;
      showMessage(
          context, t(online && server ? 'hz.saved_sending' : 'hz.saved_local'));
      Navigator.of(context).pop();
    } catch (e) {
      debugPrint('Report was not saved: $e');
      if (mounted) {
        showMessage(context, t('common.error'));
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final photo = _photo;
    final lat = _lat, lng = _lng;
    return Scaffold(
      appBar: AppBar(title: Text(t('hz.report'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
        children: [
          const HornBand(height: 16),
          SectionTitle(t('hz.what')),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 0.95,
            children: [
              for (final c in HazardCategory.values)
                _CategoryCell(
                  c,
                  selected: _category == c,
                  onTap: () => setState(() => _category = c),
                ),
            ],
          ),
          SectionTitle(t('hz.severity')),
          SegmentedButton<Severity>(
            segments: [
              for (final s in Severity.values)
                ButtonSegment(
                    value: s, label: Text(t('hz.sev.${s.name}'))),
            ],
            selected: {_severity},
            onSelectionChanged: (v) => setState(() => _severity = v.first),
          ),
          SectionTitle(t('hz.details')),
          TextField(
            key: const Key('hazard_text'),
            controller: _text,
            maxLines: 4,
            maxLength: 500,
            decoration: InputDecoration(labelText: t('crowd.description')),
          ),
          if (photo != null)
            Stack(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: Image.file(File(photo),
                    height: 200, width: double.infinity, fit: BoxFit.cover),
              ),
              Positioned(
                right: 6,
                top: 6,
                child: IconButton.filledTonal(
                    tooltip: t('common.delete'),
                    onPressed: () => setState(() => _photo = null),
                    icon: const Icon(Icons.close)),
              ),
            ]),
          Wrap(spacing: 8, children: [
            TextButton.icon(
                onPressed: () => _pick(ImageSource.camera),
                icon: const Icon(Icons.photo_camera_outlined),
                label: Text(t('crowd.camera'))),
            TextButton.icon(
                onPressed: () => _pick(ImageSource.gallery),
                icon: const Icon(Icons.photo_library_outlined),
                label: Text(t('crowd.gallery'))),
          ]),
          Text(t('hz.photo_optional'),
              style: Theme.of(context).textTheme.bodySmall),
          SectionTitle(t('hz.place')),
          AppCard(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Icon(_manual ? Icons.touch_app_outlined : Icons.gps_fixed,
                        color: AppColors.accent),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        key: const Key('hazard_place'),
                        _locating
                            ? t('loc.searching')
                            : lat == null || lng == null
                                ? t(_locError ?? 'hz.no_place')
                                : '${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ]),
                  if (lat != null && !_locating)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(_manual
                          ? t('hz.place_manual')
                          : t('hz.place_gps',
                              {'m': '${(_accuracy ?? 0).round()}'})),
                    ),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, children: [
                    OutlinedButton.icon(
                        onPressed: _locating ? null : _locate,
                        icon: const Icon(Icons.my_location),
                        label: Text(t('hz.use_gps'))),
                    OutlinedButton.icon(
                        key: const Key('pick_on_map'),
                        onPressed: _pickOnMap,
                        icon: const Icon(Icons.map_outlined),
                        label: Text(t('hz.on_map'))),
                  ]),
                ]),
          ),
          Text(t('hz.time_auto'), style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 18),
          FilledButton.icon(
            key: const Key('hazard_send'),
            onPressed: _busy ? null : _submit,
            icon: const Icon(Icons.send),
            label: Text(t('hz.send')),
          ),
        ],
      ),
    );
  }
}

class _CategoryCell extends ConsumerWidget {
  const _CategoryCell(this.c, {required this.selected, required this.onTap});
  final HazardCategory c;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    return Material(
      color: selected
          ? c.color.withValues(alpha: 0.22)
          : Theme.of(context).cardColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
            color: selected ? c.color : Colors.transparent, width: 2),
      ),
      child: InkWell(
        key: Key('cat_${c.name}'),
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            CategoryDot(c, size: 38),
            const SizedBox(height: 6),
            Text(t('hz.cat.${c.name}'),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, height: 1.15)),
          ]),
        ),
      ),
    );
  }
}

/// Choose the place of a hazard by tapping the map.
class PickPointScreen extends ConsumerStatefulWidget {
  const PickPointScreen({super.key, this.start});
  final ({double lat, double lng})? start;

  @override
  ConsumerState<PickPointScreen> createState() => _PickPointScreenState();
}

class _PickPointScreenState extends ConsumerState<PickPointScreen> {
  ({double lat, double lng})? _point;

  @override
  void initState() {
    super.initState();
    _point = widget.start;
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final p = _point;
    return Scaffold(
      appBar: AppBar(title: Text(t('hz.on_map'))),
      body: Column(children: [
        Expanded(
          child: RouteMap(
            routes: const [],
            hazardFilter: const HazardFilter(showDemo: false),
            initialTarget: widget.start,
            initialZoom: 14,
            picked: p,
            onMapTap: (lat, lng) => setState(() => _point = (lat: lat, lng: lng)),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              Text(p == null
                  ? t('hz.tap_map')
                  : '${p.lat.toStringAsFixed(5)}, ${p.lng.toStringAsFixed(5)}'),
              const SizedBox(height: 10),
              FilledButton(
                onPressed: p == null ? null : () => Navigator.pop(context, p),
                child: Text(t('hz.use_point')),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}
