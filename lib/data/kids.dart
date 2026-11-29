import 'dart:math' as math;

import 'calendar.dart';
import 'models.dart';
import 'school.dart';

/// Kids (KD1–KD24, KA, KP, ON16): missions, points, rewards, cheers, challenges, quiet time.
/// Dates are family calendar dates (UTC-naive).

class KidMission {
  const KidMission({
    required this.id,
    required this.childId,
    required this.title,
    required this.points,
    this.days = const [],
    this.dueOn,
    this.dueTime,
    this.needsPhoto = false,
    this.active = true,
    this.createdBy,
  });

  factory KidMission.fromRow(Map<String, dynamic> row) => KidMission(
        id: row['id'] as String,
        childId: row['child_id'] as String,
        title: (row['title'] as String?) ?? '',
        points: (row['points'] as num?)?.toInt() ?? 0,
        days: [for (final d in (row['days'] as List?) ?? const []) (d as num).toInt()]..sort(),
        dueOn: schoolDate(row['due_on']),
        dueTime: hhmm(row['due_time'] as String?),
        needsPhoto: row['needs_photo'] == true,
        active: row['active'] != false,
        createdBy: row['created_by'] as String?,
      );

  final String id;
  final String childId;
  final String title;
  final int points;

  /// 1 = Monday … 7 = Sunday; empty means once, on [dueOn].
  final List<int> days;
  final DateTime? dueOn;

  /// 'HH:MM'
  final String? dueTime;
  final bool needsPhoto;
  final bool active;
  final String? createdBy;

  bool runsOn(DateTime day) => active && (days.isEmpty ? (dueOn != null && sameDate(dueOn!, day)) : days.contains(day.weekday));

  Map<String, dynamic> toRow(String familyId, String userId) => {
        'circle_id': familyId,
        'child_id': childId,
        'title': title.trim(),
        'points': points,
        'days': days,
        'due_on': dueOn == null ? null : isoDate(dueOn!),
        'due_time': dueTime,
        'needs_photo': needsPhoto,
        'active': active,
        'created_by': createdBy ?? userId,
      };
}

enum RunStatus { review, approved, redo }

class MissionRun {
  const MissionRun({
    required this.id,
    required this.missionId,
    required this.childId,
    required this.onDate,
    required this.status,
    this.photoPath,
    this.kidNote,
    this.parentNote,
    this.keepPoints = true,
    this.points = 0,
    this.doneAt,
    this.doneBy,
  });

  factory MissionRun.fromRow(Map<String, dynamic> row) => MissionRun(
        id: row['id'] as String,
        missionId: row['mission_id'] as String,
        childId: row['child_id'] as String,
        onDate: schoolDate(row['on_date']) ?? DateTime.utc(2000),
        status: RunStatus.values.firstWhere((s) => s.name == row['status'], orElse: () => RunStatus.review),
        photoPath: row['photo_path'] as String?,
        kidNote: row['kid_note'] as String?,
        parentNote: row['parent_note'] as String?,
        keepPoints: row['keep_points'] != false,
        points: (row['points'] as num?)?.toInt() ?? 0,
        doneAt: DateTime.tryParse((row['done_at'] as String?) ?? ''),
        doneBy: row['done_by'] as String?,
      );

  final String id;
  final String missionId;
  final String childId;
  final DateTime onDate;
  final RunStatus status;
  final String? photoPath;
  final String? kidNote;
  final String? parentNote;
  final bool keepPoints;
  final int points;
  final DateTime? doneAt;
  final String? doneBy;
}

class PointEntry {
  const PointEntry({required this.childId, required this.delta, required this.reason, this.ref, this.note, this.createdAt});

  factory PointEntry.fromRow(Map<String, dynamic> row) => PointEntry(
        childId: row['child_id'] as String,
        delta: (row['delta'] as num?)?.toInt() ?? 0,
        reason: (row['reason'] as String?) ?? 'adjust',
        ref: row['ref'] as String?,
        note: row['note'] as String?,
        createdAt: DateTime.tryParse((row['created_at'] as String?) ?? ''),
      );

  final String childId;
  final int delta;

  /// 'mission', 'reward', 'cheer', 'challenge', 'adjust'
  final String reason;
  final String? ref;
  final String? note;
  final DateTime? createdAt;
}

const rewardIcons = ['gift', 'star', 'moon', 'trophy', 'phone', 'food', 'ticket', 'game'];

class KidReward {
  const KidReward({
    required this.id,
    required this.title,
    required this.cost,
    this.icon = 'gift',
    this.forIds = const [],
    this.needsOk = true,
    this.active = true,
  });

