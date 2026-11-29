/// Plain data classes for the rows the pilot reads. Parsing is defensive so a
/// missing column shows as empty text instead of crashing a screen.
library;

import 'pay.dart';
import 'kids.dart';
import 'school.dart';

export 'pay.dart' show PayItem, PayRecord, PaySettings;
export 'school.dart' show SchoolSubject, Homework, Exam, Timetable, SchoolNote;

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
  const Member({required this.userId, this.displayName, this.email, this.isOwner = false, this.joinedAt, this.phone});
  final String userId;

  /// Name chosen in Edit profile (null until set, or on servers without profiles).
  final String? displayName;

  /// Only present for yourself, or for everyone when you own the family.
  final String? email;
  final bool isOwner;
  final DateTime? joinedAt;

  /// Optional, shared with the family for calls (emergency card).
  final String? phone;

  bool get hasName => (displayName ?? '').trim().isNotEmpty;

  /// Accepts both famliq_members() rows and plain circle_members rows.
  factory Member.fromRow(Map<String, dynamic> row) => Member(
        userId: row['user_id'] as String,
        displayName: row['display_name'] as String?,
        email: row['email'] as String?,
        isOwner: row['is_owner'] == true,
        joinedAt: _date(row['joined_at']),
        phone: row['phone'] as String?,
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

/// A child in the family: no login of their own (Kids mode comes later).
class FamilyChild {
  const FamilyChild({
    required this.id,
    required this.name,
    this.bornOn,
    this.createdBy,
    this.mode = 'play',
    this.proOn,
    this.quiet = const {},
  });
  final String id;
  final String name;
  final DateTime? bornOn;
  final String? createdBy;

  /// Kids app look: 'play' (younger) or 'pro' (older); [proOn] schedules the move to Pro.
  final String mode;
  final DateTime? proOn;

  /// Quiet time settings (KD23) as stored: lock, school/weekend [from, to], limit and break minutes.
  final Map<String, dynamic> quiet;

  bool isProOn(DateTime today) => mode == 'pro' || (proOn != null && !proOn!.isAfter(today));

  int? ageOn(DateTime today) {
    final b = bornOn;
    if (b == null) return null;
    var years = today.year - b.year;
    if (today.month < b.month || (today.month == b.month && today.day < b.day)) years--;
    return years < 0 ? 0 : years;
  }

  factory FamilyChild.fromRow(Map<String, dynamic> row) => FamilyChild(
        id: row['id'] as String,
        name: (row['name'] as String?) ?? '',
        bornOn: _day(row['born_on']),
        createdBy: row['created_by'] as String?,
        mode: (row['mode'] as String?) ?? 'play',
        proOn: _day(row['pro_on']),
        quiet: row['quiet'] is Map ? Map<String, dynamic>.from(row['quiet'] as Map) : const {},
      );
}

/// HE2/HE14 — health details for one person (adult or child).
class HealthProfile {
  const HealthProfile({
    required this.personId,
    this.bloodType,
    this.bornOn,
    this.heightCm,
    this.weightKg,
    this.allergies = const [],
    this.doctorName,
    this.doctorPhone,
  });
  final String personId;
  final String? bloodType;
  final DateTime? bornOn;
  final double? heightCm;
  final double? weightKg;
  final List<String> allergies;
  final String? doctorName;
  final String? doctorPhone;

  factory HealthProfile.fromRow(Map<String, dynamic> row) => HealthProfile(
        personId: row['person_id'] as String,
        bloodType: row['blood_type'] as String?,
        bornOn: _day(row['born_on']),
        heightCm: (row['height_cm'] as num?)?.toDouble(),
        weightKg: (row['weight_kg'] as num?)?.toDouble(),
        allergies: ((row['allergies'] as List?) ?? const []).cast<String>(),
        doctorName: row['doctor_name'] as String?,
        doctorPhone: row['doctor_phone'] as String?,
      );
}

/// HE3/HE4 — a medicine with daily times ('HH:MM'); no times means "as needed".
class Medicine {
  const Medicine({
    required this.id,
    required this.personId,
    required this.name,
    this.dose,
    this.times = const [],
    required this.startOn,
    this.endOn,
    this.giverId,
    this.notes,
    this.active = true,
    this.createdBy,
  });
  final String id;
  final String personId;
  final String name;
  final String? dose;
  final List<String> times;
  final DateTime startOn;
  final DateTime? endOn;
  final String? giverId;
  final String? notes;
  final bool active;
  final String? createdBy;

  bool get asNeeded => times.isEmpty;

  /// Taken on [day] (UTC-naive date)?
  bool runsOn(DateTime day) => active && !day.isBefore(startOn) && (endOn == null || !day.isAfter(endOn!));

  /// Finished: switched off, or past its last day.
  bool finishedBy(DateTime today) => !active || (endOn != null && today.isAfter(endOn!));

  factory Medicine.fromRow(Map<String, dynamic> row) => Medicine(
        id: row['id'] as String,
        personId: row['person_id'] as String,
        name: (row['name'] as String?) ?? '',
        dose: row['dose'] as String?,
        times: ((row['times'] as List?) ?? const []).cast<String>(),
        startOn: _day(row['start_on']) ?? DateTime.utc(2000),
        endOn: _day(row['end_on']),
        giverId: row['giver_id'] as String?,
        notes: row['notes'] as String?,
        active: row['active'] != false,
        createdBy: row['created_by'] as String?,
      );
}

enum DoseStatus { given, skipped }

class DoseLog {
  const DoseLog({required this.medicineId, required this.on, required this.time, required this.status, this.byUser});
  final String medicineId;
  final DateTime on;
  final String time;
  final DoseStatus status;
  final String? byUser;

  factory DoseLog.fromRow(Map<String, dynamic> row) => DoseLog(
        medicineId: row['medicine_id'] as String,
        on: _day(row['dose_on']) ?? DateTime.utc(2000),
        time: (row['dose_time'] as String?) ?? '00:00',
        status: row['status'] == 'skipped' ? DoseStatus.skipped : DoseStatus.given,
        byUser: row['by_user'] as String?,
      );
}

/// HE11/HE15 — a vaccination: given (done) and/or due (next dose).
class Vaccination {
  const Vaccination({required this.id, required this.personId, required this.name, this.givenOn, this.dueOn, this.notes});
  final String id;
  final String personId;
  final String name;
  final DateTime? givenOn;
  final DateTime? dueOn;
  final String? notes;

  factory Vaccination.fromRow(Map<String, dynamic> row) => Vaccination(
        id: row['id'] as String,
        personId: row['person_id'] as String,
        name: (row['name'] as String?) ?? '',
        givenOn: _day(row['given_on']),
        dueOn: _day(row['due_on']),
        notes: row['notes'] as String?,
      );
}

/// 'YYYY-MM-DD' → UTC-naive date.
DateTime? _day(Object? value) {
  final text = value as String?;
  if (text == null || text.length < 10) return null;
  return parseWall('${text.substring(0, 10)} 00:00');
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
    this.children = const [],
    this.health = const [],
    this.medicines = const [],
    this.doses = const [],
    this.vaccinations = const [],
    this.payItems = const [],
    this.payRecords = const [],
    this.paySettings,
    this.subjects = const [],
    this.homework = const [],
    this.exams = const [],
    this.timetables = const [],
    this.schoolNotes = const [],
    this.kids = const KidsData(),
    this.clockOffset = Duration.zero,
  });
  final List<Pickup> pickups;
  final List<Member> members;
  final List<Invite> invites;
  final List<FamilyEvent> events;

  /// Vault documents this adult can see in the family.
  final List<VaultDoc> vault;
  final List<FamilyChild> children;
  final List<HealthProfile> health;
  final List<Medicine> medicines;

  /// Dose marks from the last week or so.
  final List<DoseLog> doses;
  final List<Vaccination> vaccinations;

  /// Pay tracker: what the family pays and the payments made (empty when it's hidden from this adult).
  final List<PayItem> payItems;
  final List<PayRecord> payRecords;

  /// Null until the organizer changes a setting (defaults apply).
  final PaySettings? paySettings;

  /// School: per-child subjects, homework, exams, timetables, and notes from school.
  final List<SchoolSubject> subjects;
  final List<Homework> homework;
  final List<Exam> exams;
  final List<Timetable> timetables;
  final List<SchoolNote> schoolNotes;

  /// Kids: missions, points, rewards, cheers, challenges and kid devices.
  final KidsData kids;

  FamilyChild? child(String id) {
    for (final c in children) {
      if (c.id == id) return c;
    }
    return null;
  }

  HealthProfile? healthOf(String personId) {
    for (final h in health) {
      if (h.personId == personId) return h;
    }
    return null;
  }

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
    final kid = child(userId);
    if (kid != null) return kid.name;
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
    if (i >= 0) return i;
    final c = children.indexWhere((k) => k.id == userId);
    return c < 0 ? 0 : members.length + c;
  }
}

DateTime? _date(Object? value) => value is String ? DateTime.tryParse(value) : null;
