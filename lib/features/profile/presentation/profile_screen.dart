import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/ui.dart';
import '../../../core/widgets/ethno.dart';
import '../../authentication/data/auth.dart';
import '../../equipment/data/equipment_repository.dart';
import '../../equipment/domain/equipment_engine.dart';
import '../../localization/localization.dart';
import '../../marketplace/presentation/bookings_screen.dart';
import '../../navigation/presentation/trips_screen.dart';
import '../../settings/settings_controller.dart';
import '../data/profile_repository.dart';
import '../domain/tourist_profile.dart';
import 'climber_card.dart';
import 'progress_screens.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      AsyncBody<TouristProfile>(
        value: ref.watch(profileProvider),
        onRetry: () => ref.invalidate(profileProvider),
        // A new key rebuilds the form after the data is deleted.
        builder: (p) => _ProfileForm(p, key: ValueKey('${p.isFilled}${p.name}')),
      );
}

class _ProfileForm extends ConsumerStatefulWidget {
  const _ProfileForm(this.initial, {super.key});
  final TouristProfile initial;

  @override
  ConsumerState<_ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends ConsumerState<_ProfileForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initial.name);
  late final _age =
      TextEditingController(text: widget.initial.age?.toString() ?? '');
  late final _contactName =
      TextEditingController(text: widget.initial.contactName);
  late final _contactPhone =
      TextEditingController(text: widget.initial.contactPhone);
  late final _passport = TextEditingController(text: widget.initial.passport);

  late Experience _experience = widget.initial.experience;
  late Fitness _fitness = widget.initial.fitness;
  late AltitudeExperience _altitude = widget.initial.altitude;
  late bool _guide = widget.initial.hasGuide;
  late int _group = widget.initial.groupSize;
  bool _showPassport = false;
  final _formStart = GlobalKey();

  @override
  void dispose() {
    for (final c in [_name, _age, _contactName, _contactPhone, _passport]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final t = ref.read(trProvider);
    if (!_form.currentState!.validate()) {
      showMessage(context, t('profile.check'));
      return;
    }
    var ok = true;
    try {
      await ref.read(profileProvider.notifier).save(TouristProfile(
            name: _name.text.trim(),
            age: int.tryParse(_age.text.trim()),
            experience: _experience,
            fitness: _fitness,
            altitude: _altitude,
            hasGuide: _guide,
            groupSize: _group,
            contactName: _contactName.text.trim(),
            contactPhone: _contactPhone.text.trim(),
            passport: _passport.text.trim(),
          ));
    } catch (e) {
      // The error is not printed: it could contain personal data.
      debugPrint('Profile was not saved');
      ok = false;
    }
    if (mounted) {
      showMessage(context, t(ok ? 'profile.saved' : 'common.error'));
    }
  }

  Future<void> _delete() async {
    final t = ref.read(trProvider);
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(t('profile.delete')),
        content: Text(t('profile.delete_confirm')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: Text(t('common.cancel'))),
          TextButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(t('common.delete'))),
        ],
      ),
    );
    if (yes != true) return;
    try {
      await ref.read(profileProvider.notifier).delete();
    } catch (_) {
      if (mounted) showMessage(context, t('common.error'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final settings =
        ref.watch(settingsProvider).valueOrNull ?? const AppSettings();
    const gap = SizedBox(height: 14);

    return Form(
      key: _form,
      // Not a lazy ListView: every field must exist to be validated.
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(t('tab.profile'),
              style: Theme.of(context).textTheme.headlineMedium),
          gap,
          ClimberCards(onEdit: () {
            final target = _formStart.currentContext;
            if (target != null) {
              Scrollable.ensureVisible(target,
                  duration: const Duration(milliseconds: 400),
                  curve: Curves.easeOutCubic);
            }
          }),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                key: const Key('open_level'),
                onPressed: () => openScreen(context, const LevelScreen()),
                icon: const Icon(Icons.terrain_outlined),
                label: Text(t('card.level')),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => openScreen(context, const AwardsScreen()),
                icon: const Icon(Icons.military_tech_outlined),
                label: Text(t('award.title')),
              ),
            ),
          ]),
          gap,
          const _AccountCard(),
          SectionTitle(t('card.edit'), key: _formStart),
          TextFormField(
            key: const Key('profile_name'),
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(labelText: t('profile.name')),
            validator: (v) =>
                (v ?? '').trim().isEmpty ? t('profile.required') : null,
          ),
          gap,
          TextFormField(
            controller: _age,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(3),
            ],
            decoration: InputDecoration(labelText: t('profile.age')),
          ),
          gap,
          _choice<Experience>(
              t('profile.experience'),
              Experience.values,
              _experience,
              (v) => t('exp.${v.name}'),
              (v) => setState(() => _experience = v)),
          gap,
          _choice<Fitness>(t('profile.fitness'), Fitness.values, _fitness,
              (v) => t('fit.${v.name}'), (v) => setState(() => _fitness = v)),
          gap,
          _choice<AltitudeExperience>(
              t('profile.altitude'),
              AltitudeExperience.values,
              _altitude,
              (v) => t('alt.${v.name}'),
              (v) => setState(() => _altitude = v)),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(t('profile.guide')),
            value: _guide,
            onChanged: (v) => setState(() => _guide = v),
          ),
          Row(children: [
            Expanded(child: Text(t('profile.group'))),
            IconButton(
                onPressed:
                    _group > 1 ? () => setState(() => _group--) : null,
                icon: const Icon(Icons.remove_circle_outline)),
            Text('$_group', style: Theme.of(context).textTheme.titleMedium),
            IconButton(
                onPressed:
                    _group < 30 ? () => setState(() => _group++) : null,
                icon: const Icon(Icons.add_circle_outline)),
          ]),
          SectionTitle(t('profile.contact')),
          TextFormField(
            controller: _contactName,
            decoration: InputDecoration(labelText: t('profile.contact_name')),
          ),
          gap,
          TextFormField(
            controller: _contactPhone,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(labelText: t('profile.contact_phone')),
            validator: (v) {
              final s = (v ?? '').trim();
              if (s.isEmpty) return null;
              return RegExp(r'^\+?[0-9 ()\-]{5,20}$').hasMatch(s)
                  ? null
                  : t('profile.bad_phone');
            },
          ),
          SectionTitle(t('profile.document')),
          TextFormField(
            controller: _passport,
            obscureText: !_showPassport,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: t('profile.passport'),
              helperText: t('profile.passport_note'),
              helperMaxLines: 3,
              suffixIcon: IconButton(
                onPressed: () =>
                    setState(() => _showPassport = !_showPassport),
                icon: Icon(
                    _showPassport ? Icons.visibility_off : Icons.visibility),
              ),
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            key: const Key('profile_save'),
            onPressed: _save,
            child: Text(t('common.save')),
          ),
          const _GearSection(),
          SectionTitle(t('settings.title')),
          SegmentedButton<String>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 'ru', label: Text('Русский')),
              ButtonSegment(value: 'ky', label: Text('Кыргызча')),
              ButtonSegment(value: 'en', label: Text('English')),
            ],
            selected: {settings.language},
            onSelectionChanged: (s) => ref
                .read(settingsProvider.notifier)
                .change(language: s.first),
          ),
          gap,
          SegmentedButton<ThemeMode>(
            showSelectedIcon: false,
            segments: [
              for (final m in ThemeMode.values)
                ButtonSegment(value: m, label: Text(t('theme.${m.name}'))),
            ],
            selected: {settings.theme},
            onSelectionChanged: (s) =>
                ref.read(settingsProvider.notifier).change(theme: s.first),
          ),
          if (widget.initial.isFilled) ...[
            const SizedBox(height: 20),
            TextButton.icon(
              style:
                  TextButton.styleFrom(foregroundColor: AppColors.emergency),
              onPressed: _delete,
              icon: const Icon(Icons.delete_outline),
              label: Text(t('profile.delete')),
            ),
          ],
        ]),
      ),
    );
  }

  Widget _choice<T>(String label, List<T> values, T current,
          String Function(T) name, void Function(T) onChanged) =>
      DropdownButtonFormField<T>(
        initialValue: current,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [
          for (final v in values)
            DropdownMenuItem<T>(value: v, child: Text(name(v))),
        ],
        onChanged: (v) {
          if (v != null) onChanged(v);
        },
      );
}

