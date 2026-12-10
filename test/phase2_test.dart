import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safetoo/core/utils/geo.dart';
import 'package:safetoo/features/authentication/data/auth.dart';
import 'package:safetoo/features/battery/domain/safe_battery.dart';
import 'package:safetoo/features/emergency/data/sos_repository.dart';
import 'package:safetoo/features/mesh_network/application/mesh_controller.dart';
import 'package:safetoo/features/mesh_network/domain/mesh_message.dart';
import 'package:safetoo/features/navigation/domain/trip.dart';
import 'package:safetoo/features/safe_return/domain/safe_return.dart';

import 'fakes.dart';

void main() {
  group('Sun', () {
    void near(DateTime a, DateTime b, int minutes) => expect(
        a.difference(b).inMinutes.abs(), lessThanOrEqualTo(minutes),
        reason: '$a');

    test('equinox in Bishkek: the day is about 12 hours long', () {
      final s = sunTimes(42.87, 74.59, DateTime.utc(2026, 3, 20, 6))!;
      expect(s.sunset.difference(s.sunrise).inMinutes, inInclusiveRange(720, 738));
      // Solar noon is at 12:00 UTC minus 4 h 58 min of longitude, plus the
      // equation of time of about 7.5 minutes.
      final noon = s.sunrise.add(s.sunset.difference(s.sunrise) ~/ 2);
      near(noon, DateTime.utc(2026, 3, 20, 7, 9), 3);
    });

    test('summer days are longer than winter days', () {
      Duration day(int month) {
        final s = sunTimes(42.87, 74.59, DateTime.utc(2026, month, 21, 6))!;
        return s.sunset.difference(s.sunrise);
      }

      expect(day(6).inMinutes, inInclusiveRange(905, 935));
      expect(day(12).inMinutes, inInclusiveRange(535, 565));
    });

    test('daylight moves to tomorrow after sunset', () {
      final evening = DateTime.utc(2026, 7, 15, 18);
      final d = nextDaylight(42.5, 78.4, evening)!;
      expect(d.now, isFalse);
      expect(d.start.isAfter(evening), isTrue);
      expect(d.sunset.isAfter(d.start), isTrue);
      expect(nextDaylight(42.5, 78.4, DateTime.utc(2026, 7, 15, 6))!.now,
          isTrue);
    });
  });

  group('SafeReturn', () {
    final now = DateTime(2026, 7, 15, 14);
    final sunset = DateTime(2026, 7, 15, 20);

    test('7 km at 3.5 km/h is two hours', () {
      final f = forecastReturn(
          now: now, sunset: sunset, distanceBackKm: 7, climbBackM: 0);
      expect(f.back, const Duration(hours: 2));
      expect(f.home, DateTime(2026, 7, 15, 16));
      expect(f.reserve, const Duration(hours: 4));
      expect(f.turnBy, DateTime(2026, 7, 15, 17, 30));
      expect(f.afterDark, isFalse);
    });

    test('climbing on the way back takes extra time', () {
      final f = forecastReturn(
          now: now, sunset: sunset, distanceBackKm: 7, climbBackM: 500);
      expect(f.back, const Duration(hours: 3));
    });

    test('returning after sunset is detected', () {
      final f = forecastReturn(
          now: DateTime(2026, 7, 15, 19),
          sunset: sunset,
          distanceBackKm: 7,
          climbBackM: 0);
      expect(f.afterDark, isTrue);
    });

    test('an absurd speed is limited', () {
      Duration back(double v) => forecastReturn(
              now: now,
              sunset: sunset,
              distanceBackKm: 9,
              climbBackM: 0,
              measuredSpeedKmh: v)
          .back;
      expect(back(40), const Duration(hours: 2));
      expect(back(0.01), const Duration(hours: 6));
    });

    test('a day plan leaves a reserve', () {
      final plan = DayPlan(routeById('konorchek'), DateTime(2026, 7, 15, 8),
          DateTime(2026, 7, 15, 20));
      expect(plan.total, const Duration(hours: 2, minutes: 30));
      expect(plan.inTime, isTrue);
      expect(plan.latestStart, DateTime(2026, 7, 15, 17));
    });
  });

  group('Trip', () {
    final t0 = DateTime(2026, 7, 15, 8);
    // One step north is about 111 m.
    TrackPoint at(int i, {double acc = 5, double? alt, double east = 0}) =>
        TrackPoint(
            lat: 42 + i * 0.001,
            lng: 78 + east,
            time: t0.add(Duration(minutes: 2 * i)),
            accuracyM: acc,
            altitudeM: alt);
    Trip walk(int n) {
      var t = Trip(id: 'x', routeId: 'konorchek', startedAt: t0);
      for (var i = 0; i < n; i++) {
        t = t.add(at(i));
      }
      return t;
    }

    test('measures the distance', () {
      expect(walk(11).distanceM, closeTo(1112, 5));
    });

    test('ignores inaccurate points, jumps and pauses', () {
      final t = walk(3);
      expect(t.add(at(3, acc: 90)), same(t));
      expect(
          t.add(TrackPoint(
              lat: 43, lng: 78, time: t.last!.time, accuracyM: 5)).distanceM,
          greaterThan(t.distanceM),
          reason: 'equal times cannot be checked');
      expect(
          t.add(TrackPoint(
              lat: 43,
              lng: 78,
              time: t.last!.time.add(const Duration(seconds: 10)),
              accuracyM: 5)),
          same(t));
      final paused = t.copyWith(paused: true);
      expect(paused.add(at(3)), same(paused));
    });

    test('the way back gets shorter and a deviation is noticed', () {
      var t = walk(11);
      t = t.copyWith(turnIndex: t.points.length);
      expect(t.remainingBackM, closeTo(1112, 5));
      t = t.add(TrackPoint(
          lat: 42.005,
          lng: 78,
          time: t0.add(const Duration(minutes: 40)),
          accuracyM: 5));
      expect(t.remainingBackM, closeTo(556, 5));
      expect(t.deviated, isFalse);
      t = t.add(TrackPoint(
          lat: 42.005,
          lng: 78.002,
          time: t0.add(const Duration(minutes: 45)),
          accuracyM: 5));
      expect(t.deviationM, closeTo(165, 5));
      expect(t.deviated, isTrue);
    });

    test('descents of the way out become climbs of the way back', () {
      var t = Trip(id: 'x', routeId: 'konorchek', startedAt: t0);
      final alt = [1000.0, 1100.0, 1050.0, 1200.0];
      for (var i = 0; i < alt.length; i++) {
        t = t.add(at(i, alt: alt[i]));
      }
      expect(t.climbBackM, closeTo(50, 0.1));
    });
  });

  group('SafeBattery', () {
    test('default model', () {
      final f = forecastBattery(80);
      expect(f.hoursLeft, 10);
      expect(f.enoughFor(9), isTrue);
      expect(f.enoughFor(9.5), isFalse);
    });

    test('measured drain replaces the default', () {
      final f = forecastBattery(80,
          startLevel: 100, elapsed: const Duration(hours: 1));
      expect(f.hoursLeft, 4);
    });
  });

  group('Accounts', () {
    test('logins are validated and normalized', () {
      expect(isValidLogin('a@b.kg'), isTrue);
      expect(isValidLogin('+996 (555) 12-34-56'), isTrue);
      expect(isValidLogin('abc'), isFalse);
      expect(isValidLogin('12345'), isFalse);
      expect(normalizeLogin(' A@B.kg '), 'a@b.kg');
      expect(normalizeLogin('+996 555 123456'), '+996555123456');
    });

    test('PBKDF2 matches the published test vector', () {
      // PBKDF2-HMAC-SHA256, password "password", salt "salt", 2 rounds.
      final hash = pbkdf2('password', utf8.encode('salt'), 2)
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join();
      expect(hash,
          'ae4d0c95af6b46d32d0adff928f06dd02a303f8ef3c251dfd6e2d85a95474c43');
    });
  });

  group('SafeMesh', () {
    final now = DateTime.now();
    SosMessage make({int hops = 0, DateTime? expires}) => SosMessage(
        id: 'ab' * 16,
        senderId: 'c' * 32,
        type: 'injury',
        time: now,
        status: statusCreated,
        expires: expires ?? now.add(const Duration(hours: 24)),
        text: 'TEST',
        lat: 42.1,
        lng: 78.2,
        hops: hops);

    test('a message survives the trip', () {
      final p = decodePacket(encodeSos(make()), now) as SosPacket;
      expect(p.message.id, 'ab' * 16);
      expect(p.message.lat, 42.1);
      expect(p.message.hops, 1);
      expect(p.message.incoming, isTrue);
    });

    test('bad, expired and endless messages are dropped', () {
      for (final bad in ['', '{}', '[]', 'x', '{"kind":"sos"}']) {
        expect(decodePacket(bad, now), isNull);
      }
      expect(
          decodePacket(
              encodeSos(make(expires: now.subtract(const Duration(hours: 1)))),
              now),
          isNull);
      expect(decodePacket(encodeSos(make(hops: maxHops)), now), isNull);
    });

    test('two phones: delivery, confirmation, no duplicates', () async {
      final a = Fakes();
      final b = Fakes('b' * 32);
      a.native.other = b.native;
      b.native.other = a.native;

      final phoneA = ProviderContainer(overrides: a.overrides);
      final phoneB = ProviderContainer(overrides: b.overrides);
      addTearDown(phoneA.dispose);
      addTearDown(phoneB.dispose);

      // Created while there is no connection.
      await a.sos.createTest('injury', null, 'TEST');
      expect(a.sos.messages.single.status, statusCreated);

      await phoneB.read(meshProvider.notifier).start();
      await phoneA.read(meshProvider.notifier).start();
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(b.sos.messages, hasLength(1));
      expect(b.sos.messages.single.status, statusIncoming);
      expect(a.sos.messages.single.status, statusConfirmed);
      expect(phoneB.read(meshProvider).lastReceived, isNotNull);

      // Sent once more: the second phone does not store it twice.
      await phoneA
          .read(meshProvider.notifier)
          .broadcast(a.sos.messages.single);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(b.sos.messages, hasLength(1));
      expect(a.sos.messages.single.status, statusConfirmed);
    });
  });
}
