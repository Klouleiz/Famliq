import 'dart:math' as math;

import 'calendar.dart';
import 'models.dart';

/// School (SC1–SC13): subjects, homework, exams with prep plans, timetables and notes from school.
/// Dates are family calendar dates (UTC-naive); times are 'HH:MM' on the family's wall clock.

enum SubjectKind { math, science, english, arabic, art, music, sport, social, religion, language, computing, other }

extension SubjectKindInfo on SubjectKind {
  String get label => switch (this) {
        SubjectKind.math => 'Math',
        SubjectKind.science => 'Science',
        SubjectKind.english => 'English',
        SubjectKind.arabic => 'Arabic',
        SubjectKind.art => 'Art',
        SubjectKind.music => 'Music',
        SubjectKind.sport => 'PE',
        SubjectKind.social => 'Social studies',
        SubjectKind.religion => 'Islamic studies',
        SubjectKind.language => 'French',
        SubjectKind.computing => 'Computing',
        SubjectKind.other => 'Other',
      };
}

/// Offered for every child until added (SC3, SC10).
const defaultSubjectKinds = [SubjectKind.math, SubjectKind.science, SubjectKind.english, SubjectKind.arabic, SubjectKind.art];

class SchoolSubject {
  const SchoolSubject({required this.id, required this.childId, required this.name, required this.kind, this.teacher});

  factory SchoolSubject.fromRow(Map<String, dynamic> row) => SchoolSubject(
        id: row['id'] as String,
        childId: row['child_id'] as String,
        name: (row['name'] as String?) ?? '',
        kind: SubjectKind.values.firstWhere((k) => k.name == row['kind'], orElse: () => SubjectKind.other),
        teacher: row['teacher'] as String?,
      );

  final String id;
  final String childId;
  final String name;
  final SubjectKind kind;
  final String? teacher;
}

class HomeworkStep {
  const HomeworkStep(this.text, {this.done = false});
  final String text;
  final bool done;
  Map<String, dynamic> toJson() => {'text': text, 'done': done};
  HomeworkStep toggled() => HomeworkStep(text, done: !done);
}

enum HomeworkRemind { none, dayBefore, sameDay }

String _remindKey(HomeworkRemind r) => switch (r) {
      HomeworkRemind.none => 'none',
      HomeworkRemind.dayBefore => 'day_before',
      HomeworkRemind.sameDay => 'same_day',
    };

String homeworkRemindLabel(HomeworkRemind r) => switch (r) {
      HomeworkRemind.none => 'Off',
      HomeworkRemind.dayBefore => 'Day before',
      HomeworkRemind.sameDay => 'On the day',
    };

class Homework {
  const Homework({
    required this.id,
    required this.childId,
    required this.title,
    required this.dueOn,
    this.subjectId,
    this.details,
    this.minutes,
    this.steps = const [],
    this.remind = HomeworkRemind.dayBefore,
    this.vaultDocId,
    this.doneAt,
    this.doneBy,
    this.createdBy,
  });

  factory Homework.fromRow(Map<String, dynamic> row) => Homework(
        id: row['id'] as String,
        childId: row['child_id'] as String,
        subjectId: row['subject_id'] as String?,
        title: (row['title'] as String?) ?? '',
        details: row['details'] as String?,
        dueOn: schoolDate(row['due_on']) ?? DateTime.utc(2000),
        minutes: (row['minutes'] as num?)?.toInt(),
        steps: [
          for (final s in (row['steps'] as List?) ?? const [])
            if (s is Map) HomeworkStep('${s['text'] ?? ''}', done: s['done'] == true),
        ],
        remind: switch (row['remind']) {
          'none' => HomeworkRemind.none,
          'same_day' => HomeworkRemind.sameDay,
          _ => HomeworkRemind.dayBefore,
        },
        vaultDocId: row['vault_doc_id'] as String?,
        doneAt: DateTime.tryParse((row['done_at'] as String?) ?? ''),
        doneBy: row['done_by'] as String?,
        createdBy: row['created_by'] as String?,
      );

