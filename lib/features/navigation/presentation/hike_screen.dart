import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/native/native_bridge.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/geo.dart';
import '../../../core/widgets/ui.dart';
import '../../battery/domain/safe_battery.dart';
import '../../community/presentation/hazard_form.dart';
import '../../emergency/presentation/sos_screen.dart';
import '../../localization/localization.dart';
import '../../maps/presentation/route_map.dart';
import '../../profile/data/profile_repository.dart';
import '../../routes/data/route_repository.dart';
import '../../routes/domain/mountain_route.dart';
import '../../safe_return/domain/safe_return.dart';
import '../data/trip_controller.dart';
import '../domain/trip.dart';

/// The hike that is being recorded. Leaving the screen does not stop it.
class HikeScreen extends ConsumerStatefulWidget {
  const HikeScreen({super.key});

  @override
  ConsumerState<HikeScreen> createState() => _HikeScreenState();
}

class _HikeScreenState extends ConsumerState<HikeScreen> {
  Timer? _clock;
  int _ticks = 0;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 15), (_) {
      if (!mounted) return;
      _ticks++;
      if (_ticks % 20 == 0) ref.invalidate(batteryLevelProvider);
      setState(() {});
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  Future<void> _finish() async {
    final t = ref.read(trProvider);
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(t('hike.finish')),
        content: Text(t('hike.finish_confirm')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: Text(t('common.cancel'))),
          TextButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(t('hike.finish'))),
        ],
      ),
    );
    if (yes != true) return;
    try {
      await ref.read(tripProvider.notifier).finish();
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) showMessage(context, t('common.error'));
    }
  }

  Future<void> _iAmFine(Trip trip) async {
    final t = ref.read(trProvider);
    final profile = ref.read(profileProvider).valueOrNull;
    if (profile == null || !profile.hasEmergencyContact) {
      showMessage(context, t('rec.contact'));
      return;
    }
    final p = trip.last;
    final ok = await ref.read(nativeBridgeProvider).sms(
        profile.contactPhone,
        t('hike.fine_sms', {
          'c': p == null
              ? t('loc.unknown')
              : 'https://maps.google.com/?q=${p.lat.toStringAsFixed(5)},${p.lng.toStringAsFixed(5)}',
        }));
    if (!ok && mounted) showMessage(context, t('common.error'));
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final trip = ref.watch(tripProvider).valueOrNull;
    if (trip == null) {
      return Scaffold(
        appBar: AppBar(),
        body: EmptyState(icon: Icons.hiking, text: t('hike.none')),
      );
    }
    final route = ref.watch(routeByIdProvider(trip.routeId)).valueOrNull;
    if (route == null) return const Scaffold(body: Skeleton(height: 300));

    final now = DateTime.now();
    final here = trip.last;
    final sun = sunTimes(
        here?.lat ?? route.start.lat, here?.lng ?? route.start.lng, now);
    final forecast = sun == null ? null : trip.forecast(now, sun.sunset);
    final dark = sun != null &&
        (now.isAfter(sun.sunset) || now.isBefore(sun.sunrise));
    // On a multi-day trek tourists camp, so there is no turnaround time.
    final oneDay = route.days == 1;

    if (oneDay &&
        forecast != null &&
        !trip.returning &&
        !trip.ignoredTurnWarning &&
        trip.distanceM > 200 &&
        now.isAfter(forecast.turnBy)) {
      return TurnBackView(
        forecast: forecast,
        onTurnBack: ref.read(tripProvider.notifier).turnBack,
        onContinue: ref.read(tripProvider.notifier).ignoreTurnWarning,
      );
    }
    return _map(t, trip, route, sun, forecast, dark, oneDay, now);
  }

  Widget _map(Tr t, Trip trip, MountainRoute route, SunTimes? sun,
      ReturnForecast? forecast, bool dark, bool oneDay, DateTime now) {
    final String title;
    final String value;
    if (sun == null || forecast == null) {
      title = t('hike.walked');
      value = t('unit.km', {'n': (trip.distanceM / 1000).toStringAsFixed(1)});
    } else if (dark) {
      title = t('hike.dark');
      value = t('today.dark');
    } else if (trip.returning) {
      title = t('hike.home_at');
      value = formatTime(forecast.home.toLocal());
    } else if (oneDay) {
      title = t('hike.turn_in');
      final left = forecast.turnBy.difference(now);
      value = left.isNegative ? t('hike.turn_now') : formatClock(left);
    } else {
      title = t('hike.to_sunset');
      value = formatClock(sun.sunset.difference(now));
    }
    final altitude = trip.last?.altitudeM;
    final controller = ref.read(tripProvider.notifier);
    final top = MediaQuery.paddingOf(context).top;

    return Theme(
      data: AppTheme.dark,
      child: Scaffold(
        body: Column(children: [
          Expanded(
            child: Stack(children: [
              Positioned.fill(
                child: RouteMap(
                  routes: [route],
                  focus: route,
                  track: trip.points,
                  topInset: top + 112,
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: top + 150,
                child: const IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xF01B1620), Color(0x001B1620)],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 8,
                right: 16,
                top: top + 8,
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      IconButton(
                        color: AppColors.cream,
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.arrow_back_ios_new),
                      ),
                      Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(title,
                                  style: const TextStyle(
                                      color: AppColors.cream)),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: BigText(value,
                                    size: 58, color: AppColors.cream),
                              ),
                            ]),
                      ),
                      const SizedBox(width: 8),
                      SosPill(
                          onPressed: () =>
                              openScreen(context, const SosScreen())),
                    ]),
              ),
              if (altitude != null)
                Positioned(
                  left: 0,
                  bottom: 60,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(16, 8, 20, 8),
                    decoration: const BoxDecoration(
                      color: AppColors.cream,
                      borderRadius:
                          BorderRadius.horizontal(right: Radius.circular(22)),
                    ),
                    child: BigText(
                        t('unit.m', {'n': groupDigits(altitude.round())}),
                        size: 26,
                        color: AppColors.rock),
                  ),
                ),
            ]),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (trip.gpsLost) NoticeBox(t('loc.noSignal')),
                if (trip.deviated)
                  NoticeBox(
                      t('hike.deviated', {'m': '${trip.deviationM.round()}'}),
                      color: AppColors.emergency),
                Row(children: [
                  _Stat(
                      t('hike.walked'),
                      t('unit.km', {
                        'n': (trip.distanceM / 1000).toStringAsFixed(1),
                      })),
                  _Stat(
                      t('hike.back'),
                      t('unit.km', {
                        'n': (trip.remainingBackM / 1000).toStringAsFixed(1),
                      })),
                  _Stat(
                      t('hike.reserve'),
                      forecast == null || dark
                          ? '-'
                          : formatClock(forecast.reserve)),
                ]),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(
                    child: _Action(Icons.check, t('hike.fine'),
                        () => _iAmFine(trip)),
                  ),
                  SizedBox(
                    width: 92,
                    height: 92,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                          shape: const CircleBorder(),
                          padding: EdgeInsets.zero),
                      onPressed: controller.togglePause,
                      child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                                trip.paused ? Icons.play_arrow : Icons.pause),
                            FittedBox(
                              child: Text(
                                  t(trip.paused ? 'hike.go' : 'hike.pause'),
                                  style: const TextStyle(fontSize: 13)),
                            ),
                          ]),
                    ),
                  ),
                  Expanded(
                    child: _Action(
                        Icons.warning_amber_rounded,
                        t('hike.hazard'),
                        () => openScreen(context, HazardForm(routeId: trip.routeId))),
                  ),
                ]),
                _BatteryLine(trip, now),
                Wrap(alignment: WrapAlignment.center, children: [
                  if (!trip.returning)
                    TextButton(
                        onPressed: trip.points.isEmpty
                            ? null
                            : controller.turnBack,
                        child: Text(t('hike.turn_back'))),
                  TextButton(onPressed: _finish, child: Text(t('hike.finish'))),
                ]),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(children: [
          Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.cream, fontSize: 13)),
          FittedBox(
              child: BigText(value, size: 30, color: AppColors.cream)),
        ]),
      );
}

