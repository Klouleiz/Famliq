import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../data/calendar.dart';
import '../data/famliq_api.dart';
import '../data/health.dart';
import '../data/models.dart';
import '../data/pay.dart';
import '../data/kids.dart';
import 'kid_session.dart';
import '../data/school.dart';

/// One place for the selected family and its data, shared by every tab and sub-page.
class FamilyController extends ChangeNotifier {
  FamilyController({
    required this.api,
    required List<Family> families,
    required this.userId,
    required this.email,
    required this.reloadFamilies,
    String? myName,
    FamilySnapshot? data,
  })  : _families = families,
        _familyId = families.first.id,
        _myName = myName,
        _data = data;

  final FamliqApi api;
  final String userId;
  final String email;

  /// Re-reads the family list (after creating, joining or deleting a family).
  final Future<void> Function({String? select}) reloadFamilies;

  List<Family> _families;
  String _familyId;
  FamilySnapshot? _data;
  Object? _error;
  bool _loading = false;
  String? _myName;
  int _request = 0;

  List<Family> get families => _families;
  Family get family => _families.firstWhere((f) => f.id == _familyId, orElse: () => _families.first);
  FamilySnapshot? get data => _data;
  Object? get error => _error;
  bool get loading => _loading;
  bool get isOwner => family.ownerId == userId;

  /// '' when not set; null when the server has no names yet.
  String? get myName => _myName;
  bool get namesSupported => _myName != null;
  String get displayName => (_myName ?? '').trim().isEmpty ? 'Add your name' : _myName!.trim();
  String get roleLabel => isOwner ? 'Organizer' : 'Member';

  List<Pickup> get needsMe => (_data?.pickups ?? const <Pickup>[])
      .where((p) => p.assigneeId == userId && p.status == PickupStatus.pending)
      .toList();

  /// Pickups to answer plus payments that need this adult (late or due soon).
  int get needsMeCount => needsMe.length + paymentsForMe().length + schoolAlerts().length + kidsWaiting;

  String nameFor(String id) => _data?.nameFor(id, ownerId: family.ownerId) ?? 'Family member';
  String labelFor(String id) =>
      _data?.memberLabel(id, currentUserId: userId, ownerId: family.ownerId) ?? (id == userId ? 'You' : 'Family member');

  void updateFamilies(List<Family> families, {String? select}) {
    if (families.isEmpty) return;
    _families = families;
    if (select != null && families.any((f) => f.id == select)) {
      _familyId = select;
    } else if (!families.any((f) => f.id == _familyId)) {
      _familyId = families.first.id;
    }
    load();
  }

  void select(String familyId) {
    if (familyId == _familyId) return;
    _familyId = familyId;
    _data = null;
    load();
  }

  Future<void> load() async {
    final request = ++_request;
    _loading = true;
    notifyListeners();
    try {
      final results = await Future.wait<Object?>([api.snapshot(family.id), api.myName()]);
      if (request != _request) return; // a newer load (or family switch) started meanwhile
      _data = results[0] as FamilySnapshot;
      _myName = results[1] as String?;
      _error = null;
    } catch (error) {
      if (request != _request) return;
      _error = error;
    } finally {
      if (request == _request) {
        _loading = false;
        notifyListeners();
      }
    }
  }

  Future<void> setName(String name) async {
    await api.setName(name);
    _myName = name.trim();
    notifyListeners();
    await load();
  }

  Future<void> respond(Pickup pickup, {required bool accept}) async {
    await api.respond(pickup.id, accept: accept);
    await load();
  }

  /// Returns the 16-character code to share.
  Future<String> invite(String email) async {
    final code = await api.invite(family.id, email);
    await load();
    return code;
  }

  Future<void> revoke(Invite invite) async {
    await api.revokeInvite(invite.id);
    await load();
  }

  // ── Calendar ──────────────────────────────────────────────────────────────

  /// The family's current wall time (UTC-naive).
  DateTime familyNow() {
    final d = _data;
    if (d != null) return d.familyNow();
    final n = DateTime.now();
    return DateTime.utc(n.year, n.month, n.day, n.hour, n.minute);
  }

  List<String> get memberIds => [for (final m in _data?.members ?? const <Member>[]) m.userId];

  List<CalItem> itemsBetween(DateTime from, DateTime to) => calendarItems(
        events: _data?.events ?? const [],
        pickups: _data?.pickups ?? const [],
        documents: _data?.vault ?? const [],
        from: from,
        to: to,
      );

  List<CalItem> itemsOn(DateTime day) {
    final d = dayOf(day);
    return itemsBetween(d, d.add(const Duration(days: 1)));
  }

