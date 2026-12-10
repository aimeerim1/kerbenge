import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safetoo/app.dart';
import 'package:safetoo/features/emergency/presentation/sos_screen.dart';
import 'package:safetoo/features/packages/presentation/package_screen.dart';
import 'package:safetoo/features/risk_assessment/presentation/risk_screen.dart';

import 'fakes.dart';

void main() {
  testWidgets('home shows the greeting, SOS and the offline status',
      (tester) async {
    await pumpApp(tester, Fakes(), const SafeTooApp());
    expect(find.text('Здравствуйте!'), findsOneWidget);
    expect(find.byKey(const Key('home_sos')), findsOneWidget);
    expect(find.text('Нет интернета'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('all five tabs open', (tester) async {
    await pumpApp(tester, Fakes(), const SafeTooApp());
    for (final icon in [
      Icons.explore_outlined,
      Icons.shield_outlined,
      Icons.storefront_outlined,
      Icons.person_outline,
      Icons.home_outlined,
    ]) {
      await tester.tap(find.descendant(
          of: find.byType(NavigationBar), matching: find.byIcon(icon)));
      await settle(tester);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('a profile without a name is not saved', (tester) async {
    final fakes = Fakes();
    await pumpApp(tester, fakes, const SafeTooApp());
    await tester.tap(find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byIcon(Icons.person_outline)));
    await settle(tester);

    await tester.tap(find.byKey(const Key('profile_save')));
    await settle(tester);
    expect(fakes.profile.stored.isFilled, isFalse);

    await tester.enterText(find.byKey(const Key('profile_name')), 'Айбек');
    await tester.tap(find.byKey(const Key('profile_save')));
    await settle(tester);
    expect(fakes.profile.stored.name, 'Айбек');
  });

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
    bool guide() => tester
        .widget<SwitchListTile>(find.byKey(const Key('service_guide')))
        .value;
    expect(guide(), isTrue);
    await tester.tap(find.byKey(const Key('service_guide')));
    await settle(tester);
    expect(guide(), isFalse);
  });

  testWidgets('SOS saves a test and says that nobody has received it',
      (tester) async {
    final fakes = Fakes();
    await pumpApp(tester, fakes, const MaterialApp(home: SosScreen()));
    await tester.tap(find.byKey(const Key('sos_button')));
    await settle(tester);
    expect(fakes.sos.messages, hasLength(1));
    expect(find.text('Тест сохранён на телефоне. Никому не отправлен.'),
        findsOneWidget);
  });
}
