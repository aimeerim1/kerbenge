import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/location/location_service.dart';
import '../../../core/widgets/ui.dart';
import '../../localization/localization.dart';
import '../data/hazard_reports.dart';

class HazardForm extends ConsumerStatefulWidget {
  const HazardForm({super.key});

  @override
  ConsumerState<HazardForm> createState() => _HazardFormState();
}

class _HazardFormState extends ConsumerState<HazardForm> {
  String _type = reportTypes.first;
  final _text = TextEditingController();
  String? _photo;
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    final t = ref.read(trProvider);
    try {
      final file = await ImagePicker()
          .pickImage(source: source, maxWidth: 1600, imageQuality: 80);
      if (file != null && mounted) setState(() => _photo = file.path);
    } catch (e) {
      debugPrint('Photo: $e');
      if (mounted) showMessage(context, t('common.error'));
    }
  }

  Future<void> _save() async {
    final t = ref.read(trProvider);
    setState(() => _busy = true);
    String? error;
    try {
      final fix = await ref.read(locationServiceProvider).current();
      await ref.read(hazardRepositoryProvider).add(
            HazardReport(
              id: '${DateTime.now().microsecondsSinceEpoch}',
              type: _type,
              description: _text.text.trim(),
              lat: fix.lat,
              lng: fix.lng,
              time: DateTime.now(),
            ),
            photo: _photo,
          );
      ref.invalidate(hazardReportsProvider);
    } on LocationException catch (e) {
      error = 'loc.${e.problem.name}';
    } catch (e) {
      debugPrint('Report was not saved: $e');
      error = 'common.error';
    }
    if (!mounted) return;
    showMessage(context, t(error ?? 'crowd.saved'));
    if (error == null) {
      Navigator.of(context).pop();
    } else {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final photo = _photo;
    return Scaffold(
      appBar: AppBar(title: Text(t('crowd.new'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Wrap(spacing: 8, children: [
            for (final type in reportTypes)
              ChoiceChip(
                label: Text(t('report.$type')),
                selected: _type == type,
                onSelected: (_) => setState(() => _type = type),
              ),
          ]),
          const SizedBox(height: 14),
          TextField(
            controller: _text,
            maxLines: 4,
            maxLength: 500,
            decoration: InputDecoration(labelText: t('crowd.description')),
          ),
          const SizedBox(height: 8),
          if (photo != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: Image.file(File(photo), height: 220, fit: BoxFit.cover),
            ),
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
          const SizedBox(height: 8),
          Text(t('crowd.location_note')),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: Text(t(_busy ? 'loc.searching' : 'common.save')),
          ),
        ],
      ),
    );
  }
}