  /// Next things on the calendar from now (for Home's "Coming up").
  List<CalItem> upcoming({int count = 3, int days = 14}) {
    final now = familyNow();
    return itemsBetween(dayOf(now), dayOf(now).add(Duration(days: days)))
        .where((i) => i.allDay ? !i.end.isBefore(dayOf(now)) : i.end.isAfter(now))
        .take(count)
        .toList();
  }

  bool canEdit(FamilyEvent e) => isOwner || e.createdBy == userId;

  Future<String> saveEvent({
    String? eventId,
    required String title,
    required EventCategory category,
    required DateTime start,
    required DateTime end,
    required bool allDay,
    String? location,
    String? notes,
    String? driverId,
    List<String> forIds = const [],
    required bool weekly,
  }) async {
    final id = await api.saveEvent(
      familyId: family.id,
      eventId: eventId,
      title: title,
      category: category,
      localStart: wallParam(start),
      localEnd: wallParam(end),
      allDay: allDay,
      location: location,
      notes: notes,
      driverId: driverId,
      forIds: forIds,
      weekly: weekly,
    );
    await load();
    return id;
  }

  Future<void> deleteEvent(FamilyEvent e) async {
    await api.deleteEvent(e.id);
    await load();
  }

  /// Changes only the driver of an event (CA5 fix).
  Future<void> setDriver(FamilyEvent e, String? driverId) => saveEvent(
        eventId: e.id,
        title: e.title,
        category: e.category,
        start: e.start,
        end: e.end,
        allDay: e.allDay,
        location: e.location,
        notes: e.notes,
        driverId: driverId,
        forIds: e.forIds,
        weekly: e.weekly,
      );

  // ── People: adults and children ─────────────────────────────────────────

  /// Everyone in the family: adults (members) first, then children.
  List<Person> get people => [
        for (final m in _data?.members ?? const <Member>[])
          Person(id: m.userId, name: m.userId == userId ? 'Me' : nameFor(m.userId), isChild: false),
        for (final c in _data?.children ?? const <FamilyChild>[]) Person(id: c.id, name: c.name, isChild: true),
      ];

  bool isChild(String id) => _data?.child(id) != null;
  int? ageOf(String id) {
    final kid = _data?.child(id);
    final born = kid?.bornOn ?? _data?.healthOf(id)?.bornOn;
    if (born == null) return null;
    return FamilyChild(id: id, name: '', bornOn: born).ageOn(familyToday());
  }

  Future<String> saveChild({String? childId, required String name, DateTime? bornOn}) async {
    final id = await api.saveChild(family.id, childId: childId, name: name, bornOn: bornOn == null ? null : dateParam(bornOn));
    await load();
    return id;
  }

  Future<void> deleteChild(String childId) async {
    await api.deleteChild(childId);
    await load();
  }

  bool canRemoveChild(FamilyChild c) => isOwner || c.createdBy == userId;

  String? phoneOf(String id) => _data?.member(id)?.phone;

  Future<void> setPhone(String? phone) async {
    await api.setPhone(phone);
    await load();
  }

  // ── Health ───────────────────────────────────────────────────────────────

  bool canEditHealth(String personId) => personId == userId || isChild(personId) || isOwner;
  HealthProfile? healthOf(String personId) => _data?.healthOf(personId);
  List<Medicine> get medicines => _data?.medicines ?? const [];
  List<DoseLog> get doses => _data?.doses ?? const [];
  List<Vaccination> get vaccinations => _data?.vaccinations ?? const [];
  List<Medicine> medicinesOf(String personId) => [for (final m in medicines) if (m.personId == personId) m];
  List<DoseSlot> dosesToday() => dosesOn(familyToday(), medicines, doses, familyNow());
  bool canEditMedicine(Medicine m) => m.createdBy == userId || isOwner || m.personId == userId;

  /// Upcoming health visits (health-category calendar events), soonest first.
  List<CalItem> healthVisits({bool past = false}) {
    final now = familyNow();
    final from = past ? dayOf(now).subtract(const Duration(days: 365)) : dayOf(now);
    final to = past ? dayOf(now).add(const Duration(days: 1)) : dayOf(now).add(const Duration(days: 365));
    final items = calendarItems(events: _data?.events ?? const [], pickups: const [], from: from, to: to)
        .where((i) => i.category == EventCategory.health && (past ? i.end.isBefore(now) : !i.end.isBefore(now)))
        .toList();
    return past ? items.reversed.toList() : items;
  }