  factory KidReward.fromRow(Map<String, dynamic> row) => KidReward(
        id: row['id'] as String,
        title: (row['title'] as String?) ?? '',
        icon: (row['icon'] as String?) ?? 'gift',
        cost: (row['cost'] as num?)?.toInt() ?? 0,
        forIds: [for (final id in (row['for_ids'] as List?) ?? const []) id as String],
        needsOk: row['needs_ok'] != false,
        active: row['active'] != false,
      );

  final String id;
  final String title;
  final String icon;
  final int cost;

  /// Children it's for; empty means every child.
  final List<String> forIds;
  final bool needsOk;
  final bool active;
  bool isFor(String childId) => active && (forIds.isEmpty || forIds.contains(childId));

  Map<String, dynamic> toRow(String familyId, String userId) => {
        'circle_id': familyId,
        'title': title.trim(),
        'icon': icon,
        'cost': cost,
        'for_ids': forIds,
        'needs_ok': needsOk,
        'active': active,
        'created_by': userId,
      };
}

class RewardRequest {
  const RewardRequest({required this.id, required this.rewardId, required this.childId, required this.cost, required this.status, this.createdAt});

  factory RewardRequest.fromRow(Map<String, dynamic> row) => RewardRequest(
        id: row['id'] as String,
        rewardId: row['reward_id'] as String,
        childId: row['child_id'] as String,
        cost: (row['cost'] as num?)?.toInt() ?? 0,
        status: (row['status'] as String?) ?? 'pending',
        createdAt: DateTime.tryParse((row['created_at'] as String?) ?? ''),
      );

  final String id;
  final String rewardId;
  final String childId;
  final int cost;

  /// 'pending', 'approved', 'declined'
  final String status;
  final DateTime? createdAt;
}

const cheerBadges = {
  'hard_worker': ('Hard worker', 50),
  'focused': ('Focused', 30),
  'kind': ('Kind', 20),
  'helpful': ('Helpful', 20),
};

class KidCheer {
  const KidCheer({required this.id, required this.childId, this.fromUser, this.badge, this.points = 0, this.note, this.createdAt, this.seenAt});

  factory KidCheer.fromRow(Map<String, dynamic> row) => KidCheer(
        id: row['id'] as String,
        childId: row['child_id'] as String,
        fromUser: row['from_user'] as String?,
        badge: row['badge'] as String?,
        points: (row['points'] as num?)?.toInt() ?? 0,
        note: row['note'] as String?,
        createdAt: DateTime.tryParse((row['created_at'] as String?) ?? ''),
        seenAt: DateTime.tryParse((row['seen_at'] as String?) ?? ''),
      );

  final String id;
  final String childId;
  final String? fromUser;
  final String? badge;
  final int points;
  final String? note;
  final DateTime? createdAt;
  final DateTime? seenAt;
}

class FamilyChallenge {
  const FamilyChallenge({required this.id, required this.title, required this.days, required this.startsOn, required this.people, this.reward});

  factory FamilyChallenge.fromRow(Map<String, dynamic> row) => FamilyChallenge(
        id: row['id'] as String,
        title: (row['title'] as String?) ?? '',
        days: (row['days'] as num?)?.toInt() ?? 5,
        startsOn: schoolDate(row['starts_on']) ?? DateTime.utc(2000),
        people: [for (final id in (row['people'] as List?) ?? const []) id as String],
        reward: row['reward'] as String?,
      );

  final String id;
  final String title;
  final int days;
  final DateTime startsOn;
  final List<String> people;
  final String? reward;

  DateTime get endsOn => startsOn.add(Duration(days: days - 1));
  bool activeOn(DateTime day) => !day.isBefore(startsOn) && !day.isAfter(endsOn);

  Map<String, dynamic> toRow(String familyId, String userId) => {
        'circle_id': familyId,
        'title': title.trim(),
        'days': days,
        'starts_on': isoDate(startsOn),
        'people': people,
        'reward': (reward ?? '').trim().isEmpty ? null : reward!.trim(),
        'created_by': userId,
      };
}

class Checkin {
  const Checkin({required this.challengeId, required this.personId, required this.onDate});
  factory Checkin.fromRow(Map<String, dynamic> row) => Checkin(
        challengeId: row['challenge_id'] as String,
        personId: row['person_id'] as String,
        onDate: schoolDate(row['on_date']) ?? DateTime.utc(2000),
      );
  final String challengeId;
  final String personId;
  final DateTime onDate;
}

class KidDevice {
  const KidDevice({required this.userId, required this.childId, this.label, this.lastSeen});
  factory KidDevice.fromRow(Map<String, dynamic> row) => KidDevice(
        userId: row['user_id'] as String,
        childId: row['child_id'] as String,
        label: row['label'] as String?,
        lastSeen: DateTime.tryParse((row['last_seen'] as String?) ?? ''),
      );
  final String userId;
  final String childId;
  final String? label;
  final DateTime? lastSeen;
}

