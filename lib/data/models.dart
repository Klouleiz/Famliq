/// Plain data classes for the rows the pilot reads. Parsing is defensive so a
/// missing column shows as empty text instead of crashing a screen.
library;

class Family {
  const Family({required this.id, required this.name, required this.timezone, required this.ownerId});
  final String id;
  final String name;
  final String timezone;
  final String ownerId;

  factory Family.fromRow(Map<String, dynamic> row) => Family(
        id: row['id'] as String,
        name: (row['name'] as String?) ?? '',
        timezone: (row['timezone'] as String?) ?? '',
        ownerId: (row['owner_id'] as String?) ?? '',
      );
}

enum InviteState { pending, accepted, revoked, expired }

class Invite {
  const Invite({
    required this.id,
    required this.email,
    required this.expiresAt,
    this.acceptedAt,
    this.acceptedBy,
    this.revokedAt,
    this.code,
  });
  final String id;
  final String email;
  final DateTime? expiresAt;
  final DateTime? acceptedAt;
  final String? acceptedBy;
  final DateTime? revokedAt;

  /// The 16-character join code; only the family owner can read it.
  final String? code;

  factory Invite.fromRow(Map<String, dynamic> row) => Invite(
        id: row['id'] as String,
        email: (row['email'] as String?) ?? '',
        expiresAt: _date(row['expires_at']),
        acceptedAt: _date(row['accepted_at']),
        acceptedBy: row['accepted_by'] as String?,
        revokedAt: _date(row['revoked_at']),
        code: row['code'] as String?,
      );

  InviteState stateAt(DateTime now) {
    if (acceptedAt != null) return InviteState.accepted;
    if (revokedAt != null) return InviteState.revoked;
    final expires = expiresAt;
    if (expires == null || !expires.isAfter(now)) return InviteState.expired;
    return InviteState.pending;
  }
}

class Member {
  const Member({required this.userId, this.displayName, this.email, this.isOwner = false, this.joinedAt});
  final String userId;

  /// Name chosen in Edit profile (null until set, or on servers without profiles).
  final String? displayName;

  /// Only present for yourself, or for everyone when you own the family.
  final String? email;
  final bool isOwner;
  final DateTime? joinedAt;

  bool get hasName => (displayName ?? '').trim().isNotEmpty;

  /// Accepts both famliq_members() rows and plain circle_members rows.
  factory Member.fromRow(Map<String, dynamic> row) => Member(
        userId: row['user_id'] as String,
        displayName: row['display_name'] as String?,
        email: row['email'] as String?,
        isOwner: row['is_owner'] == true,
        joinedAt: _date(row['joined_at']),
      );
}

enum PickupStatus { pending, accepted, declined }

class Pickup {
  const Pickup({
    required this.id,
    required this.title,
    required this.status,
    required this.assigneeId,
    required this.localDue,
    this.createdAt,
    this.respondedAt,
  });
  final String id;
  final String title;
  final PickupStatus status;
  final String assigneeId;

  /// Family-local wall time from the server, formatted 'YYYY-MM-DD HH24:MI'.
  final String localDue;
  final DateTime? createdAt;
  final DateTime? respondedAt;

  factory Pickup.fromRow(Map<String, dynamic> row) => Pickup(
        id: row['id'] as String,
        title: (row['title'] as String?) ?? '',
        status: switch (row['status']) {
          'Accepted' => PickupStatus.accepted,
          'Declined' => PickupStatus.declined,
          _ => PickupStatus.pending,
        },
        assigneeId: (row['assignee_id'] as String?) ?? '',
        localDue: (row['local_due'] as String?) ?? '',
        createdAt: _date(row['created_at']),
        respondedAt: _date(row['responded_at']),
      );
}

enum EventCategory { family, school, sports, health, work, other }

extension EventCategoryLabel on EventCategory {
  String get label => switch (this) {
        EventCategory.family => 'Family',
        EventCategory.school => 'School',
        EventCategory.sports => 'Sports',
        EventCategory.health => 'Health',
        EventCategory.work => 'Work',
        EventCategory.other => 'Other',
      };
}

/// CA3/CA4 — a shared family event. Times are family wall time, held as UTC-naive DateTimes.
class FamilyEvent {
  const FamilyEvent({
    required this.id,
    required this.title,
    required this.category,
    required this.start,
    required this.end,
    this.allDay = false,
    this.location,
    this.notes,
    this.driverId,
    this.forIds = const [],
    this.weekly = false,
    this.createdBy,
  });
  final String id;
  final String title;
  final EventCategory category;
  final DateTime start;
  final DateTime end;
  final bool allDay;
  final String? location;
  final String? notes;
  final String? driverId;
  final List<String> forIds;
  final bool weekly;
  final String? createdBy;

  factory FamilyEvent.fromRow(Map<String, dynamic> row) {
    final start = parseWall(row['local_start'] as String?) ?? DateTime.utc(2000);
    return FamilyEvent(
      id: row['id'] as String,
      title: (row['title'] as String?) ?? '',
      category: EventCategory.values.firstWhere((c) => c.name == row['category'], orElse: () => EventCategory.other),
      start: start,
      end: parseWall(row['local_end'] as String?) ?? start,
      allDay: row['all_day'] == true,
      location: row['location'] as String?,
      notes: row['notes'] as String?,
      driverId: row['driver_id'] as String?,
      forIds: ((row['for_ids'] as List?) ?? const []).cast<String>(),
      weekly: row['repeat'] == 'weekly',
      createdBy: row['created_by'] as String?,
    );
  }
}