  Future<void> saveHealthProfile(HealthProfile h) async {
    await api.saveHealthProfile(family.id, h);
    await load();
  }

  Future<void> saveMedicine(Medicine m, {bool isNew = false}) async {
    await api.saveMedicine(family.id, m, isNew: isNew);
    await load();
  }

  Future<void> setMedicineActive(Medicine m, bool active) async {
    await api.setMedicineActive(m.id, active);
    await load();
  }

  Future<void> logDose(DoseSlot slot, DoseStatus? status) async {
    await api.logDose(slot.medicine.id, slot.day, slot.time, status?.name);
    await load();
  }

  Future<void> saveVaccination(Vaccination v, {bool isNew = false}) async {
    await api.saveVaccination(family.id, v, isNew: isNew);
    await load();
  }

  Future<void> deleteVaccination(Vaccination v) async {
    await api.deleteVaccination(v.id);
    await load();
  }

  // ── Pay tracker ──────────────────────────────────────────────────────────

  PaySettings get paySettings => _data?.paySettings ?? const PaySettings();
  String get currency => paySettings.currency;
  List<PayItem> get payItems => _data?.payItems ?? const [];
  List<PayRecord> get payRecords => _data?.payRecords ?? const [];

  /// The organizer always sees it; other adults unless the organizer hid it from them.
  bool get canSeePay => isOwner || !paySettings.hiddenFrom.contains(userId);
  bool canEditPay(PayItem i) => isOwner || i.createdBy == userId;
  bool canUndoPay(PayRecord r, PayItem i) =>
      isOwner || r.createdBy == userId || r.paidBy == userId || i.createdBy == userId;

  PayItem? payItem(String id) {
    for (final i in payItems) {
      if (i.id == id) return i;
    }
    return null;
  }

  List<PayRecord> recordsOf(String itemId) =>
      [for (final r in payRecords) if (r.itemId == itemId) r]..sort((a, b) => b.dueOn.compareTo(a.dueOn));

  /// Adults who can see the Pay tracker (they can be the one who pays).
  List<Person> get payPeople => [
        for (final m in _data?.members ?? const <Member>[])
          if (m.userId == family.ownerId || !paySettings.hiddenFrom.contains(m.userId))
            Person(id: m.userId, name: m.userId == userId ? 'Me' : nameFor(m.userId), isChild: false),
      ];

  PaySummary paySummaryNow() => paySummary(payItems, payRecords, familyToday());

  /// Payments that need this adult: late or within the reminder window, paid by them or by no one in particular.
  List<PayDue> paymentsForMe() {
    if (!canSeePay) return const [];
    final today = familyToday();
    final s = paySummaryNow();
    return [
      ...s.late,
      ...s.upcoming.where((d) => d.dueOn.difference(today).inDays <= (d.item.remindDays ?? paySettings.remindDays)),
    ].where((d) => !d.item.autoPay && (d.item.payerId == null || d.item.payerId == userId)).toList();
  }

  Future<String> savePayItem(PayItem i, {bool isNew = false}) async {
    final id = await api.savePayItem(family.id, i, isNew: isNew);
    await load();
    return id;
  }

  Future<void> deletePayItem(PayItem i) async {
    await api.deletePayItem(i.id);
    await load();
  }

  /// PT7 — records a payment; a receipt goes to the Vault's Bills folder first and is linked to it.
  Future<void> markPaid(
    PayDue due, {
    required DateTime paidOn,
    required double amount,
    String? paidBy,
    Uint8List? receiptBytes,
    String? receiptName,
    String? receiptMime,
  }) async {
    String? receipt;
    if (receiptBytes != null && receiptName != null && receiptMime != null) {
      receipt = await addDocument(
        title: '${due.item.title} receipt · ${monthYear(due.dueOn)}',
        folder: VaultFolder.bills,
        private: false,
        remind: false,
        bytes: receiptBytes,
        fileName: receiptName,
        mime: receiptMime,
      );
    }
    try {
      await api.markPaid(
        itemId: due.item.id,
        dueOn: due.dueOn,
        paidOn: paidOn,
        amount: amount,
        paidBy: paidBy,
        receiptDocId: receipt ?? due.record?.receiptDocId,
      );
    } catch (_) {
      final doc = receipt == null ? null : document(receipt);
      if (doc != null) {
        try {
          await deleteDocument(doc);
        } catch (_) {}
      }
      rethrow;
    }
    await load();
  }

  Future<void> undoPayment(PayRecord r) async {
    await api.undoPayRecord(r.id);
    await load();
  }

  Future<void> savePaySettings(PaySettings s) async {
    await api.savePaySettings(family.id, s);
    await load();
  }

