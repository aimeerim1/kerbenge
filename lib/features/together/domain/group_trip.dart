/// Бирге ("together"): tourists find others to go with instead of going alone.
/// A group is not a guided tour and does not make a route safe.

enum MemberStatus { requested, approved, rejected, left }

MemberStatus? memberStatusOf(String? code) =>
    MemberStatus.values.asNameMap()[(code ?? '').toLowerCase()];

String memberStatusCode(MemberStatus s) => s.name.toUpperCase();

class TripMember {
  const TripMember({
    required this.userId,
    required this.name,
    required this.experience,
    required this.hikes,
    required this.status,
    this.message = '',
    this.phone,
    this.startedAt,
    this.backAt,
    this.isOwner = false,
  });

  final String userId;
  final String name;
  final String experience;
  final int hikes;
  final MemberStatus status;
  final String message;

  /// Only for approved members of the same group.
  final String? phone;
  final DateTime? startedAt;
  final DateTime? backAt;
  final bool isOwner;

  Map<String, Object?> toJson() => {
        'user_id': userId,
        'name': name,
        'experience': experience,
        'hikes': hikes,
        'status': memberStatusCode(status),
        'message': message,
        'phone': phone,
        'started_at': startedAt?.toUtc().toIso8601String(),
        'back_at': backAt?.toUtc().toIso8601String(),
        'is_owner': isOwner,
      };

  static TripMember fromJson(Map<String, dynamic> j) => TripMember(
        userId: j['user_id'] as String,
        name: j['name'] as String? ?? '',
        experience: j['experience'] as String? ?? 'beginner',
        hikes: (j['hikes'] as num?)?.toInt() ?? 0,
        status: memberStatusOf(j['status'] as String?) ?? MemberStatus.requested,
        message: j['message'] as String? ?? '',
        phone: j['phone'] as String?,
        startedAt: _time(j['started_at']),
        backAt: _time(j['back_at']),
        isOwner: j['is_owner'] == true,
      );
}

DateTime? _time(Object? v) =>
    v is String && v.isNotEmpty ? DateTime.tryParse(v)?.toLocal() : null;

class GroupTrip {
  const GroupTrip({
    required this.id,
    required this.routeId,
    required this.startAt,
    required this.meetPoint,
    required this.pace,
    required this.minExperience,
    required this.maxPeople,
    required this.going,
    required this.ownerName,
    required this.status,
    this.turnAt,
    this.womenOnly = false,
    this.note = '',
    this.isOwner = false,
    this.myStatus,
    this.requests = 0,
    this.members = const [],
    this.fromCache = false,
    this.cachedAt,
  });

  final String id;
  final String routeId;
  final DateTime startAt;
  final DateTime? turnAt;
  final String meetPoint;
  final String pace;
  final String minExperience;
  final int maxPeople;
  final int going;
  final String ownerName;

  /// OPEN or CANCELLED.
  final String status;
  final bool womenOnly;
  final String note;
  final bool isOwner;
  final MemberStatus? myStatus;
  final int requests;
  final List<TripMember> members;

  /// Shown from the phone's copy because the server could not be reached.
  final bool fromCache;
  final DateTime? cachedAt;

  bool get open => status == 'OPEN';
  bool get full => going >= maxPeople;
  bool get inside => myStatus == MemberStatus.approved;
  int get freePlaces => maxPeople - going < 0 ? 0 : maxPeople - going;

  /// After this, members who have not said "I am back" are listed.
  DateTime get expectedBack =>
      (turnAt ?? startAt.add(const Duration(hours: 6)))
          .add(const Duration(hours: 2));

  List<TripMember> get approved =>
      [for (final m in members) if (m.status == MemberStatus.approved) m];

  List<TripMember> notBack(DateTime now) => now.isBefore(expectedBack)
      ? const []
      : [for (final m in approved) if (m.backAt == null) m];