/// Everything the Kids screens use, for the whole family (parent) or one child (kid app).
class KidsData {
  const KidsData({
    this.missions = const [],
    this.runs = const [],
    this.points = const [],
    this.rewards = const [],
    this.requests = const [],
    this.cheers = const [],
    this.challenges = const [],
    this.checkins = const [],
    this.devices = const [],
  });

  final List<KidMission> missions;
  final List<MissionRun> runs;
  final List<PointEntry> points;
  final List<KidReward> rewards;
  final List<RewardRequest> requests;
  final List<KidCheer> cheers;
  final List<FamilyChallenge> challenges;
  final List<Checkin> checkins;
  final List<KidDevice> devices;

  bool get isEmpty => missions.isEmpty && rewards.isEmpty && challenges.isEmpty;

  int balance(String childId) => points.where((p) => p.childId == childId).fold(0, (s, p) => s + p.delta);

  /// Points earned (not spent) — what levels are made of.
  int earned(String childId) => points.where((p) => p.childId == childId && p.delta > 0 && p.reason != 'adjust').fold(0, (s, p) => s + p.delta);

  int earnedSince(String childId, DateTime from) => points
      .where((p) => p.childId == childId && p.delta > 0 && p.reason != 'adjust' && p.createdAt != null && !p.createdAt!.isBefore(from))
      .fold(0, (s, p) => s + p.delta);

  /// Pro mode: a level for every 100 points earned.
  int level(String childId) => earned(childId) ~/ 100 + 1;
  double levelProgress(String childId) => (earned(childId) % 100) / 100;

  List<KidMission> missionsOf(String childId) => missions.where((m) => m.childId == childId && m.active).toList();

  MissionRun? runFor(String missionId, DateTime day) {
    for (final r in runs) {
      if (r.missionId == missionId && sameDate(r.onDate, day)) return r;
    }
    return null;
  }

  /// Today's missions for a child with what happened to each.
  List<({KidMission mission, MissionRun? run})> today(String childId, DateTime day) {
    final list = [for (final m in missionsOf(childId)) if (m.runsOn(day)) (mission: m, run: runFor(m.id, day))];
    list.sort((a, b) {
      final ad = a.run != null && a.run!.status != RunStatus.redo, bd = b.run != null && b.run!.status != RunStatus.redo;
      if (ad != bd) return ad ? 1 : -1;
      return (a.mission.dueTime ?? '99').compareTo(b.mission.dueTime ?? '99');
    });
    return list;
  }

  /// Done (sent or approved) out of today's missions.
  ({int done, int total}) todayCount(String childId, DateTime day) {
    final t = today(childId, day);
    return (done: t.where((x) => x.run != null && x.run!.status != RunStatus.redo).length, total: t.length);
  }

  /// Days in a row (up to today, or yesterday when today has nothing yet) with at least one mission done.
  int streak(String childId, DateTime today) {
    final doneDays = {for (final r in runs) if (r.childId == childId && r.status != RunStatus.redo) isoDate(r.onDate)};
    var day = doneDays.contains(isoDate(today)) ? today : today.subtract(const Duration(days: 1));
    var n = 0;
    while (doneDays.contains(isoDate(day)) && n < 3650) {
      n++;
      day = day.subtract(const Duration(days: 1));
    }
    return n;
  }

  int doneThisWeek(String childId, DateTime today) {
    final from = today.subtract(Duration(days: today.weekday - 1));
    return runs.where((r) => r.childId == childId && r.status == RunStatus.approved && !r.onDate.isBefore(from)).length;
  }

  List<MissionRun> toReview() => runs.where((r) => r.status == RunStatus.review).toList()
    ..sort((a, b) => (b.doneAt ?? DateTime(2000)).compareTo(a.doneAt ?? DateTime(2000)));

  List<RewardRequest> pending() => requests.where((r) => r.status == 'pending').toList()
    ..sort((a, b) => (b.createdAt ?? DateTime(2000)).compareTo(a.createdAt ?? DateTime(2000)));

  int held(String childId) => requests.where((r) => r.childId == childId && r.status == 'pending').fold(0, (s, r) => s + r.cost);

  KidMission? mission(String id) => missions.where((m) => m.id == id).firstOrNull;
  KidReward? reward(String id) => rewards.where((r) => r.id == id).firstOrNull;
  MissionRun? run(String id) => runs.where((r) => r.id == id).firstOrNull;

  /// The next reward a child is saving for: the cheapest one they can't afford yet.
  KidReward? savingFor(String childId) {
    final b = balance(childId);
    final options = rewards.where((r) => r.isFor(childId) && r.cost > b).toList()..sort((a, b) => a.cost.compareTo(b.cost));
    return options.firstOrNull;
  }

  FamilyChallenge? activeChallenge(DateTime today) {
    final list = challenges.where((c) => c.activeOn(today)).toList()..sort((a, b) => a.endsOn.compareTo(b.endsOn));
    return list.firstOrNull;
  }