  // ── School ───────────────────────────────────────────────────────────────

  List<FamilyChild> get kids => _data?.children ?? const [];
  List<SchoolSubject> get allSubjects => _data?.subjects ?? const [];
  List<Homework> get allHomework => _data?.homework ?? const [];
  List<Exam> get allExams => _data?.exams ?? const [];
  List<SchoolNote> get allSchoolNotes => _data?.schoolNotes ?? const [];
  bool get hasSchool =>
      allHomework.isNotEmpty || allExams.isNotEmpty || allSchoolNotes.isNotEmpty || (_data?.timetables ?? const []).isNotEmpty;

  List<SchoolSubject> subjectsOf(String childId) => [for (final s in allSubjects) if (s.childId == childId) s];
  SchoolSubject? subject(String? id) {
    if (id == null) return null;
    for (final s in allSubjects) {
      if (s.id == id) return s;
    }
    return null;
  }

  String subjectName(String? id) => subject(id)?.name ?? '';
  Homework? homework(String id) => allHomework.where((h) => h.id == id).firstOrNull;
  Exam? exam(String id) => allExams.where((e) => e.id == id).firstOrNull;
  SchoolNote? schoolNote(String id) => allSchoolNotes.where((n) => n.id == id).firstOrNull;
  Timetable? timetableOf(String childId) => (_data?.timetables ?? const <Timetable>[]).where((t) => t.childId == childId).firstOrNull;

  List<Exam> examsOf(String childId) => [for (final e in allExams) if (e.childId == childId) e]
    ..sort((a, b) => a.examOn.compareTo(b.examOn));

  /// Calendar items for one child (events marked "for" them, and their pickups).
  List<CalItem> itemsForChild(String childId, DateTime from, DateTime to) =>
      itemsBetween(from, to).where((i) => i.forIds.contains(childId)).toList();

  /// The subject for [kind] (or [name]) for this child, added if it isn't there yet.
  Future<String> ensureSubject(String childId, {required SubjectKind kind, String? name, String? teacher}) async {
    final wanted = (name ?? kind.label).trim();
    for (final s in subjectsOf(childId)) {
      if (s.name.toLowerCase() == wanted.toLowerCase()) return s.id;
    }
    return api.insertRow('school_subjects', {
      'circle_id': family.id,
      'child_id': childId,
      'name': wanted,
      'kind': kind.name,
      'teacher': (teacher ?? '').trim().isEmpty ? null : teacher!.trim(),
    });
  }

  Future<void> saveSubject(SchoolSubject s, {bool isNew = false}) async {
    final row = {
      'circle_id': family.id,
      'child_id': s.childId,
      'name': s.name.trim(),
      'kind': s.kind.name,
      'teacher': (s.teacher ?? '').trim().isEmpty ? null : s.teacher!.trim(),
    };
    if (isNew) {
      await api.insertRow('school_subjects', row);
    } else {
      await api.updateRow('school_subjects', s.id, row);
    }
    await load();
  }

  Future<void> deleteSubject(SchoolSubject s) async {
    await api.deleteRow('school_subjects', s.id);
    await load();
  }

  Future<String> saveHomework(Homework h, {bool isNew = false}) async {
    final id = isNew ? await api.insertRow('school_homework', h.toRow(family.id)) : h.id;
    if (!isNew) await api.updateRow('school_homework', h.id, h.toRow(family.id));
    await load();
    return id;
  }

  Future<void> setHomeworkDone(Homework h, bool done) async {
    await api.updateRow('school_homework', h.id, {
      'done_at': done ? DateTime.now().toUtc().toIso8601String() : null,
      'done_by': done ? userId : null,
    });
    await load();
  }

  Future<void> setHomeworkSteps(Homework h, List<HomeworkStep> steps) async {
    await api.updateRow('school_homework', h.id, {'steps': [for (final s in steps) s.toJson()]});
    await load();
  }

  Future<void> deleteHomework(Homework h) async {
    await api.deleteRow('school_homework', h.id);
    await load();
  }

