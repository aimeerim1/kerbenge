library;

enum Experience { beginner, intermediate, experienced }

enum Fitness { low, medium, high }

/// The highest altitude the tourist has already been to on foot.
enum AltitudeExperience { none, upTo3000, above3000 }

class TouristProfile {
  const TouristProfile({
    this.name = '',
    this.age,
    this.experience = Experience.beginner,
    this.fitness = Fitness.medium,
    this.altitude = AltitudeExperience.none,
    this.hasGuide = false,
    this.groupSize = 1,
    this.contactName = '',
    this.contactPhone = '',
    this.passport = '',
  });

  /// Cautious defaults: until the form is filled in, assume a beginner.
  static const empty = TouristProfile();

  final String name;
  final int? age;
  final Experience experience;
  final Fitness fitness;
  final AltitudeExperience altitude;
  final bool hasGuide;
  final int groupSize;
  final String contactName;
  final String contactPhone;

  /// Never written to SQLite: kept in the Android Keystore-backed storage.
  final String passport;

  bool get isFilled => name.trim().isNotEmpty;
  bool get hasEmergencyContact => contactPhone.trim().isNotEmpty;
}
