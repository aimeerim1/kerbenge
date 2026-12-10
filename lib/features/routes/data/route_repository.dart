import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/mountain_route.dart';

/// Source of routes. The MVP reads a bundled JSON file, so the catalogue
/// always works offline; a backend implementation can replace it later.
abstract class RouteRepository {
  Future<List<MountainRoute>> loadAll();
}

class AssetRouteRepository implements RouteRepository {
  const AssetRouteRepository();

  @override
  Future<List<MountainRoute>> loadAll() async {
    final raw = await rootBundle.loadString('assets/data/routes.json');
    return parse(raw);
  }

  static List<MountainRoute> parse(String raw) {
    final json = jsonDecode(raw) as Map<String, dynamic>;
    return (json['routes'] as List)
        .map((r) => MountainRoute.fromJson(r as Map<String, dynamic>))
        .toList();
  }
}

final routeRepositoryProvider =
    Provider<RouteRepository>((ref) => const AssetRouteRepository());

final routesProvider = FutureProvider<List<MountainRoute>>(
    (ref) => ref.watch(routeRepositoryProvider).loadAll());

final routeByIdProvider =
    FutureProvider.family<MountainRoute, String>((ref, id) async {
  final all = await ref.watch(routesProvider.future);
  return all.firstWhere((r) => r.id == id);
});