  /// Saves an exam; with [addToCalendar] it also keeps a matching School event on the family calendar.
  Future<String> saveExam(Exam e, {bool isNew = false, bool addToCalendar = false}) async {
    var exam = e;
    final existing = exam.eventId == null ? null : _data?.events.where((x) => x.id == exam.eventId).firstOrNull;
    if (addToCalendar) {
      final subject = subjectName(exam.subjectId);
      final allDay = exam.examTime == null;
      final start = allDay ? exam.examOn : atTime(exam.examOn, exam.examTime!);
      final eventId = await api.saveEvent(
        familyId: family.id,
        eventId: existing?.id,
        title: subject.isEmpty ? 'Exam — ${exam.topic}' : '$subject exam — ${exam.topic}',
        category: EventCategory.school,
        localStart: wallParam(start),
        localEnd: wallParam(start.add(allDay ? const Duration(hours: 23, minutes: 59) : const Duration(hours: 1))),
        allDay: allDay,
        location: null,
        notes: null,
        driverId: null,
        forIds: [exam.childId],
        weekly: false,
      );
      exam = exam.copyWith(eventId: eventId);
    } else if (existing != null) {
      try {
        await api.deleteEvent(existing.id);
      } catch (_) {}
      exam = Exam(
        id: exam.id, childId: exam.childId, subjectId: exam.subjectId, topic: exam.topic, examOn: exam.examOn,
        examTime: exam.examTime, prep: exam.prep, score: exam.score, grade: exam.grade, notes: exam.notes,
      );
    }
    final id = isNew ? await api.insertRow('school_exams', exam.toRow(family.id)) : exam.id;
    if (!isNew) await api.updateRow('school_exams', exam.id, exam.toRow(family.id));
    await load();
    return id;
  }

  Future<void> updatePrep(Exam e, List<PrepSession> prep) async {
    await api.updateRow('school_exams', e.id, {'prep': [for (final p in prep) p.toJson()]});
    await load();
  }

  Future<void> setExamResult(Exam e, {double? score, String? grade}) async {
    await api.updateRow('school_exams', e.id, {'score': score, 'grade': (grade ?? '').trim().isEmpty ? null : grade!.trim()});
    await load();
  }

  Future<void> deleteExam(Exam e) async {
    if (e.eventId != null) {
      try {
        await api.deleteEvent(e.eventId!);
      } catch (_) {}
    }
    await api.deleteRow('school_exams', e.id);
    await load();
  }

  /// Saves a timetable; with [pickups] it keeps one weekly "School pick-up" event per school day at the end time.
  Future<void> saveTimetable(Timetable t, {required bool pickups}) async {
    final known = {for (final e in _data?.events ?? const <FamilyEvent>[]) e.id};
    for (final id in t.pickupEventIds.where(known.contains)) {
      try {
        await api.deleteEvent(id);
      } catch (_) {}
    }
    final ids = <String>[];
    final ends = t.endsAt;
    if (pickups && ends != null) {
      final today = familyToday();
      final child = kids.where((k) => k.id == t.childId).firstOrNull;
      for (final day in t.days) {
        final first = today.add(Duration(days: (day - today.weekday) % 7));
        final start = atTime(first, ends);
        ids.add(await api.saveEvent(
          familyId: family.id,
          eventId: null,
          title: 'School pick-up${child == null ? '' : ' · ${child.name}'}',
          category: EventCategory.school,
          localStart: wallParam(start),
          localEnd: wallParam(start.add(const Duration(minutes: 30))),
          allDay: false,
          location: null,
          notes: null,
          driverId: null,
          forIds: [t.childId],
          weekly: true,
        ));
      }
    }
    await api.saveTimetable(Timetable(childId: t.childId, days: t.days, slots: t.slots, endsAt: t.endsAt, pickupEventIds: ids)
        .toRow(family.id));
    await load();
  }

  Future<String> saveSchoolNote(SchoolNote n, {bool isNew = false, bool addToCalendar = false}) async {
    var row = n.toRow(family.id);
    final existing = n.eventId == null ? null : _data?.events.where((x) => x.id == n.eventId).firstOrNull;
    final on = n.eventOn;
    if (addToCalendar && on != null) {
      final allDay = n.eventStart == null;
      final start = atTime(on, n.eventStart ?? '00:00');
      final end = allDay ? start.add(const Duration(hours: 23, minutes: 59)) : atTime(on, n.eventEnd ?? _plusHour(n.eventStart!));
      final eventId = await api.saveEvent(
        familyId: family.id,
        eventId: existing?.id,
        title: n.title.trim(),
        category: EventCategory.school,
        localStart: wallParam(start),
        localEnd: wallParam(end),
        allDay: allDay,
        location: null,
        notes: null,
        driverId: null,
        forIds: n.childId == null ? [for (final k in kids) k.id] : [n.childId!],
        weekly: false,
      );
      row = {...row, 'event_id': eventId};
    } else if (existing != null && !addToCalendar) {
      try {
        await api.deleteEvent(existing.id);
      } catch (_) {}
      row = {...row, 'event_id': null};
    }
    final id = isNew ? await api.insertRow('school_notes', row) : n.id;
    if (!isNew) await api.updateRow('school_notes', n.id, row);
    await load();
    return id;
  }

