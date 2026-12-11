import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safetoo/core/location/location_service.dart';
import 'package:safetoo/core/widgets/ornament_art.dart';
import 'package:safetoo/features/community/application/crowd_sync.dart';
import 'package:safetoo/features/community/data/crowd_api.dart';
import 'package:safetoo/features/community/data/hazard_reports.dart';
import 'package:safetoo/features/community/domain/hazard.dart';
import 'package:safetoo/features/community/presentation/crowd_screen.dart';
import 'package:safetoo/features/community/presentation/hazard_details.dart';
import 'package:safetoo/features/community/presentation/hazard_form.dart';
import 'package:safetoo/features/community/presentation/my_reports_screen.dart';
import 'package:safetoo/features/navigation/domain/trip.dart';
import 'package:safetoo/core/widgets/ui.dart';
import 'package:safetoo/features/profile/domain/climber.dart';
import 'package:safetoo/features/profile/domain/tourist_profile.dart';
import 'package:safetoo/features/profile/presentation/progress_screens.dart';
import 'package:safetoo/features/risk_assessment/domain/risk_engine.dart';

import 'fakes.dart';

class _HereLocation extends FakeLocationService {
  @override
  Future<LocationFix> current() async => LocationFix(
      lat: 42.548, lng: 74.51, accuracyM: 9, time: DateTime.now());
}

