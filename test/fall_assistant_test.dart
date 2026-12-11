import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safetoo/core/widgets/ui.dart';
import 'package:safetoo/features/assistant/application/assistant_controller.dart';
import 'package:safetoo/features/assistant/domain/offline_guide.dart';
import 'package:safetoo/features/assistant/presentation/assistant_screen.dart';
import 'package:safetoo/features/mesh_network/domain/mesh_message.dart';
import 'package:safetoo/features/safe_fall/application/safe_fall_controller.dart';
import 'package:safetoo/features/safe_fall/domain/fall_detector.dart';
import 'package:safetoo/features/safe_fall/presentation/safe_fall_screens.dart';

import 'fakes.dart';

/// [g] in units of gravity, every 20 ms from [from] for [ms].
List<MotionSample> motionRun(int from, int ms, double Function(int t) g,
        {double gyro = 0}) =>
    [
      for (var t = from; t < from + ms; t += 20)
        MotionSample(t, 0, 0, g(t) * gravity, gyro),
    ];

bool feed(FallDetector d, List<MotionSample> samples) {
  var fired = false;
  for (final s in samples) {
    if (d.add(s)) fired = true;
  }
  return fired;
}

void main() {
  group('SafeFall detector', () {
    test('free fall, impact, then lying still is a possible fall', () {
      final d = FallDetector();
      expect(feed(d, motionRun(0, 1000, (_) => 1)), isFalse);
      expect(feed(d, motionRun(1000, 300, (_) => 0.2)), isFalse);
      expect(feed(d, motionRun(1300, 60, (_) => 3.2)), isFalse);
      expect(feed(d, motionRun(1360, 6000, (_) => 1.02)), isTrue);
    });

    test('a very hard impact counts without free fall', () {
      final d = FallDetector();
      expect(feed(d, [...motionRun(0, 40, (_) => 4), ...motionRun(40, 6000, (_) => 1)]),
          isTrue);
    });

    test('walking and running do not trigger', () {
      final d = FallDetector();
      expect(
          feed(d, motionRun(0, 60000, (t) => 1 + 0.6 * ((t ~/ 260).isEven ? 1 : -1))),
          isFalse);
    });

    test('getting up and walking on after a jolt cancels it', () {
      final d = FallDetector();
      final fired = feed(d, [
        ...motionRun(0, 300, (_) => 0.2),
        ...motionRun(300, 60, (_) => 3),
        ...motionRun(360, 15000, (t) => 1 + 0.5 * ((t ~/ 300).isEven ? 1 : -1)),
      ]);
      expect(fired, isFalse);
      expect(d.phase, FallPhase.watching);
    });

    test('a single knock without free fall is ignored', () {
      final d = FallDetector();
      expect(feed(d, [...motionRun(0, 40, (_) => 2.8), ...motionRun(40, 6000, (_) => 1)]),
          isFalse);
    });

    test('turning the phone counts as moving', () {
      final d = FallDetector();
      expect(
          feed(d, [
            ...motionRun(0, 40, (_) => 4),
            ...motionRun(40, 14000, (_) => 1, gyro: 2),
          ]),
          isFalse);
    });
  });

  group('SafeFall flow', () {
    testWidgets('test mode: countdown, then SafeMesh SOS and alarm',
        (tester) async {
      final fakes = Fakes();
      await pumpApp(tester, fakes, const MaterialApp(home: SafeFallPanel()));
      final container = ProviderScope.containerOf(
          tester.element(find.byType(SafeFallPanel)));
      expect(find.text('Включится, когда начнёте поход'), findsOneWidget);

      await tester.tap(find.byKey(const Key('fall_test')));
      await tester.pump();
      final alert = container.read(safeFallProvider).alert!;
      expect(alert.test, isTrue);
      expect(fakes.native.alarms, 1);

      openScreen(tester.element(find.byType(SafeFallPanel)),
          const FallAlertScreen());
      await settle(tester);
      expect(find.text('30'), findsOneWidget);
      expect(find.text('ТЕСТ'), findsOneWidget);
      expect(fakes.mesh.messages, isEmpty);

      await tester.pump(const Duration(seconds: 31));
      await settle(tester);
      final sos = fakes.mesh.messages.single;
      expect(sos.type, MeshType.sos);
      expect(sos.isTest, isTrue);
      expect(sos.text, contains('ТЕСТ'));
      // Nobody is connected: it waits, and that is what the screen says.
      expect(sos.status, DeliveryStatus.queued);
      expect(find.byKey(const Key('fall_sos_status')), findsOneWidget);
      expect(find.text('Ждёт соединения'), findsOneWidget);
      expect(fakes.native.alarms, greaterThan(1));

      await tester.tap(find.byKey(const Key('fall_stop_alarm')));
      await tester.pump();
      expect(container.read(safeFallProvider).alarmOn, isFalse);
      await tester.ensureVisible(find.byKey(const Key('fall_close')));
      await tester.tap(find.byKey(const Key('fall_close')));
      await settle(tester);
      expect(container.read(safeFallProvider).alert, isNull);
    });

    testWidgets('"I am fine" cancels without SOS', (tester) async {
      final fakes = Fakes();
      await pumpApp(tester, fakes, const MaterialApp(home: SafeFallPanel()));
      final container = ProviderScope.containerOf(
          tester.element(find.byType(SafeFallPanel)));
      container.read(safeFallProvider.notifier).simulate();
      openScreen(tester.element(find.byType(SafeFallPanel)),
          const FallAlertScreen());
      await settle(tester);
      await tester.tap(find.byKey(const Key('fall_ok')));
      await tester.pump(const Duration(seconds: 40));
      expect(fakes.mesh.messages, isEmpty);
      expect(container.read(safeFallProvider).alert, isNull);
      expect(container.read(safeFallProvider).alarmOn, isFalse);
    });

    testWidgets('the switch is saved', (tester) async {
      final fakes = Fakes();
      await pumpApp(tester, fakes, const MaterialApp(home: SafeFallPanel()));
      await tester.tap(find.byKey(const Key('fall_switch')));
      await settle(tester);
      expect(fakes.fallStore.on, isFalse);
      expect(find.text('Выключено'), findsOneWidget);
    });
  });

  group('SafeToo Assistant', () {
    test('offline topics are found in all three languages', () {
      expect(findTopic('Как перейти реку вброд?')!.id, 'river');
      expect(findTopic('Дарыядан кантип кечүү керек?')!.id, 'river');
      expect(findTopic('I have a headache at altitude')!.id, 'altitude');
      expect(findTopic('Где посмотреть карту?'), isNull);
      expect(findTopic('Какие номера МЧС?')!.id, 'numbers');
      for (final topic in guideTopics) {
        for (final lang in ['ru', 'ky', 'en']) {
          expect(topic.of(lang).trim(), isNotEmpty, reason: '${topic.id} $lang');
        }
      }
    });

    test('without a server it gives saved guidance, not an invented answer',
        () async {
      final fakes = Fakes();
      final c = ProviderContainer(overrides: fakes.overrides);
      addTearDown(c.dispose);
      await c.read(assistantProvider.notifier).ask('Что делать при грозе?');
      final last = c.read(assistantProvider).entries.last;
      expect(last.fromUser, isFalse);
      expect(last.source, AnswerSource.offline);
      expect(last.text, contains('Сервер ассистента не настроен'));
      expect(last.text, contains('гребн'));
      expect(fakes.assistant.lastContext, isNull);

      await c.read(assistantProvider.notifier).ask('Сколько стоит такси?');
      expect(c.read(assistantProvider).entries.last.text,
          contains('сохранённой инструкции нет'));
    });

    test('online it sends the route, SafeRisk and profile, but no personal data',
        () async {
      final fakes = Fakes()..online = true;
      fakes.crowd.url = 'http://10.0.0.2:8000';
      final c = ProviderContainer(overrides: fakes.overrides);
      addTearDown(c.dispose);
      c.read(assistantRouteProvider.notifier).state = 'ala_archa';
      await c.read(assistantProvider.notifier).ask('Опасно ли сегодня?');
      final last = c.read(assistantProvider).entries.last;
      expect(last.source, AnswerSource.online);
      expect(last.text, 'Ответ ассистента');
      final ctx = fakes.assistant.lastContext!;
      expect((ctx['route']! as Map)['id'], 'ala_archa');
      expect(ctx['safe_risk'], isNotNull);
      expect(ctx['tourist'], isNotNull);
      final text = ctx.toString();
      expect(text, isNot(contains('passport')));
      expect(text, isNot(contains('contact_phone')));
      expect(fakes.assistant.lastLanguage, 'ru');
      expect(fakes.assistant.lastHistory!.last.text, 'Опасно ли сегодня?');

      // A server problem falls back to saved guidance.
      fakes.assistant.fail = const AssistantException(AssistantError.limit);
      await c.read(assistantProvider.notifier).ask('Признаки горной болезни');
      final again = c.read(assistantProvider).entries.last;
      expect(again.source, AnswerSource.offline);
      expect(again.text, contains('Слишком много вопросов'));
    });

    testWidgets('the chat screen answers a quick question', (tester) async {
      await pumpApp(tester, Fakes(), const MaterialApp(home: AssistantScreen()));
      await tester.tap(find.byKey(const Key('ai_q_lost')));
      await settle(tester);
      expect(find.text('Без интернета: сохранённая инструкция'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