  static String _plusHour(String hhmm) {
    final h = (int.tryParse(hhmm.split(':').first) ?? 0) + 1;
    return '${(h > 23 ? 23 : h).toString().padLeft(2, '0')}:${h > 23 ? '59' : hhmm.split(':').last}';
  }

  /// Sign, RSVP or mark done; [signedDocId] links the signed slip saved in the Vault.
  Future<void> respondToNote(SchoolNote n, String? response, {String? signedDocId}) async {
    await api.updateRow('school_notes', n.id, {
      'response': response,
      'responded_by': response == null ? null : userId,
      'responded_at': response == null ? null : DateTime.now().toUtc().toIso8601String(),
      if (signedDocId != null) 'signed_doc_id': signedDocId,
    });
    await load();
  }

  Future<void> deleteSchoolNote(SchoolNote n) async {
    if (n.eventId != null) {
      try {
        await api.deleteEvent(n.eventId!);
      } catch (_) {}
    }
    await api.deleteRow('school_notes', n.id);
    await load();
  }

  /// A file for school (homework page, report card, signed slip) — saved in Vault › School for the family.
  Future<String> addSchoolFile({required String title, required Uint8List bytes, required String fileName, required String mime}) =>
      addDocument(title: title, folder: VaultFolder.school, private: false, remind: false, bytes: bytes, fileName: fileName, mime: mime);

  /// What needs an adult's attention at school: slips to sign, meetings to answer, homework due, exams soon.
  List<({String title, String subtitle, bool urgent, Object target})> schoolAlerts() {
    final today = familyToday();
    final out = <({String title, String subtitle, bool urgent, Object target})>[];
    String who(String? childId) => childId == null ? 'All the children' : nameFor(childId);
    for (final n in allSchoolNotes.where((n) => n.needsAction)) {
      final by = n.actionBy;
      out.add((
        title: n.kind == NoteKind.permission ? 'Sign: ${n.title}' : 'Reply: ${n.title}',
        subtitle: [who(n.childId), if (by != null) 'by ${weekdayName(by.weekday)} ${by.day} ${monthNames[by.month - 1].substring(0, 3)}']
            .join(' · '),
        urgent: by != null && !by.isAfter(today.add(const Duration(days: 1))),
        target: n,
      ));
    }
    for (final h in allHomework.where((h) => !h.done && h.remind != HomeworkRemind.none)) {
      final days = h.dueOn.difference(today).inDays;
      final show = days < 0 ? days >= -3 : (h.remind == HomeworkRemind.sameDay ? days == 0 : days <= 1);
      if (!show) continue;
      out.add((
        title: '${h.title} · ${homeworkDue(h, today).toLowerCase()}',
        subtitle: [nameFor(h.childId), if (subjectName(h.subjectId).isNotEmpty) subjectName(h.subjectId)].join(' · '),
        urgent: days <= 0,
        target: h,
      ));
    }
    for (final e in allExams.where((e) => !e.hasResult)) {
      final days = e.examOn.difference(today).inDays;
      if (days < 0 || days > 2) continue;
      final subject = subjectName(e.subjectId);
      out.add((
        title: '${subject.isEmpty ? e.topic : '$subject exam'} ${examCountdown(e.examOn, today).toLowerCase()}',
        subtitle: [nameFor(e.childId), if (e.prep.isNotEmpty) 'prep ${e.prepDone} of ${e.prep.length}'].join(' · '),
        urgent: days == 0,
        target: e,
      ));
    }
    return out;
  }

  // ── Kids ─────────────────────────────────────────────────────────────────

  KidsData get kidsData => _data?.kids ?? const KidsData();
  FamilyChild? kid(String id) => kids.where((k) => k.id == id).firstOrNull;

  /// What waits for a parent: photos to review and reward requests.
  int get kidsWaiting => kidsData.toReview().length + kidsData.pending().length;

  Future<void> saveMission(KidMission m, {List<String>? forChildren}) async {
    if (m.id.isEmpty) {
      for (final child in forChildren ?? [m.childId]) {
        await api.insertRow('kid_missions', KidMission(
          id: '', childId: child, title: m.title, points: m.points, days: m.days, dueOn: m.dueOn, dueTime: m.dueTime,
          needsPhoto: m.needsPhoto,
        ).toRow(family.id, userId));
      }
    } else {
      final row = m.toRow(family.id, userId)..remove('created_by');
      await api.updateRow('kid_missions', m.id, row);
    }
    await load();
  }