HazardReport _report({
  String id = 'aaaaaaaa-1111',
  double lat = 42.548,
  double lng = 74.51,
  Severity severity = Severity.high,
  Verification verification = Verification.unverified,
  int daysAgo = 0,
  bool demo = false,
  bool mine = false,
}) {
  final at = DateTime.now().subtract(Duration(days: daysAgo));
  return HazardReport(
    id: id,
    userId: mine ? 'me' : 'someone',
    category: HazardCategory.rockfall,
    severity: severity,
    description: id,
    lat: lat,
    lng: lng,
    createdAt: at,
    updatedAt: at,
    verification: verification,
    isDemo: demo,
    mine: mine,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime.now();

  group('SafeCrowd rules', () {
    final route = routeById('ala_archa');

    test('distance to the route line', () {
      expect(distanceToRouteM(42.548, 74.51, route), lessThan(5));
      expect(distanceToRouteM(42.556, 74.4955, route), lessThan(60));
      expect(distanceToRouteM(42.7, 74.9, route), greaterThan(10000));
    });

    test('only active, fresh and near reports count for a route', () {
      final near = hazardsNear(route, [
        _report(id: 'near-0001'),
        _report(id: 'far-00001', lat: 42.7),
        _report(id: 'gone-0001', verification: Verification.resolved),
        _report(id: 'old-00001', daysAgo: 40),
        _report(id: 'oldok-001', daysAgo: 40, verification: Verification.verified),
      ], now);
      expect(near.map((h) => h.report.id), ['near-0001', 'oldok-001']);
    });

    test('filters by category, date, status and examples', () {
      final r = _report(daysAgo: 3);
      expect(const HazardFilter().accepts(r, now), isTrue);
      expect(const HazardFilter(maxAgeDays: 1).accepts(r, now), isFalse);
      expect(const HazardFilter(categories: {HazardCategory.ice}).accepts(r, now), isFalse);
      expect(const HazardFilter(statuses: {Verification.verified}).accepts(r, now), isFalse);
      expect(const HazardFilter(showDemo: false).accepts(_report(demo: true), now), isFalse);
      expect(const HazardFilter().accepts(_report(verification: Verification.resolved), now),
          isFalse);
    });

    test('the server status is read, the client never sends one', () {
      final r = _report(verification: Verification.verified);
      expect(r.toCreateJson().containsKey('verification_status'), isFalse);
      expect(r.toCreateJson()['category'], 'ROCKFALL');
      expect(verificationOf('COMMUNITY_CONFIRMED'), Verification.communityConfirmed);
      expect(verificationOf('nonsense'), Verification.unverified);
    });
  });

  group('SafeCrowd sync', () {
    Future<void> settleSync() => Future<void>.delayed(const Duration(milliseconds: 20));

    test('offline first: save, queue, send once, others see and confirm', () async {
      final server = FakeCrowdServer();
      final a = Fakes('11111111-1111-4111-8111-111111111111', server);
      final b = Fakes('22222222-2222-4222-8222-222222222222', server);
      final phoneA = ProviderContainer(overrides: a.overrides);
      final phoneB = ProviderContainer(overrides: b.overrides);
      addTearDown(phoneA.dispose);
      addTearDown(phoneB.dispose);
      final syncA = phoneA.read(crowdSyncProvider.notifier);
      final syncB = phoneB.read(crowdSyncProvider.notifier);
      await settleSync();

      // No server yet: the report stays on the phone and is not faked.
      final first = await syncA.report(
          category: HazardCategory.bridge,
          severity: Severity.high,
          description: 'Bridge is gone',
          lat: 42.548,
          lng: 74.51,
          accuracyM: 7);
      await settleSync();
      expect(a.crowd.rows[first.id]!.sync, SyncStatus.pending);
      expect(phoneA.read(crowdSyncProvider).error, CrowdError.notConfigured);
      expect(server.reports, isEmpty);
      expect(first.routeId, isNull);

      // Server set but no internet: still waiting.
      server.online = false;
      await syncA.setServerUrl('http://10.0.0.2:8000');
      await syncA.report(
          category: HazardCategory.ice,
          severity: Severity.low,
          description: 'Ice in the morning',
          lat: 42.53,
          lng: 74.53,
          photo: null);
      await settleSync();
      expect(a.crowd.byText('Ice in the morning').sync, SyncStatus.pending);
      expect(phoneA.read(crowdSyncProvider).error, CrowdError.unreachable);
      expect(server.reports, isEmpty);

      // The internet is back.
      server.online = true;
      await syncA.sync();
      expect(server.reports, hasLength(2));
      expect(a.crowd.rows.values.every((r) => r.sync == SyncStatus.synced), isTrue);
      expect(phoneA.read(crowdSyncProvider).lastUpdate, isNotNull);

      // Sending again does not make a copy.
      await a.crowd.setSync(first.id, SyncStatus.pending);
      await syncA.sync();
      expect(server.reports, hasLength(2));
      expect(a.crowd.rows, hasLength(2));

      // Another tourist sees them and confirms one.
      await syncB.setServerUrl('http://10.0.0.2:8000');
      final seen = b.crowd.byText('Bridge is gone');
      expect(seen.mine, isFalse);
      expect(seen.verification, Verification.unverified);
      expect(await syncB.vote(seen, Vote.confirm), isTrue);
      expect(b.crowd.byText('Bridge is gone').confirmations, 1);
      expect(b.crowd.byText('Bridge is gone').myVote, Vote.confirm);
      expect(b.crowd.byText('Bridge is gone').voteSync, SyncStatus.synced);

      // The author cannot vote on their own report.
      expect(await syncA.vote(a.crowd.byText('Bridge is gone'), Vote.confirm), isFalse);

      // Two more people: community confirmed, seen by the author too.
      for (final id in ['33333333-3333-4333-8333-333333333333', '44444444-4444-4444-8444-444444444444']) {
        final c = Fakes(id, server);
        final phone = ProviderContainer(overrides: c.overrides);
        addTearDown(phone.dispose);
        await phone.read(crowdSyncProvider.notifier).setServerUrl('http://10.0.0.2:8000');
        await phone.read(crowdSyncProvider.notifier).vote(c.crowd.byText('Bridge is gone'), Vote.confirm);
      }
      await syncA.sync();
      expect(a.crowd.byText('Bridge is gone').verification, Verification.communityConfirmed);
      expect(a.crowd.byText('Bridge is gone').confirmations, 3);
      expect(server.reports, hasLength(2));
    });

    test('a refused report fails and waits for a manual retry', () async {
      final server = FakeCrowdServer();
      final a = Fakes('55555555-5555-4555-8555-555555555555', server);
      final phone = ProviderContainer(overrides: a.overrides);
      addTearDown(phone.dispose);
      final sync = phone.read(crowdSyncProvider.notifier);
      await settleSync();
      final r = await sync.report(
          category: HazardCategory.trail,
          severity: Severity.medium,
          description: 'Washed out',
          lat: 42.5,
          lng: 74.5);
      // Someone else already used this id on the server.
      server.reports[r.id] = {...r.toCreateJson(), 'user_id': 'other', 'updated_at': r.createdAt.toUtc().toIso8601String()};
      await sync.setServerUrl('http://10.0.0.2:8000');
      expect(a.crowd.rows[r.id]!.sync, SyncStatus.failed);
      expect(a.crowd.rows[r.id]!.syncError, contains('409'));
      await sync.sync();
      expect(a.crowd.rows[r.id]!.sync, SyncStatus.failed);
      server.reports.remove(r.id);
      await sync.retry(r.id);
      expect(a.crowd.rows[r.id]!.sync, SyncStatus.synced);
    });
  });

  group('SafeRisk and SafeCrowd', () {
    test('confirmed nearby hazards raise the risk; examples do not', () {
      final route = routeById('ala_archa');
      RiskAssessment run(List<NearbyHazard> h) => const RiskEngine().assess(RiskInput(
            route: route,
            profile: TouristProfile.empty,
            ownedEquipment: const {},
            now: now,
            hazards: h,
          ));
      final base = run(const []);
      final confirmed = run([
        NearbyHazard(_report(verification: Verification.communityConfirmed), 20),
      ]);
      final demo = run([NearbyHazard(_report(demo: true), 20)]);
      expect(confirmed.score, greaterThan(base.score));
      expect(confirmed.criticalWarnings.map((n) => n.key), contains('crit.crowd'));
      expect(demo.score, base.score);
      expect(demo.criticalWarnings.map((n) => n.key), isNot(contains('crit.crowd')));
      expect(RiskEngine.crowdRisk([
        for (var i = 0; i < 10; i++) NearbyHazard(_report(), 10),
      ], now), 40);
    });
  });

  group('climber card', () {
    TripSummary trip(String route, double km, double? top) =>
        TripSummary('t$route$km', route, now, km * 1000, maxAltitudeM: top);

    test('stats, level and awards', () {
      final none = ClimberStats.from(const []);
      expect(levelOf(none).id, 'etek');
      expect(nextAward(none), isNotNull);

      final s = ClimberStats.from([
        trip('ala_archa', 14, 3320),
        trip('ala_kul', 30, 3920.4),
        trip('ala_kul', 17, null),
        trip('jeti_oguz', 1, 2400),
      ], hasContact: true);
      expect(s.hikes, 4);
      expect(s.routes, 3);
      expect(s.km, closeTo(62, 0.01));
      expect(s.highestM, 3920);
      expect(s.highestRouteId, 'ala_kul');
      expect(levelOf(s).id, 'ashuu');
      expect(nextLevel(s)!.id, 'choku');
      final earned = {for (final a in awards) if (a.earned(s)) a.id};
      expect(earned, {'first', 'contact', 'alt3000', 'alt3500', 'km50'});
      expect(nextAward(s)!.id, 'alt4000');
      expect(sosIdOf('a3f109c2-1111-4111-8111-111111111111'), 'A3F1 09C2');
    });

    test('a high summit alone does not give a level', () {
      final s = ClimberStats.from([trip('kel_suu', 5, 4100)]);
      expect(levelOf(s).id, 'jailoo');
    });
  });

  group('screens', () {
    testWidgets('the hazard map shows filters, status and the report button',
        (tester) async {
      final fakes = Fakes();
      fakes.crowd.rows['demo-1'] = demoHazards(DateTime.now()).first;
      await pumpApp(tester, fakes, const MaterialApp(home: CrowdScreen()));
      expect(find.byKey(const Key('report_hazard')), findsOneWidget);
      expect(find.byKey(const Key('hazard_filters')), findsOneWidget);
      expect(find.text('Сервер не указан: данные только на телефоне'), findsOneWidget);
      expect(find.byType(DemoBadge), findsWidgets);
      await tester.tap(find.byKey(const Key('hazard_filters')));
      await settle(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a report is checked, then saved on the phone', (tester) async {
      final fakes = Fakes();
      await pumpApp(
          tester,
          fakes,
          ProviderScope(
            overrides: [locationServiceProvider.overrideWithValue(_HereLocation())],
            child: MaterialApp(
              home: Builder(
                builder: (context) => TextButton(
                  key: const Key('open_form'),
                  onPressed: () => openScreen(context, const HazardForm()),
                  child: const Text('open'),
                ),
              ),
            ),
          ));
      await tester.tap(find.byKey(const Key('open_form')));
      await settle(tester);
      expect(find.text('42.54800, 74.51000'), findsOneWidget);
      await tester.tap(find.byKey(const Key('hazard_send')));
      await settle(tester);
      expect(fakes.crowd.rows, isEmpty); // no category yet
      await tester.tap(find.byKey(const Key('cat_rockfall')));
      await tester.enterText(find.byKey(const Key('hazard_text')), 'Камни');
      await tester.tap(find.byKey(const Key('hazard_send')));
      await settle(tester);
      expect(find.byKey(const Key('hazard_confirm')), findsOneWidget);
      await tester.tap(find.byKey(const Key('hazard_confirm')));
      await settle(tester);
      final r = fakes.crowd.byText('Камни');
      expect(r.category, HazardCategory.rockfall);
      expect(r.sync, SyncStatus.pending);
      expect(r.accuracyM, 9);
      expect(r.routeId, 'ala_archa');
    });

    testWidgets('someone else\'s report can be confirmed', (tester) async {
      final fakes = Fakes();
      final other = _report(id: 'other-report-1');
      fakes.server.reports[other.id] = {
        ...other.toCreateJson(),
        'user_id': 'someone',
        'updated_at': other.createdAt.toUtc().toIso8601String(),
      };
      fakes.crowd.url = 'http://10.0.0.2:8000';
      fakes.crowd.rows[other.id] = other.copyWith(sync: SyncStatus.synced);
      await pumpApp(tester, fakes,
          const MaterialApp(home: HazardDetailsScreen(reportId: 'other-report-1')));
      await tester.ensureVisible(find.byKey(const Key('vote_confirm')));
      await tester.tap(find.byKey(const Key('vote_confirm')));
      await settle(tester);
      expect(fakes.server.votes['other-report-1']!.values, ['confirm']);
      expect(fakes.crowd.rows['other-report-1']!.confirmations, 1);
      expect(find.text('Подтверждений: 1 из 3'), findsOneWidget);
    });

    testWidgets('my reports show the queue', (tester) async {
      final fakes = Fakes();
      fakes.crowd.rows['mine-00001'] = _report(id: 'mine-00001', mine: true);
      await pumpApp(tester, fakes, const MaterialApp(home: MyReportsScreen()));
      expect(find.text('Ждёт отправки'), findsOneWidget);
      expect(find.byKey(const Key('send_all')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the level and awards screens draw', (tester) async {
      final fakes = Fakes()
        ..trips = [TripSummary('t1', 'ala_kul', now, 30000, maxAltitudeM: 3600)];
      await pumpApp(tester, fakes, const MaterialApp(home: LevelScreen()));
      expect(find.byKey(const Key('level_next')), findsOneWidget);
      expect(find.byType(OrnamentMountain), findsOneWidget);
      await tester.tap(find.byKey(const Key('open_awards')));
      await settle(tester);
      expect(find.byKey(const Key('award_alt3500')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
