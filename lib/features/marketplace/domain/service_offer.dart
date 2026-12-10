import '../../routes/domain/mountain_route.dart' show LocalizedText;

/// A service in the Marketplace. All MVP offers are demo data.
class ServiceOffer {
  const ServiceOffer({
    required this.id,
    required this.category,
    required this.provider,
    required this.priceSom,
    required this.name,
    required this.description,
    this.platformOwned = false,
    this.covers = const [],
  });

  factory ServiceOffer.fromJson(Map<String, dynamic> j) => ServiceOffer(
        id: j['id'] as String,
        category: j['category'] as String,
        provider: j['provider'] as String,
        priceSom: (j['priceSom'] as num).toInt(),
        platformOwned: j['platformOwned'] as bool? ?? false,
        covers: (j['covers'] as List? ?? const []).cast<String>(),
        name: LocalizedText.fromJson(j['name'] as Map<String, dynamic>),
        description:
            LocalizedText.fromJson(j['description'] as Map<String, dynamic>),
      );

  final String id;
  final String category;
  final String provider;
  final int priceSom;

  /// Sold by SafeToo itself, so no provider gets a share.
  final bool platformOwned;

  /// Equipment ids that this service supplies.
  final List<String> covers;
  final LocalizedText name;
  final LocalizedText description;
}