  /// A parent ticks a mission off for the child (points land straight away).
  Future<void> markMissionDone(KidMission m, DateTime day) async {
    await api.kidMarkDone(m.id, day, byKid: false);
    await load();
  }

  Future<void> deleteMission(KidMission m) async {
    await api.deleteRow('kid_missions', m.id);
    await load();
  }

  Future<void> saveReward(KidReward r) async {
    if (r.id.isEmpty) {
      await api.insertRow('kid_rewards', r.toRow(family.id, userId));
    } else {
      await api.updateRow('kid_rewards', r.id, r.toRow(family.id, userId)..remove('created_by'));
    }
    await load();
  }

  Future<void> deleteReward(KidReward r) async {
    await api.deleteRow('kid_rewards', r.id);
    await load();
  }

  Future<void> reviewRun(MissionRun r, {required bool approve, String? note, bool keepPoints = true}) async {
    await api.reviewKidRun(r.id, approve: approve, note: note, keepPoints: keepPoints);
    await load();
  }

  Future<void> decideRequest(RewardRequest q, bool approve) async {
    await api.decideRewardRequest(q.id, approve);
    await load();
  }

  Future<void> sendCheer(String childId, {String? badge, int points = 0, String? note}) async {
    await api.sendKidCheer(childId, badge: badge, points: points, note: note);
    await load();
  }

  Future<void> saveChallenge(FamilyChallenge c) async {
    if (c.id.isEmpty) {
      await api.insertRow('family_challenges', c.toRow(family.id, userId));
    } else {
      await api.updateRow('family_challenges', c.id, c.toRow(family.id, userId)..remove('created_by'));
    }
    await load();
  }

  Future<void> deleteChallenge(FamilyChallenge c) async {
    await api.deleteRow('family_challenges', c.id);
    await load();
  }

  Future<void> checkin(FamilyChallenge c, String personId, DateTime day, bool done) async {
    await api.challengeCheckin(c.id, personId, day, done);
    await load();
  }

  Future<void> saveKidSettings(FamilyChild c, {required String mode, DateTime? proOn, required QuietTime quiet, bool resetPoints = false}) async {
    await api.saveKidSettings(c.id, mode: mode, proOn: proOn, quiet: quiet.toJson(), resetPoints: resetPoints);
    await load();
  }

  Future<String> kidDeviceCode(String childId) => api.kidDeviceCode(childId);

  Future<void> removeKidDevice(KidDevice d) async {
    await api.removeKidDevice(d.userId);
    await load();
  }

  /// Kids mode on this phone (KD, ON16): the child using the kids app, or null.
  final ValueNotifier<String?> kidsMode = ValueNotifier<String?>(null);

  Future<void> restoreKidsMode() async => kidsMode.value = await KidsModeStore.activeChild(userId, family.id);

  Future<void> enterKidsMode(String childId) async {
    await KidsModeStore.enter(userId, family.id, childId);
    kidsMode.value = childId;
  }

  Future<void> exitKidsMode() async {
    await KidsModeStore.exit(userId);
    kidsMode.value = null;
  }

  @override
  void dispose() {
    kidsMode.dispose();
    super.dispose();
  }

  final Map<String, Uint8List> _kidPhotos = {};
  Future<Uint8List> kidPhoto(String path) async => _kidPhotos[path] ??= await api.downloadKidPhoto(path);
  @visibleForTesting
  void cacheKidPhoto(String path, Uint8List bytes) => _kidPhotos[path] = bytes;

  // ── Vault ────────────────────────────────────────────────────────────────

  final Map<String, Uint8List> _files = {};

  /// Previews and tests: put a file in the cache so no download happens.
  @visibleForTesting
  void cacheFile(String path, Uint8List bytes) => _files[path] = bytes;

  List<VaultDoc> get vault => _data?.vault ?? const [];
  VaultDoc? document(String id) {
    for (final d in vault) {
      if (d.id == id) return d;
    }
    return null;
  }

  bool canEditDoc(VaultDoc d) => d.createdBy == userId || (isOwner && !d.private);

  /// Today's date in the family's timezone.
  DateTime familyToday() => dayOf(familyNow());

  /// Documents expiring within [days] days (or already expired), soonest first.
  List<VaultDoc> expiringWithin(int days) {
    final today = familyToday();
    final list = vault.where((d) {
      final left = d.daysLeft(today);
      return left != null && left <= days;
    }).toList()
      ..sort((a, b) => a.expiresOn!.compareTo(b.expiresOn!));
    return list;
  }