class _Action extends StatelessWidget {
  const _Action(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(children: [
            Icon(icon, color: AppColors.cream, size: 28),
            const SizedBox(height: 4),
            Text(label,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.cream)),
          ]),
        ),
      );
}

class _BatteryLine extends ConsumerWidget {
  const _BatteryLine(this.trip, this.now);
  final Trip trip;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final level = ref.watch(batteryLevelProvider).valueOrNull;
    if (level == null) return const SizedBox.shrink();
    final t = ref.watch(trProvider);
    final f = forecastBattery(level,
        startLevel: trip.startBattery,
        elapsed: now.difference(trip.startedAt));
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(
        t(level <= 20 ? 'battery.low' : 'battery.left',
            {'n': '$level', 'h': f.hoursLeft.toStringAsFixed(0)}),
        textAlign: TextAlign.center,
        style: TextStyle(
            fontSize: 13,
            color: level <= 20 ? AppColors.warning : AppColors.cream),
      ),
    );
  }
}

/// Shown once, when it is time to turn around.
class TurnBackView extends ConsumerWidget {
  const TurnBackView({
    super.key,
    required this.forecast,
    required this.onTurnBack,
    required this.onContinue,
  });

  final ReturnForecast forecast;
  final VoidCallback onTurnBack;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final back = formatClock(forecast.back);
    return Theme(
      data: AppTheme.dark,
      child: Scaffold(
        backgroundColor: const Color(0xFF0D0C1B),
        body: Stack(fit: StackFit.expand, children: [
          Image.asset('assets/images/night.jpg',
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const SizedBox.shrink()),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerRight,
                      child: SosPill(
                          onPressed: () =>
                              openScreen(context, const SosScreen())),
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              BigText(t('turn.title'),
                                  size: 76, color: AppColors.cream),
                              const SizedBox(height: 18),
                              Text(
                                forecast.afterDark
                                    ? t('turn.dark', {'b': back})
                                    : t('turn.text', {
                                        'b': back,
                                        'r': formatClock(forecast.reserve),
                                      }),
                                style: const TextStyle(
                                    color: AppColors.cream, fontSize: 19),
                              ),
                            ]),
                      ),
                    ),
                    FilledButton.icon(
                      key: const Key('turn_back'),
                      style: FilledButton.styleFrom(
                          minimumSize: const Size(48, 80)),
                      onPressed: onTurnBack,
                      icon: const Icon(Icons.arrow_downward),
                      label: Text(t('turn.yes')),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                        onPressed: onContinue, child: Text(t('turn.no'))),
                  ]),
            ),
          ),
        ]),
      ),
    );
  }
}
