import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/service_offer.dart';

abstract class ServiceRepository {
  Future<List<ServiceOffer>> loadAll();
}

class AssetServiceRepository implements ServiceRepository {
  const AssetServiceRepository();

  @override
  Future<List<ServiceOffer>> loadAll() async {
    return parse(await rootBundle.loadString('assets/data/services.json'));
  }

  static List<ServiceOffer> parse(String raw) {
    final json = jsonDecode(raw) as Map<String, dynamic>;
    return (json['services'] as List)
        .map((s) => ServiceOffer.fromJson(s as Map<String, dynamic>))
        .toList();
  }
}

final serviceRepositoryProvider =
    Provider<ServiceRepository>((ref) => const AssetServiceRepository());

final servicesProvider = FutureProvider<List<ServiceOffer>>(
    (ref) => ref.watch(serviceRepositoryProvider).loadAll());