  /// VA4/VA5 — creates the document, uploads its file, then records the file on it.
  /// If any step fails, the half-made document is removed again.
  Future<String> addDocument({
    required String title,
    required VaultFolder folder,
    String? belongsTo,
    DateTime? expiresOn,
    String? docNumber,
    String? notes,
    required bool private,
    required bool remind,
    required Uint8List bytes,
    required String fileName,
    required String mime,
  }) async {
    final id = await api.saveVaultDocument(
      familyId: family.id,
      title: title,
      folder: folder,
      belongsTo: belongsTo,
      expiresOn: expiresOn == null ? null : _date(expiresOn),
      docNumber: docNumber,
      notes: notes,
      private: private,
      remind: remind,
    );
    final path = '${family.id}/$id/${safeFileName(fileName, mime)}';
    try {
      await api.uploadVaultFile(path, bytes, mime);
      await api.attachVaultFile(id, path, mime, bytes.length, fileName);
    } catch (_) {
      try {
        await api.removeVaultFile(path);
      } catch (_) {}
      try {
        await api.deleteVaultDocument(id);
      } catch (_) {}
      rethrow;
    }
    _files[path] = bytes;
    await load();
    return id;
  }

  Future<void> updateDocument(
    VaultDoc d, {
    required String title,
    required VaultFolder folder,
    String? belongsTo,
    DateTime? expiresOn,
    String? docNumber,
    String? notes,
    required bool private,
    required bool remind,
  }) async {
    await api.saveVaultDocument(
      familyId: family.id,
      docId: d.id,
      title: title,
      folder: folder,
      belongsTo: belongsTo,
      expiresOn: expiresOn == null ? null : _date(expiresOn),
      docNumber: docNumber,
      notes: notes,
      private: private,
      remind: remind,
    );
    await load();
  }

  Future<Uint8List> fileBytes(VaultDoc d) async {
    final path = d.storagePath;
    if (path == null) throw StateError('This document has no file');
    final cached = _files[path];
    if (cached != null) return cached;
    final bytes = await api.downloadVaultFile(path);
    if (_files.length > 12) _files.remove(_files.keys.first);
    _files[path] = bytes;
    return bytes;
  }

  Future<void> deleteDocument(VaultDoc d) async {
    final path = d.storagePath;
    if (path != null) {
      await api.removeVaultFile(path);
      _files.remove(path);
    }
    await api.deleteVaultDocument(d.id);
    await load();
  }

  /// ST13 — removes this adult's Vault files everywhere (and family files in families they organize),
  /// then deletes the account. The server refuses if any file would be left behind.
  Future<void> deleteAccount() async {
    final owned = {for (final f in _families) if (f.ownerId == userId) f.id};
    for (final d in await api.allVisibleVaultDocs()) {
      if (d.createdBy != userId && !(owned.contains(d.circleId) && !d.private)) continue;
      final path = d.storagePath;
      if (path != null) await api.removeVaultFile(path);
      await api.deleteVaultDocument(d.id);
    }
    await api.deleteAccount();
  }

  static String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

/// A storage-safe file name with the right extension (letters, digits, dot, dash, underscore).
String safeFileName(String name, String mime) {
  final ext = switch (mime) {
    'application/pdf' => 'pdf',
    'image/png' => 'png',
    'image/webp' => 'webp',
    'image/heic' => 'heic',
    'image/heif' => 'heif',
    _ => 'jpg',
  };
  final last = name.split(RegExp(r'[\\/]')).last;
  var base = last.contains('.') ? last.substring(0, last.lastIndexOf('.')) : last;
  base = base.replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '-').replaceAll(RegExp(r'-+'), '-');
  base = base.replaceAll(RegExp(r'^-|-$'), '');
  if (base.isEmpty) base = 'document';
  if (base.length > 60) base = base.substring(0, 60);
  return '$base.$ext';
}

/// MIME type from a file name, for the types the Vault accepts (null if not accepted).
String? vaultMime(String name) {
  final ext = name.contains('.') ? name.substring(name.lastIndexOf('.') + 1).toLowerCase() : '';
  return switch (ext) {
    'pdf' => 'application/pdf',
    'jpg' || 'jpeg' => 'image/jpeg',
    'png' => 'image/png',
    'webp' => 'image/webp',
    'heic' => 'image/heic',
    'heif' => 'image/heif',
    _ => null,
  };
}

/// An adult or a child, for "For", "Belongs to" and Health person pickers.
class Person {
  const Person({required this.id, required this.name, required this.isChild});
  final String id;
  final String name;
  final bool isChild;
}