class _AccountCard extends ConsumerWidget {
  const _AccountCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final session = ref.watch(authProvider).valueOrNull;
    if (session == null) return const SizedBox.shrink();

    Future<void> run(Future<void> Function() action) async {
      try {
        await action();
      } catch (_) {
        if (context.mounted) showMessage(context, t('common.error'));
      }
    }

    Future<void> deleteAccount() async {
      final yes = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(t('auth.delete')),
          content: Text(t('auth.delete_confirm')),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: Text(t('common.cancel'))),
            TextButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: Text(t('common.delete'))),
          ],
        ),
      );
      if (yes == true) {
        await run(() => ref.read(authProvider.notifier).deleteAccount());
      }
    }

    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 60,
            height: 60,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
                color: AppColors.shyrdakRed, shape: BoxShape.circle),
            child: const TundukMark(size: 40, color: AppColors.peach),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(session.guest ? t('auth.is_guest') : session.name,
                      style: Theme.of(context).textTheme.titleLarge),
                  Text(session.guest ? t('auth.guest_note') : session.login),
                ]),
          ),
        ]),
        const SizedBox(height: 8),
        Wrap(spacing: 4, children: [
          TextButton.icon(
              onPressed: () => openScreen(context, const TripsScreen()),
              icon: const Icon(Icons.hiking),
              label: Text(t('trips.title'))),
          TextButton.icon(
              onPressed: () => openScreen(context, const BookingsScreen()),
              icon: const Icon(Icons.event_available),
              label: Text(t('booking.mine'))),
          TextButton.icon(
              key: const Key('sign_out'),
              onPressed: () =>
                  run(() => ref.read(authProvider.notifier).signOut()),
              icon: const Icon(Icons.logout),
              label: Text(t(session.guest ? 'auth.register' : 'auth.signout'))),
          if (!session.guest)
            TextButton.icon(
                style: TextButton.styleFrom(
                    foregroundColor: AppColors.emergency),
                onPressed: deleteAccount,
                icon: const Icon(Icons.delete_outline),
                label: Text(t('auth.delete'))),
        ]),
      ]),
    );
  }
}

/// Equipment that the tourist owns. Saved at once, separately from the form,
/// and used by SafeEquipment and SafeRisk on every route.
class _GearSection extends ConsumerWidget {
  const _GearSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final owned =
        ref.watch(ownedEquipmentProvider).valueOrNull ?? const <String>{};
    final have = allEquipment.where(owned.contains).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionTitle(t('profile.gear'),
          trailing: Text(t('profile.gear_count',
              {'n': '$have', 'all': '${allEquipment.length}'}))),
      Text(t('profile.gear_note')),
      const SizedBox(height: 8),
      Card(
        child: Column(children: [
          for (final id in allEquipment)
            CheckboxListTile(
              key: Key('gear_$id'),
              value: owned.contains(id),
              title: Text(t('gear.$id')),
              onChanged: (v) async {
                try {
                  await ref
                      .read(ownedEquipmentProvider.notifier)
                      .toggle(id, v ?? false);
                } catch (_) {
                  if (context.mounted) showMessage(context, t('common.error'));
                }
              },
            ),
        ]),
      ),
    ]);
  }
}