  int checkinDays(String challengeId, String personId) =>
      checkins.where((c) => c.challengeId == challengeId && c.personId == personId).length;

  bool checkedIn(String challengeId, String personId, DateTime day) =>
      checkins.any((c) => c.challengeId == challengeId && c.personId == personId && sameDate(c.onDate, day));

  /// Team progress: the fewest days anyone in the challenge has done.
  int teamDays(FamilyChallenge c) => c.people.isEmpty ? 0 : c.people.map((p) => checkinDays(c.id, p)).reduce(math.min);

  List<KidCheer> unseenCheers(String childId) => cheers.where((c) => c.childId == childId && c.seenAt == null).toList();
}

// ── Quiet time (KD23) ─────────────────────────────────────────────────────

class QuietTime {
  const QuietTime({
    this.lock = true,
    this.school = const ('20:30', '07:00'),
    this.weekend = const ('21:30', '08:00'),
    this.limit = 45,
    this.breakMin = 20,
  });

  factory QuietTime.fromJson(Map<String, dynamic> j) {
    (String, String) pair(Object? v, (String, String) fallback) =>
        v is List && v.length == 2 ? ('${v[0]}', '${v[1]}') : fallback;
    return QuietTime(
      lock: j['lock'] != false,
      school: pair(j['school'], ('20:30', '07:00')),
      weekend: pair(j['weekend'], ('21:30', '08:00')),
      limit: (j['limit'] as num?)?.toInt() ?? 45,
      breakMin: (j['break'] as num?)?.toInt() ?? 20,
    );
  }

  final bool lock;

  /// Nights before a school day, and weekend nights: from, to ('HH:MM').
  final (String, String) school;
  final (String, String) weekend;

  /// Daily minutes in the kid app, and how often to nudge a break.
  final int limit;
  final int breakMin;

  Map<String, dynamic> toJson() => {
        'lock': lock,
        'school': [school.$1, school.$2],
        'weekend': [weekend.$1, weekend.$2],
        'limit': limit,
        'break': breakMin,
      };

  QuietTime copyWith({bool? lock, (String, String)? school, (String, String)? weekend, int? limit, int? breakMin}) => QuietTime(
        lock: lock ?? this.lock,
        school: school ?? this.school,
        weekend: weekend ?? this.weekend,
        limit: limit ?? this.limit,
        breakMin: breakMin ?? this.breakMin,
      );

  /// Is the kid app asleep at [now] (family wall time)? School nights are the nights before
  /// [schoolDays] (1 = Monday …); the morning part counts against the night before.
  bool asleepAt(DateTime now, {List<int> schoolDays = const [1, 2, 3, 4, 5]}) {
    if (!lock) return false;
    final t = _min(now);
    final today = DateTime.utc(now.year, now.month, now.day);
    // Evening part: tonight is a school night if tomorrow is a school day.
    final tonight = schoolDays.contains(today.add(const Duration(days: 1)).weekday) ? school : weekend;
    final from = _parse(tonight.$1), to = _parse(tonight.$2);
    if (from > to ? t >= from : (t >= from && t < to)) return true;
    // Morning part: last night's window running into this morning.
    final lastNight = schoolDays.contains(today.weekday) ? school : weekend;
    final lf = _parse(lastNight.$1), lt = _parse(lastNight.$2);
    return lf > lt && t < lt;
  }

  static int _min(DateTime d) => d.hour * 60 + d.minute;
  static int _parse(String hhmm) {
    final p = hhmm.split(':');
    return (int.tryParse(p[0]) ?? 0) * 60 + (int.tryParse(p.length > 1 ? p[1] : '0') ?? 0);
  }
}

String daysLabel(List<int> days, DateTime? dueOn) {
  if (days.isEmpty) return dueOn == null ? 'Once' : 'Once · ${dueOn.day} ${monthNames[dueOn.month - 1].substring(0, 3)}';
  final s = [...days]..sort();
  if (s.length == 7) return 'Every day';
  if (s.join() == '12345') return 'Weekdays';
  if (s.join() == '67') return 'Sat & Sun';
  const n = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  return s.map((d) => n[d - 1]).join(', ');
}

/// "11 years", "8 years"
String ageText(FamilyChild c, DateTime today) {
  final a = c.ageOn(today);
  return a == null ? '' : '$a ${a == 1 ? 'year' : 'years'}';
}

/// A child's school things for Kids Pro.
class KidSchool {
  const KidSchool({this.subjects = const [], this.homework = const [], this.exams = const [], this.timetable});
  final List<SchoolSubject> subjects;
  final List<Homework> homework;
  final List<Exam> exams;
  final Timetable? timetable;

  SchoolSubject? subject(String? id) => subjects.where((s) => s.id == id).firstOrNull;
}