  final String id;
  final String childId;
  final String? subjectId;
  final String title;
  final String? details;
  final DateTime dueOn;
  final int? minutes;
  final List<HomeworkStep> steps;
  final HomeworkRemind remind;
  final String? vaultDocId;
  final DateTime? doneAt;
  final String? doneBy;
  final String? createdBy;
  bool get done => doneAt != null;

  Map<String, dynamic> toRow(String familyId) => {
        'circle_id': familyId,
        'child_id': childId,
        'subject_id': subjectId,
        'title': title.trim(),
        'details': (details ?? '').trim().isEmpty ? null : details!.trim(),
        'due_on': isoDate(dueOn),
        'minutes': minutes,
        'steps': [for (final s in steps) s.toJson()],
        'remind': _remindKey(remind),
        'vault_doc_id': vaultDocId,
      };
}

class PrepSession {
  const PrepSession({required this.on, this.at = '18:30', this.minutes = 30, required this.title, this.done = false});

  factory PrepSession.fromJson(Map<dynamic, dynamic> j) => PrepSession(
        on: schoolDate(j['on']) ?? DateTime.utc(2000),
        at: hhmm(j['at'] as String?) ?? '18:30',
        minutes: (j['min'] as num?)?.toInt() ?? 30,
        title: '${j['title'] ?? 'Study'}',
        done: j['done'] == true,
      );

  final DateTime on;
  final String at;
  final int minutes;
  final String title;
  final bool done;

  Map<String, dynamic> toJson() => {'on': isoDate(on), 'at': at, 'min': minutes, 'title': title, 'done': done};
  PrepSession copyWith({bool? done, DateTime? on, String? at, String? title, int? minutes}) => PrepSession(
      on: on ?? this.on, at: at ?? this.at, minutes: minutes ?? this.minutes, title: title ?? this.title, done: done ?? this.done);
  DateTime get start => atTime(on, at);
}

class Exam {
  const Exam({
    required this.id,
    required this.childId,
    required this.topic,
    required this.examOn,
    this.subjectId,
    this.examTime,
    this.prep = const [],
    this.score,
    this.grade,
    this.notes,
    this.eventId,
  });

  factory Exam.fromRow(Map<String, dynamic> row) => Exam(
        id: row['id'] as String,
        childId: row['child_id'] as String,
        subjectId: row['subject_id'] as String?,
        topic: (row['topic'] as String?) ?? '',
        examOn: schoolDate(row['exam_on']) ?? DateTime.utc(2000),
        examTime: hhmm(row['exam_time'] as String?),
        prep: [for (final p in (row['prep'] as List?) ?? const []) if (p is Map) PrepSession.fromJson(p)],
        score: (row['score'] is String) ? double.tryParse(row['score'] as String) : (row['score'] as num?)?.toDouble(),
        grade: row['grade'] as String?,
        notes: row['notes'] as String?,
        eventId: row['event_id'] as String?,
      );

  final String id;
  final String childId;
  final String? subjectId;
  final String topic;
  final DateTime examOn;
  final String? examTime;
  final List<PrepSession> prep;
  final double? score;
  final String? grade;
  final String? notes;
  final String? eventId;

  bool get hasResult => score != null || (grade ?? '').isNotEmpty;
  int get prepDone => prep.where((p) => p.done).length;
  double get ready => prep.isEmpty ? 0 : prepDone / prep.length;
  DateTime get start => atTime(examOn, examTime ?? '08:00');

