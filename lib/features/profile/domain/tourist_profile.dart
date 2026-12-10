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

  TouristProfile withName(String value) => TouristProfile(
        name: value,
        age: age,
        experience: experience,
        fitness: fitness,
        altitude: altitude,
        hasGuide: hasGuide,
        groupSize: groupSize,
        contactName: contactName,
        contactPhone: contactPhone,
        passport: passport,
      );

  bool get isFilled => name.trim().isNotEmpty;
  /// Registration fills in the name only; the contact shows that the form
  /// itself has been used.
  bool get fillNeeded => !isFilled || !hasEmergencyContact;

  bool get hasEmergencyContact => contactPhone.trim().isNotEmpty;
}