  GroupTrip cached(DateTime at) => GroupTrip(
        id: id,
        routeId: routeId,
        startAt: startAt,
        turnAt: turnAt,
        meetPoint: meetPoint,
        pace: pace,
        minExperience: minExperience,
        maxPeople: maxPeople,
        going: going,
        ownerName: ownerName,
        status: status,
        womenOnly: womenOnly,
        note: note,
        isOwner: isOwner,
        myStatus: myStatus,
        requests: requests,
        members: members,
        fromCache: true,
        cachedAt: at,
      );

  Map<String, Object?> toJson() => {
        'trip_id': id,
        'route_id': routeId,
        'start_at': startAt.toUtc().toIso8601String(),
        'turn_at': turnAt?.toUtc().toIso8601String(),
        'meet_point': meetPoint,
        'pace': pace,
        'min_experience': minExperience,
        'max_people': maxPeople,
        'going': going,
        'owner_name': ownerName,
        'status': status,
        'women_only': womenOnly,
        'note': note,
        'is_owner': isOwner,
        'my_status': myStatus == null ? null : memberStatusCode(myStatus!),
        'requests': requests,
        'members': [for (final m in members) m.toJson()],
      };

  static GroupTrip fromJson(Map<String, dynamic> j) => GroupTrip(
        id: j['trip_id'] as String,
        routeId: j['route_id'] as String,
        startAt: DateTime.parse(j['start_at'] as String).toLocal(),
        turnAt: _time(j['turn_at']),
        meetPoint: j['meet_point'] as String? ?? '',
        pace: j['pace'] as String? ?? 'medium',
        minExperience: j['min_experience'] as String? ?? 'beginner',
        maxPeople: (j['max_people'] as num?)?.toInt() ?? 2,
        going: (j['going'] as num?)?.toInt() ?? 0,
        ownerName: j['owner_name'] as String? ?? '',
        status: j['status'] as String? ?? 'OPEN',
        womenOnly: j['women_only'] == true,
        note: j['note'] as String? ?? '',
        isOwner: j['is_owner'] == true,
        myStatus: memberStatusOf(j['my_status'] as String?),
        requests: (j['requests'] as num?)?.toInt() ?? 0,
        members: [
          for (final m in (j['members'] as List?) ?? const [])
            TripMember.fromJson(m as Map<String, dynamic>),
        ],
      );
}

class TripChatMessage {
  const TripChatMessage(this.name, this.text, this.at, {this.mine = false});
  final String name;
  final String text;
  final DateTime at;
  final bool mine;

  static TripChatMessage fromJson(Map<String, dynamic> j) => TripChatMessage(
        j['name'] as String? ?? '',
        j['text'] as String? ?? '',
        DateTime.parse(j['created_at'] as String).toLocal(),
        mine: j['mine'] == true,
      );
}

/// What a new group asks for.
class NewTrip {
  const NewTrip({
    required this.id,
    required this.routeId,
    required this.startAt,
    required this.meetPoint,
    required this.pace,
    required this.minExperience,
    required this.maxPeople,
    required this.name,
    required this.experience,
    required this.hikes,
    required this.phone,
    this.turnAt,
    this.womenOnly = false,
    this.note = '',
  });

  final String id;
  final String routeId;
  final DateTime startAt;
  final DateTime? turnAt;
  final String meetPoint;
  final String pace;
  final String minExperience;
  final int maxPeople;
  final bool womenOnly;
  final String note;
  final String name;
  final String experience;
  final int hikes;
  final String phone;

  Map<String, Object?> toJson() => {
        'trip_id': id,
        'route_id': routeId,
        'start_at': startAt.toUtc().toIso8601String(),
        'turn_at': turnAt?.toUtc().toIso8601String(),
        'meet_point': meetPoint.trim(),
        'pace': pace,
        'min_experience': minExperience,
        'max_people': maxPeople,
        'women_only': womenOnly,
        'note': note.trim(),
        'name': name.trim(),
        'experience': experience,
        'hikes': hikes,
        'phone': phone.trim(),
      };
}

final phonePattern = RegExp(r'^\+?[0-9 ()-]{6,20}$');