  /// "78%", "A", "78% · A"
  String? get resultText {
    final parts = [if (score != null) '${_trim(score!)}%', if ((grade ?? '').isNotEmpty) grade!];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  Map<String, dynamic> toRow(String familyId) => {
        'circle_id': familyId,
        'child_id': childId,
        'subject_id': subjectId,
        'topic': topic.trim(),
        'exam_on': isoDate(examOn),
        'exam_time': examTime,
        'prep': [for (final p in prep) p.toJson()],
        'score': score,
        'grade': (grade ?? '').trim().isEmpty ? null : grade!.trim(),
        'notes': (notes ?? '').trim().isEmpty ? null : notes!.trim(),
        'event_id': eventId,
      };

  Exam copyWith({List<PrepSession>? prep, double? score, String? grade, bool clearResult = false, String? eventId}) => Exam(
        id: id,
        childId: childId,
        subjectId: subjectId,
        topic: topic,
        examOn: examOn,
        examTime: examTime,
        prep: prep ?? this.prep,
        score: clearResult ? null : (score ?? this.score),
        grade: clearResult ? null : (grade ?? this.grade),
        notes: notes,
        eventId: eventId ?? this.eventId,
      );
}

String _trim(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

class TimetableSlot {
  const TimetableSlot({required this.day, required this.time, this.subjectId, this.room});

  factory TimetableSlot.fromJson(Map<dynamic, dynamic> j) => TimetableSlot(
        day: (j['d'] as num?)?.toInt() ?? 1,
        time: hhmm(j['t'] as String?) ?? '08:00',
        subjectId: j['s'] as String?,
        room: j['r'] as String?,
      );

  /// 1 = Monday … 7 = Sunday.
  final int day;
  final String time;
  final String? subjectId;
  final String? room;

  Map<String, dynamic> toJson() => {'d': day, 't': time, 's': subjectId, if ((room ?? '').isNotEmpty) 'r': room};
}

class Timetable {
  const Timetable({required this.childId, this.days = const [1, 2, 3, 4, 5], this.slots = const [], this.endsAt, this.pickupEventIds = const []});

  factory Timetable.fromRow(Map<String, dynamic> row) => Timetable(
        childId: row['child_id'] as String,
        days: [for (final d in (row['days'] as List?) ?? const [1, 2, 3, 4, 5]) (d as num).toInt()]..sort(),
        slots: [for (final s in (row['slots'] as List?) ?? const []) if (s is Map) TimetableSlot.fromJson(s)],
        endsAt: hhmm(row['ends_at'] as String?),
        pickupEventIds: [for (final id in (row['pickup_event_ids'] as List?) ?? const []) id as String],
      );

  final String childId;
  final List<int> days;
  final List<TimetableSlot> slots;
  final String? endsAt;
  final List<String> pickupEventIds;

  /// Period start times, in order.
  List<String> get times => ({for (final s in slots) s.time}.toList()..sort());

  List<TimetableSlot> on(int weekday) => slots.where((s) => s.day == weekday && s.subjectId != null).toList()
    ..sort((a, b) => a.time.compareTo(b.time));

  TimetableSlot? at(int weekday, String time) {
    for (final s in slots) {
      if (s.day == weekday && s.time == time) return s;
    }
    return null;
  }

  /// The class running at [now] (family wall time), if any.
  TimetableSlot? current(DateTime now) {
    final list = on(now.weekday);
    final t = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    for (var i = 0; i < list.length; i++) {
      final end = i + 1 < list.length ? list[i + 1].time : (endsAt ?? _plus(list[i].time, 45));
      if (t.compareTo(list[i].time) >= 0 && t.compareTo(end) < 0) return list[i];
    }
    return null;
  }

  Map<String, dynamic> toRow(String familyId) => {
        'child_id': childId,
        'circle_id': familyId,
        'days': days,
        'slots': [for (final s in slots) s.toJson()],
        'ends_at': endsAt,
        'pickup_event_ids': pickupEventIds,
      };
}

String _plus(String hhmm, int minutes) {
  final p = hhmm.split(':');
  final total = int.parse(p[0]) * 60 + int.parse(p[1]) + minutes;
  return '${(total ~/ 60 % 24).toString().padLeft(2, '0')}:${(total % 60).toString().padLeft(2, '0')}';
}

enum NoteKind { permission, meeting, report, notice }

String noteKindLabel(NoteKind k) => switch (k) {
      NoteKind.permission => 'Permission slip',
      NoteKind.meeting => 'Meeting',
      NoteKind.report => 'Report',
      NoteKind.notice => 'Notice',
    };

class SchoolNote {
  const SchoolNote({
    required this.id,
    required this.kind,
    required this.title,
    this.childId,
    this.details,
    this.eventOn,
    this.eventStart,
    this.eventEnd,
    this.actionBy,
    this.response,
    this.respondedBy,
    this.respondedAt,
    this.vaultDocId,
    this.signedDocId,
    this.eventId,
    this.createdAt,
  });

  factory SchoolNote.fromRow(Map<String, dynamic> row) => SchoolNote(
        id: row['id'] as String,
        childId: row['child_id'] as String?,
        kind: NoteKind.values.firstWhere((k) => k.name == row['kind'], orElse: () => NoteKind.notice),
        title: (row['title'] as String?) ?? '',
        details: row['details'] as String?,
        eventOn: schoolDate(row['event_on']),
        eventStart: hhmm(row['event_start'] as String?),
        eventEnd: hhmm(row['event_end'] as String?),
        actionBy: schoolDate(row['action_by']),
        response: row['response'] as String?,
        respondedBy: row['responded_by'] as String?,
        respondedAt: DateTime.tryParse((row['responded_at'] as String?) ?? ''),
        vaultDocId: row['vault_doc_id'] as String?,
        signedDocId: row['signed_doc_id'] as String?,
        eventId: row['event_id'] as String?,
        createdAt: DateTime.tryParse((row['created_at'] as String?) ?? ''),
      );

  final String id;

  /// Null: for all the children.
  final String? childId;
  final NoteKind kind;
  final String title;
  final String? details;
  final DateTime? eventOn;
  final String? eventStart;
  final String? eventEnd;

  /// Sign by / reply by.
  final DateTime? actionBy;

  /// 'signed', 'going', 'not_going', 'done'
  final String? response;
  final String? respondedBy;
  final DateTime? respondedAt;
  final String? vaultDocId;
  final String? signedDocId;
  final String? eventId;
  final DateTime? createdAt;

  bool get needsAction => response == null && (kind == NoteKind.permission || kind == NoteKind.meeting);

  Map<String, dynamic> toRow(String familyId) => {
        'circle_id': familyId,
        'child_id': childId,
        'kind': kind.name,
        'title': title.trim(),
        'details': (details ?? '').trim().isEmpty ? null : details!.trim(),
        'event_on': eventOn == null ? null : isoDate(eventOn!),
        'event_start': eventOn == null ? null : eventStart,
        'event_end': eventOn == null || eventStart == null ? null : eventEnd,
        'action_by': actionBy == null ? null : isoDate(actionBy!),
        'vault_doc_id': vaultDocId,
        'event_id': eventId,
      };
}

// ── Helpers ───────────────────────────────────────────────────────────────

DateTime? schoolDate(Object? v) {
  final text = v as String?;
  if (text == null || text.length < 10) return null;
  return parseWall('${text.substring(0, 10)} 00:00');
}

/// '13:45:00' → '13:45'
String? hhmm(String? v) => v == null || v.length < 5 ? null : v.substring(0, 5);

String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime atTime(DateTime day, String hhmm) {
  final p = hhmm.split(':');
  return DateTime.utc(day.year, day.month, day.day, int.tryParse(p[0]) ?? 0, int.tryParse(p.length > 1 ? p[1] : '0') ?? 0);
}

/// '13:45' → '1:45 PM'
String clock12(String hhmm) {
  final p = hhmm.split(':');
  final h = int.tryParse(p[0]) ?? 0, m = int.tryParse(p.length > 1 ? p[1] : '0') ?? 0;
  return '${h % 12 == 0 ? 12 : h % 12}:${m.toString().padLeft(2, '0')} ${h < 12 ? 'AM' : 'PM'}';
}

String weekdayName(int weekday) => const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][weekday - 1];

/// "Today", "Tomorrow", "Sun", "2 Dec", "Overdue".
String homeworkDue(Homework h, DateTime today) {
  final days = h.dueOn.difference(today).inDays;
  if (days < 0) return h.done ? '${h.dueOn.day} ${monthNames[h.dueOn.month - 1].substring(0, 3)}' : 'Overdue';
  if (days == 0) return 'Today';
  if (days == 1) return 'Tomorrow';
  if (days < 7) return weekdayName(h.dueOn.weekday);
  return '${h.dueOn.day} ${monthNames[h.dueOn.month - 1].substring(0, 3)}';
}

/// "Today", "Tomorrow", "3 days", "2 weeks".
String examCountdown(DateTime examOn, DateTime today) {
  final days = examOn.difference(today).inDays;
  if (days < 0) return 'Done';
  if (days == 0) return 'Today';
  if (days == 1) return 'Tomorrow';
  if (days < 14) return '$days days';
  return '${days ~/ 7} weeks';
}

// ── Prep plans (SC5, SC10) ────────────────────────────────────────────────

const _prepTitles = ['Go over the notes', 'Practice questions', 'Practice test', 'Review mistakes'];

/// Short evening sessions on the free evenings before the exam (the latest ones first), avoiding
/// evenings the child already has something on. Returns the sessions and how many busy evenings were skipped.
({List<PrepSession> sessions, int skipped}) makePrepPlan({
  required DateTime examOn,
  required DateTime today,
  required bool Function(DateTime day) busyEvening,
  int count = 4,
  String at = '18:30',
}) {
  final picked = <DateTime>[];
  var skipped = 0;
  for (var d = examOn.subtract(const Duration(days: 1));
      !d.isBefore(today) && d.isAfter(examOn.subtract(const Duration(days: 15))) && picked.length < count;
      d = d.subtract(const Duration(days: 1))) {
    if (busyEvening(d)) {
      skipped++;
      continue;
    }
    picked.add(d);
  }
  picked.sort();
  final n = picked.length;
  final titles = n >= 4
      ? [..._prepTitles.take(2), for (var i = 2; i < n - 2; i++) 'Practice questions', ..._prepTitles.skip(2)]
      : switch (n) {
          3 => [_prepTitles[0], _prepTitles[2], _prepTitles[3]],
          2 => [_prepTitles[1], _prepTitles[3]],
          1 => [_prepTitles[2]],
          _ => <String>[],
        };
  return (
    sessions: [
      for (var i = 0; i < n; i++)
        PrepSession(on: picked[i], at: at, minutes: titles[i] == 'Practice test' ? 40 : 30, title: titles[i]),
    ],
    skipped: skipped,
  );
}

/// An evening is busy when the child has something between 5 PM and 8 PM.
bool Function(DateTime) busyEveningFor(List<CalItem> items, String childId) => (day) => items.any((i) =>
    i.forIds.contains(childId) &&
    !i.allDay &&
    sameDate(i.start, day) &&
    i.start.hour < 20 &&
    (i.end.hour > 17 || (i.end.hour == 17 && i.end.minute > 0)));

// ── Terms and grades (SC6, SC11) ──────────────────────────────────────────

/// UAE school year: term 1 Aug–Dec, term 2 Jan–Mar, term 3 Apr–Jul.
({int term, DateTime from, DateTime to}) schoolTerm(DateTime d) {
  if (d.month >= 8) return (term: 1, from: DateTime.utc(d.year, 8, 1), to: DateTime.utc(d.year, 12, 31));
  if (d.month <= 3) return (term: 2, from: DateTime.utc(d.year, 1, 1), to: DateTime.utc(d.year, 3, 31));
  return (term: 3, from: DateTime.utc(d.year, 4, 1), to: DateTime.utc(d.year, 7, 31));
}

double? averageScore(Iterable<Exam> exams) {
  final scores = [for (final e in exams) if (e.score != null) e.score!];
  if (scores.isEmpty) return null;
  return scores.reduce((a, b) => a + b) / scores.length;
}

/// This term's average for a child and the change from last term (null when either is missing).
({double? average, double? change, int term}) termAverage(List<Exam> exams, String childId, DateTime today) {
  final t = schoolTerm(today);
  final prev = schoolTerm(t.from.subtract(const Duration(days: 1)));
  bool inTerm(Exam e, ({int term, DateTime from, DateTime to}) term) =>
      e.childId == childId && !e.examOn.isBefore(term.from) && !e.examOn.isAfter(term.to);
  final now = averageScore(exams.where((e) => inTerm(e, t)));
  final before = averageScore(exams.where((e) => inTerm(e, prev)));
  return (average: now, change: now == null || before == null ? null : now - before, term: t.term);
}

/// Latest result for a subject (exams with a score or grade), newest first.
List<Exam> resultsFor(List<Exam> exams, String subjectId) =>
    exams.where((e) => e.subjectId == subjectId && e.hasResult).toList()..sort((a, b) => b.examOn.compareTo(a.examOn));

/// "Math dipped after fractions. The next prep plan can focus on that." (null when nothing dipped)
String? gradesNote(List<Exam> exams, List<SchoolSubject> subjects) {
  for (final s in subjects) {
    final r = resultsFor(exams, s.id).where((e) => e.score != null).toList();
    if (r.length < 2) continue;
    final rest = averageScore(r.skip(1))!;
    if (rest - r.first.score! >= 5) {
      return '${s.name} dipped after ${r.first.topic.toLowerCase()}. The next prep plan can focus on that.';
    }
  }
  return null;
}

String gradeColorKey(double? score) => score == null ? 'none' : score >= 85 ? 'high' : score >= 70 ? 'mid' : 'low';

// ── Insights (SC1) ────────────────────────────────────────────────────────

/// "Math worksheet is due tomorrow and Alward has Football at 4:30 PM. Do it right after school?"
String? schoolNote({
  required String childName,
  required List<Homework> homework,
  required List<Exam> exams,
  required List<CalItem> childItems,
  required String Function(String? subjectId) subjectName,
  required DateTime now,
}) {
  final today = DateTime.utc(now.year, now.month, now.day);
  final tomorrow = today.add(const Duration(days: 1));
  final dueTomorrow = homework.where((h) => !h.done && sameDate(h.dueOn, tomorrow)).toList();
  final later = childItems
      .where((i) => !i.allDay && sameDate(i.start, today) && i.start.isAfter(now) && i.start.hour >= 12)
      .toList()
    ..sort((a, b) => a.start.compareTo(b.start));
  if (dueTomorrow.isNotEmpty && later.isNotEmpty) {
    final h = dueTomorrow.first;
    final what = [subjectName(h.subjectId), h.title.split(':').first.toLowerCase()].where((s) => s.isNotEmpty).join(' ');
    final t = later.first.start;
    final time = clock12('${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}');
    return '$what is due tomorrow and $childName has ${later.first.title} at $time. Do it right after school?';
  }
  final soon = exams.where((e) => !e.hasResult && !e.examOn.isBefore(today) && e.examOn.difference(today).inDays <= 3).toList()
    ..sort((a, b) => a.examOn.compareTo(b.examOn));
  if (soon.isNotEmpty) {
    final e = soon.first;
    final left = e.prep.length - e.prepDone;
    final when = examCountdown(e.examOn, today).toLowerCase();
    final subject = subjectName(e.subjectId);
    final name = subject.isEmpty ? e.topic : '$subject exam';
    if (e.prep.isNotEmpty && left > 0) return '$name ${when == 'today' || when == 'tomorrow' ? when : 'in $when'} — $left prep ${left == 1 ? 'session' : 'sessions'} left.';
  }
  if (dueTomorrow.length > 1) return '${dueTomorrow.length} pieces of homework are due tomorrow.';
  return null;
}

/// Homework shown on School home: open or due this week, done ones from the last few days.
List<Homework> homeworkThisWeek(List<Homework> all, String childId, DateTime today) {
  final weekEnd = today.add(const Duration(days: 7));
  return all
      .where((h) =>
          h.childId == childId &&
          ((!h.done && !h.dueOn.isAfter(weekEnd)) ||
              (h.done && !h.dueOn.isBefore(today.subtract(const Duration(days: 2))) && !h.dueOn.isAfter(weekEnd))))
      .toList()
    ..sort((a, b) {
      if (a.done != b.done) return a.done ? 1 : -1;
      return a.dueOn.compareTo(b.dueOn);
    });
}

int clampCount(int v) => math.max(1, math.min(6, v));
