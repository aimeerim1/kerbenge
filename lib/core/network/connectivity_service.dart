import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Checks real reachability instead of "Wi-Fi is on": in the mountains the
/// phone is often attached to a network that has no internet.
abstract class ConnectivityService {
  Future<bool> isOnline();
}

class DnsConnectivityService implements ConnectivityService {
  const DnsConnectivityService();

  @override
  Future<bool> isOnline() async {
    try {
      final r = await InternetAddress.lookup('api.open-meteo.com')
          .timeout(const Duration(seconds: 4));
      return r.isNotEmpty && r.first.rawAddress.isNotEmpty;
    } catch (_) {
      return false;
    }
  }
}

final connectivityServiceProvider =
    Provider<ConnectivityService>((ref) => const DnsConnectivityService());

/// Re-checked once a minute and only while some screen listens.
final onlineProvider = StreamProvider.autoDispose<bool>((ref) async* {
  final service = ref.watch(connectivityServiceProvider);
  yield await service.isOnline();
  yield* Stream.periodic(const Duration(minutes: 1))
      .asyncMap((_) => service.isOnline())
      .distinct();
});
