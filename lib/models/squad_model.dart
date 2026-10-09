/// A squad: the people going on one trip together.
///
/// Backed by trip_groups in Supabase. This replaces GroupModel, which
/// held a name, a public flag and the string '1 Member' in an in-memory
/// list - enough to draw a tile, and gone the moment the app closed.
class Squad {
  final String id;
  final String name;
  final String? destination;
  final String? description;
  final bool isPublic;

  /// 'open': anyone can join a public squad. 'request': invite code or
  /// owner only.
  final String joinMethod;

  final int maxMembers;
  final String ownerId;
  final String inviteCode;

  final String? fromCity;
  final DateTime? startDate;
  final DateTime? endDate;

  /// Set when the squad was made by accepting a companion-trip request.
  final String? companionTripId;

  /// 'squad' for a trip group, 'direct' for a one-to-one conversation.
  final String kind;

  final DateTime createdAt;

  const Squad({
    required this.id,
    required this.name,
    required this.destination,
    required this.description,
    required this.isPublic,
    required this.joinMethod,
    required this.maxMembers,
    required this.ownerId,
    required this.inviteCode,
    required this.fromCity,
    required this.startDate,
    required this.endDate,
    required this.companionTripId,
    required this.kind,
    required this.createdAt,
  });

  bool get isDirect => kind == "direct";

  bool get isOpenToJoin => isPublic && joinMethod == "open";

  /// Whether the trip is behind us - which is when a recap makes sense.
  bool get isFinished {
    final last = endDate ?? startDate;

    if (last == null) return false;

    final today = DateTime.now();

    return last.isBefore(DateTime(today.year, today.month, today.day));
  }

  static DateTime? _date(dynamic value) {
    if (value == null) return null;

    return DateTime.tryParse(value.toString());
  }

  factory Squad.fromJson(Map<String, dynamic> json) {
    return Squad(
      id: json["id"] as String,
      name: (json["name"] as String?) ?? "Squad",
      destination: json["destination"] as String?,
      description: json["description"] as String?,
      isPublic: json["is_public"] == true,
      joinMethod: (json["join_method"] as String?) ?? "request",
      maxMembers: (json["max_members"] as num?)?.toInt() ?? 10,
      ownerId: json["owner_id"] as String,
      inviteCode: (json["invite_code"] as String?) ?? "",
      fromCity: json["from_city"] as String?,
      startDate: _date(json["start_date"]),
      endDate: _date(json["end_date"]),
      companionTripId: json["companion_trip_id"] as String?,
      kind: (json["kind"] as String?) ?? "squad",
      createdAt: _date(json["created_at"]) ?? DateTime.now(),
    );
  }
}

class SquadMember {
  final String userId;
  final String? fullName;
  final String? imageUrl;
  final String? upiId;
  final String role;
  final bool isPremium;

  const SquadMember({
    required this.userId,
    required this.fullName,
    required this.imageUrl,
    required this.upiId,
    required this.role,
    this.isPremium = false,
  });

  bool get isOwner => role == "owner";

  /// Never blank: a member with no name yet is still a person in the
  /// squad, and "Traveller" reads better than an empty row.
  String get displayName {
    final name = fullName?.trim();

    return (name == null || name.isEmpty) ? "Traveller" : name;
  }

  String get initials {
    final parts = displayName.split(RegExp(r"\s+"));

    return parts
        .where((p) => p.isNotEmpty)
        .take(2)
        .map((p) => p[0].toUpperCase())
        .join();
  }

  factory SquadMember.fromJson(Map<String, dynamic> json) {
    return SquadMember(
      userId: json["user_id"] as String,
      fullName: json["full_name"] as String?,
      imageUrl: json["profile_image_url"] as String?,
      upiId: json["upi_id"] as String?,
      role: (json["role"] as String?) ?? "member",
      isPremium: json["is_premium"] == true,
    );
  }
}

class SquadMessage {
  final String id;
  final String groupId;
  final String userId;

  /// 'text', 'location', 'photo' or 'system'.
  final String kind;
  final String body;
  final Map<String, dynamic> meta;
  final DateTime createdAt;

  const SquadMessage({
    required this.id,
    required this.groupId,
    required this.userId,
    required this.kind,
    required this.body,
    required this.meta,
    required this.createdAt,
  });

  double? get lat => (meta["lat"] as num?)?.toDouble();
  double? get lng => (meta["lng"] as num?)?.toDouble();

  /// A live location for the trip (supabase/v10), not a one-off pin.
  bool get isLive => meta["live"] == true;

  /// Where a photo message's image is, in the private 'chat-photos'
  /// bucket. Shown through a signed link (SquadService.photoLinks).
  String? get photoPath => meta["path"] as String?;

  /// A photo's caption - empty when it was sent without one.
  String get caption => body == SquadMessage.photoPlaceholder ? "" : body;

  /// The body stored for a photo sent without a caption (the column
  /// can't be empty). Also what notifications show.
  static const String photoPlaceholder = "Sent a photo";

  factory SquadMessage.fromJson(Map<String, dynamic> json) {
    return SquadMessage(
      id: json["id"] as String,
      groupId: json["group_id"] as String,
      userId: json["user_id"] as String,
      kind: (json["kind"] as String?) ?? "text",
      body: (json["body"] as String?) ?? "",
      meta: (json["meta"] as Map?)?.cast<String, dynamic>() ?? const {},
      createdAt:
          DateTime.tryParse(json["created_at"].toString())?.toLocal() ??
          DateTime.now(),
    );
  }
}

class SquadExpense {
  final String id;
  final String groupId;
  final String paidBy;
  final double amount;
  final String description;
  final String createdBy;
  final DateTime createdAt;

  const SquadExpense({
    required this.id,
    required this.groupId,
    required this.paidBy,
    required this.amount,
    required this.description,
    required this.createdBy,
    required this.createdAt,
  });

  factory SquadExpense.fromJson(Map<String, dynamic> json) {
    return SquadExpense(
      id: json["id"] as String,
      groupId: json["group_id"] as String,
      paidBy: json["paid_by"] as String,
      amount: (json["amount"] as num).toDouble(),
      description: (json["description"] as String?) ?? "",
      createdBy: json["created_by"] as String,
      createdAt:
          DateTime.tryParse(json["created_at"].toString())?.toLocal() ??
          DateTime.now(),
    );
  }
}

/// One payment that settles part of the squad's balance.
class Settlement {
  final String fromUserId;
  final String toUserId;
  final double amount;

  const Settlement({
    required this.fromUserId,
    required this.toUserId,
    required this.amount,
  });
}
