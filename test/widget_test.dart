import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safetoo/app.dart';
import 'package:safetoo/features/community/presentation/crowd_screen.dart';
import 'package:safetoo/features/emergency/presentation/sos_screen.dart';
import 'package:safetoo/features/marketplace/presentation/bookings_screen.dart';
import 'package:safetoo/features/mesh_network/domain/mesh_message.dart';
import 'package:safetoo/features/mesh_network/presentation/chat_screen.dart';
import 'package:safetoo/features/mesh_network/presentation/mesh_panel.dart';
import 'package:safetoo/features/navigation/presentation/hike_screen.dart';
import 'package:safetoo/features/packages/presentation/package_screen.dart';
import 'package:safetoo/features/risk_assessment/presentation/risk_screen.dart';
import 'package:safetoo/features/routes/presentation/route_detail_screen.dart';
import 'package:safetoo/features/safe_return/domain/safe_return.dart';

import 'fakes.dart';

void main() {
  testWidgets('a new tourist registers and gets into the app',
      (tester) async {
    final fakes = Fakes()..auth.session = null;
    await pumpApp(tester, fakes, const SafeTooApp());
    expect(find.text('Успей до темноты'), findsOneWidget);

    await tester.tap(find.byKey(const Key('welcome_register')));
    await settle(tester);

    // Nothing is created while the form is wrong.
    await tester.tap(find.byKey(const Key('auth_submit')));
    await settle(tester);
    expect(fakes.auth.session, isNull);

    await tester.enterText(find.byKey(const Key('auth_name')), 'Айбек');
    await tester.enterText(
        find.byKey(const Key('auth_login')), '+996 555 123 456');
    await tester.enterText(
        find.byKey(const Key('auth_password')), 'gory2026!');
    await tester.enterText(find.byKey(const Key('auth_repeat')), 'gory2026!');
    await tester.tap(find.byKey(const Key('auth_submit')));
    await settle(tester);

    expect(fakes.auth.session?.name, 'Айбек');
    expect(fakes.profile.stored.name, 'Айбек');
    expect(find.byKey(const Key('tab_0')), findsOneWidget);
  });

  testWidgets('a wrong password is reported', (tester) async {
    final fakes = Fakes()..auth.session = null;
    await pumpApp(tester, fakes, const SafeTooApp());
    await tester.tap(find.byKey(const Key('welcome_signin')));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('auth_login')), 'a@b.kg');
    await tester.enterText(
        find.byKey(const Key('auth_password')), 'password');
    await tester.tap(find.byKey(const Key('auth_submit')));
    await settle(tester);
    expect(find.text('Неверный логин или пароль'), findsOneWidget);
  });

  testWidgets('a guest can enter without an account', (tester) async {
    final fakes = Fakes()..auth.session = null;
    await pumpApp(tester, fakes, const SafeTooApp());
    await tester.tap(find.byKey(const Key('welcome_guest')));
    await settle(tester);
    expect(find.byKey(const Key('tab_0')), findsOneWidget);
  });

  testWidgets('home shows SOS and the offline status', (tester) async {
    await pumpApp(tester, Fakes(), const SafeTooApp());
    expect(find.byKey(const Key('home_sos')), findsOneWidget);
    expect(find.text('Нет интернета'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('all five tabs open', (tester) async {
    await pumpApp(tester, Fakes(), const SafeTooApp());
    for (final i in [1, 2, 3, 4, 0]) {
      await tester.tap(find.byKey(Key('tab_$i')));
      await settle(tester);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('a profile without a name is not saved', (tester) async {
    final fakes = Fakes();
    await pumpApp(tester, fakes, const SafeTooApp());
    await tester.tap(find.byKey(const Key('tab_4')));
    await settle(tester);

    await tester.ensureVisible(find.byKey(const Key('profile_save')));
    await tester.tap(find.byKey(const Key('profile_save')));
    await settle(tester);
    expect(fakes.profile.stored.isFilled, isFalse);

    await tester.ensureVisible(find.byKey(const Key('profile_name')));
    await tester.enterText(find.byKey(const Key('profile_name')), 'Айбек');
    await tester.ensureVisible(find.byKey(const Key('profile_save')));
    await tester.tap(find.byKey(const Key('profile_save')));
    await settle(tester);
    expect(fakes.profile.stored.name, 'Айбек');
  });

  testWidgets('Today shows Ala-Archa with its map and a start button',
      (tester) async {
    await pumpApp(tester, Fakes(), const SafeTooApp());
    expect(find.byKey(const Key('today_go')), findsOneWidget);
    expect(find.byKey(const Key('today_map')), findsOneWidget);
    expect(find.text('Ала-Арча (Ак-Сай)'), findsWidgets);
    expect(find.byKey(const Key('today_gear')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('equipment ticked in the profile is saved', (tester) async {
    final fakes = Fakes();
    await pumpApp(tester, fakes, const SafeTooApp());
    await tester.tap(find.byKey(const Key('tab_4')));
    await settle(tester);
    await tester.ensureVisible(find.byKey(const Key('gear_boots')));
    await tester.tap(find.byKey(const Key('gear_boots')));
    await settle(tester);
    expect(fakes.equipment.owned, contains('boots'));
    expect(tester.takeException(), isNull);
  });

  for (final id in ['ala_kul', 'jeti_oguz']) {
    testWidgets('the page of $id opens', (tester) async {
      await pumpApp(
          tester, Fakes(), MaterialApp(home: RouteDetailScreen(routeId: id)));
      expect(find.byKey(const Key('start_trip')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('risk screen shows the score and the disclaimer',
      (tester) async {
    await pumpApp(tester, Fakes(),
        const MaterialApp(home: RiskScreen(routeId: 'ala_kul')));
    expect(find.byKey(const Key('risk_level')), findsOneWidget);
    expect(find.textContaining('Это не вероятность'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a service can be added to and removed from the package',
      (tester) async {
    await pumpApp(tester, Fakes(),
        const MaterialApp(home: PackageScreen(routeId: 'ala_kul')));
    final row = find.byKey(const Key('service_guide'));
    bool guide() => tester.widget<SwitchListTile>(row).value;
    expect(guide(), isTrue);
    await tester.tap(row);
    await settle(tester);
    expect(guide(), isFalse);
  });

  testWidgets('SOS asks first, then saves a test message', (tester) async {
    final fakes = Fakes();
    await pumpApp(tester, fakes, const MaterialApp(home: SosScreen()));
    await tester.enterText(
        find.byKey(const Key('sos_description')), 'Сынган бут');
    await tester.tap(find.byKey(const Key('sos_button')));
    await settle(tester);
    expect(fakes.mesh.messages, isEmpty);
    await tester.tap(find.byKey(const Key('sos_confirm')));
    await settle(tester);
    expect(fakes.mesh.messages, hasLength(1));
    final m = fakes.mesh.messages.single;
    expect(m.isTest, isTrue);
    expect(m.text, contains('Сынган бут'));
    expect(m.status, DeliveryStatus.queued);
    expect(find.text('Тест сохранён на телефоне.'), findsOneWidget);
  });

  testWidgets('chat keeps a message until a phone connects', (tester) async {
    final fakes = Fakes();
    await pumpApp(tester, fakes, const MaterialApp(home: ChatScreen()));
    await tester.enterText(find.byKey(const Key('chat_input')), 'Салам');
    await tester.tap(find.byKey(const Key('send_text')));
    await settle(tester);
    expect(fakes.mesh.messages.single.text, 'Салам');
    expect(find.text('Салам'), findsOneWidget);
    expect(find.text('Ждёт соединения'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the SafeMesh dashboard turns on and shows the status',
      (tester) async {
    await pumpApp(tester, Fakes(), const MaterialApp(home: MeshScreen()));
    await tester.tap(find.byKey(const Key('mesh_switch')));
    await settle(tester);
    expect(find.text('SafeMesh включён'), findsOneWidget);
    expect(find.text('Рядом пока нет телефонов с включённым SafeMesh'),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('time to turn back can be accepted', (tester) async {
    var turned = false;
    final now = DateTime(2026, 7, 15, 18);
    await pumpApp(
        tester,
        Fakes(),
        MaterialApp(
          home: TurnBackView(
            forecast: forecastReturn(
                now: now,
                sunset: now.add(const Duration(hours: 2)),
                distanceBackKm: 5,
                climbBackM: 0),
            onTurnBack: () => turned = true,
            onContinue: () {},
          ),
        ),
        size: const Size(800, 1200));
    await tester.tap(find.byKey(const Key('turn_back')));
    expect(turned, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a booking is shown with the commission', (tester) async {
    final fakes = Fakes();
    await fakes.bookings.add('guide', DateTime(2026, 7, 15));
    await pumpApp(tester, fakes, const MaterialApp(home: BookingsScreen()));
    expect(find.textContaining('15.07.2026'), findsOneWidget);
    expect(find.text('800 сом'), findsOneWidget);
  });

  testWidgets('SafeMesh and SafeCrowd open', (tester) async {
    for (final screen in const <Widget>[MeshScreen(), CrowdScreen()]) {
      await pumpApp(tester, Fakes(), MaterialApp(home: screen));
      expect(tester.takeException(), isNull);
    }
  });
}
