import '../../marketplace/domain/service_offer.dart';
import '../../risk_assessment/domain/risk_engine.dart';

class PackageTotals {
  const PackageTotals({
    required this.total,
    required this.commission,
    required this.providers,
    required this.ownSales,
  });

  /// What the tourist pays, in som.
  final int total;

  /// The platform's share of partner services.
  final int commission;

  /// What partners receive.
  final int providers;

  /// SafeToo's own products (Premium): there is no partner to share with.
  final int ownSales;
}

class PackageCalculator {
  const PackageCalculator({this.commissionPercent = 10});

  final int commissionPercent;

  PackageTotals totals(Iterable<ServiceOffer> items) {
    var partner = 0;
    var own = 0;
    for (final s in items) {
      if (s.platformOwned) {
        own += s.priceSom;
      } else {
        partner += s.priceSom;
      }
    }
    final commission = (partner * commissionPercent / 100).round();
    return PackageTotals(
      total: partner + own,
      commission: commission,
      providers: partner - commission,
      ownSales: own,
    );
  }

  /// Ids of services that answer a concrete finding of the risk engine.
  Set<String> recommend(RiskAssessment a, List<ServiceOffer> offers) {
    final missing = a.missing.map((i) => i.id).toSet();
    return {
      for (final s in offers)
        if (s.covers.any(missing.contains) ||
            (s.id == 'guide' && a.recommendGuide) ||
            (s.id == 'insurance' && a.level.index >= RiskLevel.high.index))
          s.id,
    };
  }
}