enum VaultFolder { ids, medical, school, home, bills, warranties }

extension VaultFolderLabel on VaultFolder {
  String get label => switch (this) {
        VaultFolder.ids => 'IDs & passports',
        VaultFolder.medical => 'Medical',
        VaultFolder.school => 'School',
        VaultFolder.home => 'Home & car',
        VaultFolder.bills => 'Bills & receipts',
        VaultFolder.warranties => 'Warranties',
      };
}

/// VA3 — a family document. The file lives in Storage at [storagePath].
class VaultDoc {
  const VaultDoc({
    required this.id,
    required this.circleId,
    required this.title,
    required this.folder,
    this.belongsTo,
    this.expiresOn,
    this.docNumber,
    this.notes,
    this.private = false,
    this.remind = true,
    this.storagePath,
    this.mimeType,
    this.sizeBytes,
    this.originalName,
    this.createdBy,
    this.createdAt,
  });
  final String id;
  final String circleId;
  final String title;
  final VaultFolder folder;
  final String? belongsTo;

  /// Expiry date (UTC-naive midnight), if the document expires.
  final DateTime? expiresOn;
  final String? docNumber;
  final String? notes;

  /// Only the person who added it can see it.
  final bool private;
  final bool remind;
  final String? storagePath;
  final String? mimeType;
  final int? sizeBytes;
  final String? originalName;
  final String? createdBy;
  final DateTime? createdAt;

  bool get isPdf => mimeType == 'application/pdf';
  bool get isImage => mimeType?.startsWith('image/') ?? false;

  /// Days until expiry from [today] (negative once expired), or null.
  int? daysLeft(DateTime today) {
    final e = expiresOn;
    if (e == null) return null;
    return e.difference(DateTime.utc(today.year, today.month, today.day)).inDays;
  }

  factory VaultDoc.fromRow(Map<String, dynamic> row) {
    final exp = row['expires_on'] as String?;
    return VaultDoc(
      id: row['id'] as String,
      circleId: (row['circle_id'] as String?) ?? '',
      title: (row['title'] as String?) ?? '',
      folder: VaultFolder.values.firstWhere((f) => f.name == row['folder'], orElse: () => VaultFolder.ids),
      belongsTo: row['belongs_to'] as String?,
      expiresOn: exp == null ? null : parseWall('$exp 00:00'),
      docNumber: row['doc_number'] as String?,
      notes: row['notes'] as String?,
      private: row['visibility'] == 'private',
      remind: row['remind'] != false,
      storagePath: row['storage_path'] as String?,
      mimeType: row['mime_type'] as String?,
      sizeBytes: (row['size_bytes'] as num?)?.toInt(),
      originalName: row['original_name'] as String?,
      createdBy: row['created_by'] as String?,
      createdAt: _date(row['created_at']),
    );
  }
}

/// 'YYYY-MM-DD HH24:MI' family wall time → UTC-naive DateTime (no device-timezone or DST shifts).
DateTime? parseWall(String? text) {
  if (text == null) return null;
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})[ T](\d{2}):(\d{2})').firstMatch(text);
  if (m == null) return null;
  int g(int i) => int.parse(m.group(i)!);
  return DateTime.utc(g(1), g(2), g(3), g(4), g(5));
}

class FamilySnapshot {
  const FamilySnapshot({
    required this.pickups,
    required this.members,
    required this.invites,
    this.events = const [],
    this.vault = const [],
    this.clockOffset = Duration.zero,
  });
  final List<Pickup> pickups;
  final List<Member> members;
  final List<Invite> invites;
  final List<FamilyEvent> events;

  /// Vault documents this adult can see in the family.
  final List<VaultDoc> vault;

  /// Family wall time minus this device's wall time (0 when the phone is in the family's timezone).
  final Duration clockOffset;

  /// The family's current wall time as a UTC-naive DateTime.
  DateTime familyNow([DateTime? deviceNow]) {
    final n = deviceNow ?? DateTime.now();
    return DateTime.utc(n.year, n.month, n.day, n.hour, n.minute, n.second).add(clockOffset);
  }

  Member? member(String userId) {
    for (final m in members) {
      if (m.userId == userId) return m;
    }
    return null;
  }

  /// A person's name for lists: their chosen name, else the invite email (owners only), else their role.
  String nameFor(String userId, {required String ownerId}) {
    final m = member(userId);
    if (m != null && m.hasName) return m.displayName!.trim();
    for (final invite in invites) {
      if (invite.acceptedBy == userId) return invite.email;
    }
    if (m?.email != null && m!.email!.isNotEmpty) return m.email!;
    if (userId == ownerId) return 'Family organizer';
    return 'Family member';
  }

  /// Like [nameFor], but "You" for the signed-in adult (pickup cards, notifications).
  String memberLabel(String userId, {required String currentUserId, required String ownerId}) {
    if (userId == currentUserId) return 'You';
    final name = nameFor(userId, ownerId: ownerId);
    return name == 'Family organizer' ? 'Family owner' : name;
  }

  /// Tint for a member's avatar: stable by their position in the list.
  int colorIndex(String userId) {
    final i = members.indexWhere((m) => m.userId == userId);
    return i < 0 ? 0 : i;
  }
}

DateTime? _date(Object? value) => value is String ? DateTime.tryParse(value) : null;
