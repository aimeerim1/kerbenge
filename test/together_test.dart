import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safetoo/features/community/data/hazard_reports.dart';
import 'package:safetoo/features/profile/domain/tourist_profile.dart';
import 'package:safetoo/features/risk_assessment/domain/risk_engine.dart';
import 'package:safetoo/features/together/application/together_providers.dart';
import 'package:safetoo/features/together/data/together_api.dart';
import 'package:safetoo/features/together/domain/group_trip.dart';
import 'package:safetoo/features/together/presentation/together_screens.dart';

import 'fakes.dart';

const ownerId = '11111111-1111-4111-8111-111111111111';
const hikerId = '22222222-2222-4222-8222-222222222222';

NewTrip newTrip({String id = 'trip-0001', DateTime? start}) => NewTrip(
      id: id,
      routeId: 'ala_archa',
      startAt: start ?? DateTime.now().add(const Duration(days: 1)),
      turnAt: (start ?? DateTime.now().add(const Duration(days: 1)))
          .add(const Duration(hours: 4)),
      meetPoint: 'Alplager gate',
      pace: 'medium',
      minExperience: 'beginner',
      maxPeople: 4,
      name: 'Aibek',
      experience: 'experienced',
      hikes: 12,
      phone: '+996 555 123 456',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Бирге rules', () {
    test('members who are not back are listed only after the expected time',
        () {
      final start = DateTime.now().subtract(const Duration(hours: 10));
      final g = GroupTrip(
        id: 'trip-0001',
        routeId: 'ala_archa',
        startAt: start,
        turnAt: start.add(const Duration(hours: 4)),
        meetPoint: 'gate',
        pace: 'medium',
        minExperience: 'beginner',
        maxPeople: 4,
        going: 2,
        ownerName: 'Aibek',
        status: 'OPEN',
        members: [
          TripMember(
              userId: ownerId,
              name: 'Aibek',
              experience: 'experienced',
              hikes: 3,
              status: MemberStatus.approved,
              backAt: DateTime.now()),
          const TripMember(
              userId: hikerId,
              name: 'Aida',
              experience: 'beginner',
              hikes: 0,
              status: MemberStatus.approved),
          const TripMember(
              userId: 'x',
              name: 'Asel',
              experience: 'beginner',
              hikes: 0,
              status: MemberStatus.requested),
        ],
      );
      expect(g.notBack(DateTime.now()).map((m) => m.name), ['Aida']);
      expect(g.notBack(start.add(const Duration(hours: 5))), isEmpty);
      final again = GroupTrip.fromJson(
          Map<String, dynamic>.from(g.toJson()));
      expect(again.members.length, 3);
      expect(again.turnAt, isNotNull);
    });

    test('SafeRisk suggests a group to people who go alone', () {
      RiskAssessment run(int group) => const RiskEngine().assess(RiskInput(
            route: routeById('ala_archa'),
            profile: TouristProfile(groupSize: group),
            ownedEquipment: const {},
            now: DateTime.now(),
          ));
      expect(run(1).recommendations.map((n) => n.key), contains('rec.together'));
      expect(run(3).recommendations.map((n) => n.key),
          isNot(contains('rec.together')));
    });
  });

  group('Бирге flow', () {
    test('create, request, approve, phones, check-in, and offline copy',
        () async {
      final server = FakeTogetherServer();
      final a = Fakes(ownerId)..together = server;
      final b = Fakes(hikerId)..together = server;
      a.crowd.url = 'http://10.0.0.2:8000';
      b.crowd.url = 'http://10.0.0.2:8000';
      final phoneA = ProviderContainer(overrides: a.overrides);
      final phoneB = ProviderContainer(overrides: b.overrides);
      addTearDown(phoneA.dispose);
      addTearDown(phoneB.dispose);

      final g = await phoneA.read(togetherActionsProvider).create(newTrip());
      expect(g.isOwner, isTrue);
      expect(a.togetherCache.values['my_phone'], '+996 555 123 456');

      final seen = await phoneB.read(groupTripProvider('trip-0001').future);
      expect(seen.members.every((m) => m.phone == null), isTrue);
      final asked = await phoneB.read(togetherActionsProvider).join('trip-0001',
          name: 'Aida',
          experience: 'beginner',
          hikes: 0,
          phone: '+996700000000',
          message: 'Hi',
          adult: true);
      expect(asked.myStatus, MemberStatus.requested);
      // Once asked, the group is kept on the phone.
      expect(b.togetherCache.values.keys.where((k) => k.startsWith('trip_')),
          isNotEmpty);

      final mine = await phoneA.read(groupTripProvider('trip-0001').future);
      expect(mine.requests, 1);
      await phoneA.read(togetherActionsProvider).decide('trip-0001', hikerId, true);

      final inside = await phoneB.read(togetherActionsProvider)
          .checkIn('trip-0001', back: true);
      expect(inside.inside, isTrue);
      expect({for (final m in inside.members) m.name: m.phone}['Aibek'],
          '+996 555 123 456');

      await phoneB.read(togetherActionsProvider).say('trip-0001', 'See you');
      final chat = await phoneA.read(tripMessagesProvider('trip-0001').future);
      expect(chat.single.text, 'See you');

      // In the mountains, without internet: the saved copy.
      server.online = false;
      phoneB.invalidate(groupTripProvider('trip-0001'));
      final offline = await phoneB.read(groupTripProvider('trip-0001').future);
      expect(offline.fromCache, isTrue);
      expect({for (final m in offline.members) m.name: m.phone}['Aibek'],
          '+996 555 123 456');
    });

    test('without a server it says so', () async {
      final f = Fakes();
      final c = ProviderContainer(overrides: f.overrides);
      addTearDown(c.dispose);
      await expectLater(
          c.read(groupTripsProvider(null).future),
          throwsA(isA<TogetherException>()
              .having((e) => e.error, 'error', TogetherError.notConfigured)));
    });
  });

  group('Бирге screens', () {
    testWidgets('list shows the server hint without a server', (tester) async {
      await pumpApp(tester, Fakes(), const MaterialApp(home: TogetherScreen()));
      expect(find.textContaining('Укажите адрес сервера'), findsOneWidget);
      expect(find.byKey(const Key('tg_create')), findsOneWidget);
    });

    testWidgets('asking to join from the group page', (tester) async {
      final f = Fakes(hikerId);
      f.crowd.url = 'http://10.0.0.2:8000';
      f.profile.stored = const TouristProfile(name: 'Aida', age: 25);
      await f.together.create(
          'http://x', const CrowdIdentity(ownerId, 'token-owner'), newTrip());
      await pumpApp(tester, f,
          const MaterialApp(home: TripDetailScreen(tripId: 'trip-0001')));
      expect(find.text('Alplager gate'), findsOneWidget);
      await tester.tap(find.byKey(const Key('tg_join')));
      await settle(tester);
      await tester.enterText(
          find.byKey(const Key('tg_join_phone')), '+996700000000');
      await tester.tap(find.byKey(const Key('tg_join_send')));
      await settle(tester);
      expect(f.together.members['trip-0001']![hikerId]!['status'], 'REQUESTED');
      expect(f.together.members['trip-0001']![hikerId]!['name'], 'Aida');
      expect(tester.takeException(), isNull);
    });
  });
}
