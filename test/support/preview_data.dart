import 'dart:convert';
import 'dart:typed_data';

import 'package:famliq/data/famliq_api.dart';
import 'package:famliq/data/kids.dart';
import 'package:famliq/data/models.dart';
import 'package:famliq/data/pay.dart';
import 'package:famliq/data/school.dart';
import 'package:famliq/state/family_controller.dart';
import 'package:famliq/state/kid_session.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A fictional family for widget tests and screen previews. Nothing here touches the network.
FamilyController previewFamily(
    {bool owner = true,
    bool named = true,
    DateTime? now,
    bool events = true,
    bool vault = true,
    bool health = true,
    bool pay = true,
    bool payHidden = false,
    bool school = true,
    bool kids = false}) {
  final t = now ?? DateTime.now();
  final today = DateTime.utc(t.year, t.month, t.day);
  String wall(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)} ${_two(d.hour)}:${_two(d.minute)}';
  final client = SupabaseClient(
    'http://localhost:54321',
    'preview-anon-key',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  const ownerId = 'u-sam';
  final me = owner ? ownerId : 'u-maya';
  final family = const Family(id: 'fam-1', name: 'The Klouleiz', timezone: 'Asia/Dubai', ownerId: ownerId);
  // Pay tracker: a car plan 3 payments in, an electricity bill 2 days late, rent paid, internet on direct debit.
  final carStart = addMonths(today.add(const Duration(days: 4)), -3);
  final powerStart = addMonths(today.subtract(const Duration(days: 2)), -3);
  final rentStart = today.subtract(const Duration(days: 15));
  final payItems = [
    PayItem(id: 'pl1', kind: PayKind.plan, title: 'Car — Nissan Patrol', category: PayCategory.car, amount: 1850,
        total: 88800, alreadyPaid: 20350, startOn: carStart, remindDays: 3, payerId: ownerId, createdBy: ownerId,
        vaultDocId: 'd3'),
    PayItem(id: 'pl2', kind: PayKind.plan, title: 'iPhone 17', category: PayCategory.phone, amount: 450,
        total: 10800, alreadyPaid: 7200, startOn: today.add(const Duration(days: 9)), payerId: 'u-maya', createdBy: 'u-maya'),
    PayItem(id: 'pl3', kind: PayKind.plan, title: 'Sofa set — Home Centre', category: PayCategory.furniture, amount: 1250,
        total: 15000, alreadyPaid: 11250, startOn: today.add(const Duration(days: 12)), payerId: ownerId, createdBy: ownerId),
    PayItem(id: 'b1', kind: PayKind.bill, title: 'Electricity & water', category: PayCategory.power, amount: 640,
        everyMonths: 1, startOn: powerStart, amountChanges: true, payerId: 'u-maya', reference: 'account ending 4417',
        createdBy: ownerId),
    PayItem(id: 'b2', kind: PayKind.bill, title: 'Internet · du', category: PayCategory.internet, amount: 389,
        everyMonths: 1, startOn: addMonths(today.add(const Duration(days: 2)), -1), autoPay: true, createdBy: ownerId),
    PayItem(id: 'b3', kind: PayKind.bill, title: 'Rent', category: PayCategory.rent, amount: 8500, everyMonths: 1,
        startOn: rentStart, payerId: 'u-maya', createdBy: ownerId, vaultDocId: 'd5'),
    PayItem(id: 'b4', kind: PayKind.bill, title: 'School fees · term 2', category: PayCategory.school, amount: 12400,
        everyMonths: 3, startOn: today.add(const Duration(days: 11)), payerId: ownerId, createdBy: ownerId),
    PayItem(id: 'o1', kind: PayKind.once, title: 'Car insurance renewal', category: PayCategory.insurance, amount: 3200,
        startOn: today.add(const Duration(days: 39)), remindDays: 7, payerId: ownerId, createdBy: ownerId),
  ];
  final payRecords = [
    for (var k = 0; k < 3; k++)
      PayRecord(id: 'r-car-$k', itemId: 'pl1', dueOn: addMonths(carStart, k, carStart.day),
          paidOn: addMonths(carStart, k, carStart.day), amount: 1850, paidBy: k == 1 ? 'u-maya' : ownerId,
          createdBy: ownerId),
    for (final (k, amount) in const [(0, 560.0), (1, 590.0), (2, 620.0)])
      PayRecord(id: 'r-power-$k', itemId: 'b1', dueOn: addMonths(powerStart, k, powerStart.day),
          paidOn: addMonths(powerStart, k, powerStart.day), amount: amount, paidBy: 'u-maya', createdBy: 'u-maya'),
    PayRecord(id: 'r-rent', itemId: 'b3', dueOn: rentStart, paidOn: rentStart, amount: 8500, paidBy: 'u-maya',
        createdBy: 'u-maya'),
  ];
  // School for Rounza: subjects, homework this week, exams with prep plans and past results, a timetable, notes.
  const k = 'k-rounza';
  List<PrepSession> prep(int examIn, int done) => [
        for (var i = 0; i < 4; i++)
          PrepSession(
            on: today.add(Duration(days: examIn - 4 + i)),
            title: const ['Fractions basics', 'Word problems', 'Practice test', 'Review mistakes'][i],
            minutes: i == 2 ? 40 : 30,
            done: i < done,
          ),
      ];
  final schoolOn = school && health;
  final subjects = [
    const SchoolSubject(id: 's-math', childId: k, name: 'Math', kind: SubjectKind.math, teacher: 'Ms. Lina'),
    const SchoolSubject(id: 's-sci', childId: k, name: 'Science', kind: SubjectKind.science),
    const SchoolSubject(id: 's-eng', childId: k, name: 'English', kind: SubjectKind.english),
    const SchoolSubject(id: 's-ar', childId: k, name: 'Arabic', kind: SubjectKind.arabic),
    const SchoolSubject(id: 's-art', childId: k, name: 'Art', kind: SubjectKind.art),
  ];
  final homework = [
    Homework(id: 'hw1', childId: k, subjectId: 's-math', title: 'Worksheet: fractions', dueOn: today.add(const Duration(days: 1)),
        minutes: 30, details: 'Questions 1–12 on page 42. Show your working for the word problems.', vaultDocId: 'd6',
        steps: const [HomeworkStep('Questions 1–6', done: true), HomeworkStep('Questions 7–12'), HomeworkStep('Parent checks')]),
    Homework(id: 'hw2', childId: k, subjectId: 's-sci', title: 'Plant life cycle poster', dueOn: today.add(const Duration(days: 4))),
    Homework(id: 'hw3', childId: k, subjectId: 's-eng', title: 'Read chapter 4', dueOn: today.add(const Duration(days: 2)),
        doneAt: DateTime.utc(2026, 11, 20), doneBy: ownerId),
  ];
  final exams = [
    Exam(id: 'ex1', childId: k, subjectId: 's-math', topic: 'Fractions', examOn: today.add(const Duration(days: 3)),
        examTime: '08:00', prep: prep(3, 2)),
    Exam(id: 'ex2', childId: k, subjectId: 's-sci', topic: 'Plants', examOn: today.add(const Duration(days: 8)),
        examTime: '09:00', prep: prep(8, 1)),
    Exam(id: 'ex3', childId: k, subjectId: 's-ar', topic: 'Reading', examOn: today.add(const Duration(days: 14)),
        examTime: '08:00', prep: prep(14, 0)),
    Exam(id: 'ex4', childId: k, subjectId: 's-math', topic: 'Unit 2 test', examOn: today.subtract(const Duration(days: 9)), score: 78),
    Exam(id: 'ex5', childId: k, subjectId: 's-math', topic: 'Unit 1 test', examOn: today.subtract(const Duration(days: 40)), score: 88),
    Exam(id: 'ex6', childId: k, subjectId: 's-sci', topic: 'Cells', examOn: today.subtract(const Duration(days: 12)), score: 91),
    Exam(id: 'ex7', childId: k, subjectId: 's-eng', topic: 'Grammar', examOn: today.subtract(const Duration(days: 6)), score: 88),
    Exam(id: 'ex8', childId: k, subjectId: 's-ar', topic: 'Dictation', examOn: today.subtract(const Duration(days: 15)), score: 84),
    Exam(id: 'ex9', childId: k, subjectId: 's-art', topic: 'Portfolio', examOn: today.subtract(const Duration(days: 14)), grade: 'A'),
  ];
  const week = [
    ['s-ar', 's-math', 's-sci', 's-eng', 's-art'],
    ['s-ar', 's-math', 's-sci', 's-eng', 's-math'],
    ['s-math', 's-sci', 's-eng', 's-ar', 's-art'],
    ['s-ar', 's-math', 's-art', 's-eng', 's-sci'],
    ['s-eng', 's-math', 's-sci', 's-ar', 's-math'],
  ];
  const periods = ['07:30', '08:20', '09:10', '10:30', '11:20'];
  final timetable = Timetable(childId: k, endsAt: '13:45', slots: [
    for (var d = 0; d < 5; d++)
      for (var p = 0; p < periods.length; p++)
        TimetableSlot(day: d + 1, time: periods[p], subjectId: week[d][p], room: week[d][p] == 's-sci' ? 'Lab 2' : 'Room 4B'),
  ]);
  final notes = [
    SchoolNote(id: 'n1', childId: k, kind: NoteKind.permission, title: 'Sharjah Aquarium trip',
        details: 'I allow my child to join the school trip. Pick-up at school 1:30 PM. Packed lunch needed.',
        eventOn: today.add(const Duration(days: 5)), eventStart: '09:00', eventEnd: '13:00',
        actionBy: today.add(const Duration(days: 4)), createdAt: DateTime.utc(2026, 11, 27)),
    SchoolNote(id: 'n2', childId: k, kind: NoteKind.meeting, title: 'Parent–teacher meeting',
        eventOn: today.add(const Duration(days: 2)), eventStart: '15:00', createdAt: DateTime.utc(2026, 11, 26)),
    SchoolNote(id: 'n3', childId: k, kind: NoteKind.report, title: 'Term 1 report card', vaultDocId: 'd6',
        createdAt: DateTime.utc(2026, 11, 25)),
    SchoolNote(id: 'n4', kind: NoteKind.notice, title: 'Uniform day changed', details: 'Now Thursdays · both kids',
        createdAt: DateTime.utc(2026, 11, 24)),
  ];
  final data = FamilySnapshot(
    subjects: schoolOn ? subjects : const [],
    homework: schoolOn ? homework : const [],
    exams: schoolOn ? exams : const [],
    timetables: schoolOn ? [timetable] : const [],
    schoolNotes: schoolOn ? notes : const [],
    payItems: pay && !payHidden ? payItems : const [],
    payRecords: pay && !payHidden ? payRecords : const [],
    paySettings: payHidden ? const PaySettings(hiddenFrom: ['u-maya']) : null,
    members: [
      Member(userId: ownerId, displayName: 'Sam', email: owner ? 'sam@example.test' : null, isOwner: true,
          joinedAt: t.subtract(const Duration(days: 6))),
      Member(userId: 'u-maya', displayName: 'Maya', email: 'maya@example.test',
          joinedAt: t.subtract(const Duration(hours: 3))),
      Member(userId: 'u-omar', displayName: 'Omar', email: owner ? 'omar@example.test' : null,
          joinedAt: t.subtract(const Duration(days: 2))),
    ],
    pickups: [
      Pickup(id: 'p1', title: 'School pickup', status: PickupStatus.pending, assigneeId: me,
          localDue: wall(today.add(const Duration(days: 1, hours: 15, minutes: 30))),
          createdAt: t.subtract(const Duration(minutes: 12))),
      Pickup(id: 'p2', title: 'Swimming pickup', status: PickupStatus.accepted, assigneeId: owner ? 'u-maya' : 'u-omar',
          localDue: wall(today.add(const Duration(days: 2, hours: 16, minutes: 15))),
          createdAt: t.subtract(const Duration(hours: 5)),
          respondedAt: t.subtract(const Duration(hours: 1))),
      Pickup(id: 'p3', title: 'School pickup', status: PickupStatus.pending, assigneeId: 'u-omar',
          localDue: wall(today.add(const Duration(days: 3, hours: 15, minutes: 30))),
          createdAt: t.subtract(const Duration(days: 1))),
    ],
    events: [
      if (events) ...[
        FamilyEvent(id: 'e1', title: 'Football practice', category: EventCategory.sports,
            start: today.add(const Duration(hours: 16, minutes: 30)), end: today.add(const Duration(hours: 18)),
            location: 'Al Majaz Park', driverId: 'u-maya', forIds: const ['u-omar'], weekly: true, createdBy: ownerId,
            notes: 'Bring the blue kit and a water bottle. Coach wants players there 10 min early.'),
        FamilyEvent(id: 'e2', title: 'Dentist', category: EventCategory.health,
            start: today.add(const Duration(hours: 16, minutes: 30)), end: today.add(const Duration(hours: 17, minutes: 15)),
            location: 'Smile Clinic', driverId: 'u-maya', createdBy: 'u-maya'),
        FamilyEvent(id: 'e3', title: 'School drop-off', category: EventCategory.school,
            start: today.add(const Duration(hours: 7, minutes: 30)), end: today.add(const Duration(hours: 8)),
            driverId: ownerId, weekly: true, createdBy: ownerId),
        FamilyEvent(id: 'e5', title: 'Dentist check-up', category: EventCategory.health,
            start: today.add(const Duration(days: 3, hours: 10)), end: today.add(const Duration(days: 3, hours: 10, minutes: 30)),
            location: 'Smile Clinic', driverId: 'u-maya', forIds: const ['k-rounza'], createdBy: ownerId),
        FamilyEvent(id: 'e4', title: 'Grandma visits', category: EventCategory.family,
            start: today.add(const Duration(days: 2)), end: today.add(const Duration(days: 2, hours: 23, minutes: 59)),
            allDay: true, createdBy: ownerId),
      ],
    ],
    children: [
      if (health)
        FamilyChild(id: 'k-rounza', name: 'Rounza', bornOn: DateTime.utc(2018, 3, 4), createdBy: ownerId,
            quiet: const {'lock': false, 'school': ['20:30', '07:00'], 'weekend': ['21:30', '08:00'], 'limit': 45, 'break': 20}),
      if (kids)
        FamilyChild(id: 'k-alward', name: 'Alward', bornOn: DateTime.utc(2015, 3, 2), createdBy: ownerId, mode: 'pro',
            quiet: const {'lock': false, 'school': ['21:30', '06:30'], 'weekend': ['22:00', '08:00'], 'limit': 60, 'break': 30}),
    ],
    kids: kids ? previewKidsData(today, t, ownerId) : const KidsData(),
    health: [
      if (health) ...[
        const HealthProfile(personId: 'k-rounza', bloodType: 'O+', heightCm: 128, weightKg: 26,
            allergies: ['Peanuts', 'Penicillin'], doctorName: 'Dr. Sara Haddad', doctorPhone: '+971 6 555 0100'),
        const HealthProfile(personId: ownerId, bloodType: 'A+', allergies: []),
      ],
    ],
    medicines: [
      if (health) ...[
        Medicine(id: 'm1', personId: 'k-rounza', name: 'Vitamin D', dose: '1 drop', times: const ['20:00'],
            startOn: today.subtract(const Duration(days: 20)), giverId: 'u-maya', createdBy: ownerId),
        Medicine(id: 'm2', personId: ownerId, name: 'Blood pressure tablet', dose: '1 tablet', times: const ['08:00'],
            startOn: today.subtract(const Duration(days: 60)), giverId: ownerId, createdBy: ownerId),
        Medicine(id: 'm3', personId: 'u-maya', name: 'Iron', dose: '1 tablet', times: const ['21:00'],
            startOn: today.subtract(const Duration(days: 10)), endOn: today.add(const Duration(days: 4)),
            giverId: 'u-maya', createdBy: 'u-maya'),
        Medicine(id: 'm4', personId: 'k-rounza', name: 'Antibiotic', dose: '5 ml', times: const ['08:00', '14:00', '20:00'],
            startOn: today.subtract(const Duration(days: 12)), endOn: today.subtract(const Duration(days: 5)), createdBy: ownerId),
      ],
    ],
    doses: [
      if (health) ...[
        DoseLog(medicineId: 'm2', on: today, time: '08:00', status: DoseStatus.given, byUser: ownerId),
        for (var i = 1; i <= 6; i++)
          DoseLog(medicineId: 'm1', on: today.subtract(Duration(days: i)), time: '20:00',
              status: i == 4 ? DoseStatus.skipped : DoseStatus.given, byUser: 'u-maya'),
      ],
    ],
    vaccinations: [
      if (health) ...[
        Vaccination(id: 'v1', personId: 'k-rounza', name: 'Flu', dueOn: today.add(const Duration(days: 20))),
        Vaccination(id: 'v2', personId: 'k-rounza', name: 'MMR booster', givenOn: DateTime.utc(2022, 3, 12)),
        Vaccination(id: 'v3', personId: 'k-rounza', name: 'Tetanus', givenOn: DateTime.utc(2021, 9, 4)),
      ],
    ],
    vault: [
      if (vault) ...[
        VaultDoc(id: 'd1', circleId: 'fam-1', title: 'Emirates ID', folder: VaultFolder.ids, belongsTo: 'u-maya',
            expiresOn: today.add(const Duration(days: 30)), docNumber: '784-1990-1234567-1',
            storagePath: 'fam-1/d1/front.png', mimeType: 'image/png', sizeBytes: 70, createdBy: ownerId,
            createdAt: t.subtract(const Duration(days: 20)), notes: 'Renew at the ICP centre — bring a new photo.'),
        VaultDoc(id: 'd2', circleId: 'fam-1', title: 'Passport', folder: VaultFolder.ids, belongsTo: ownerId,
            expiresOn: today.add(const Duration(days: 1200)), docNumber: 'N1234567', createdBy: ownerId,
            storagePath: 'fam-1/d2/passport.jpg', mimeType: 'image/jpeg'),
        VaultDoc(id: 'd3', circleId: 'fam-1', title: 'Car registration', folder: VaultFolder.home, belongsTo: ownerId,
            expiresOn: today.add(const Duration(days: 45)), createdBy: ownerId,
            storagePath: 'fam-1/d3/mulkiya.jpg', mimeType: 'image/jpeg'),
        VaultDoc(id: 'd4', circleId: 'fam-1', title: 'Blood test results', folder: VaultFolder.medical, belongsTo: 'u-omar',
            createdBy: ownerId, storagePath: 'fam-1/d4/results.pdf', mimeType: 'application/pdf', sizeBytes: 412000,
            originalName: 'results.pdf'),
        VaultDoc(id: 'd5', circleId: 'fam-1', title: 'Tenancy contract', folder: VaultFolder.home,
            expiresOn: today.add(const Duration(days: 95)), createdBy: ownerId,
            storagePath: 'fam-1/d5/tenancy.pdf', mimeType: 'application/pdf'),
        VaultDoc(id: 'd6', circleId: 'fam-1', title: 'School report', folder: VaultFolder.school, belongsTo: 'u-omar',
            createdBy: ownerId, storagePath: 'fam-1/d6/report.pdf', mimeType: 'application/pdf'),
        VaultDoc(id: 'd7', circleId: 'fam-1', title: 'AC warranty', folder: VaultFolder.warranties,
            expiresOn: today.add(const Duration(days: 400)), createdBy: ownerId, private: true,
            storagePath: 'fam-1/d7/warranty.pdf', mimeType: 'application/pdf'),
      ],
    ],
    invites: [
      if (owner)
        Invite(id: 'i1', email: 'grandma@example.test', expiresAt: t.add(const Duration(hours: 40)),
            code: 'A1B2C3D4E5F60718'),
    ],
  );
  final controller = FamilyController(
    api: FamliqApi(client),
    families: [family],
    userId: me,
    email: owner ? 'sam@example.test' : 'maya@example.test',
    reloadFamilies: ({String? select}) async {},
    myName: named ? (owner ? 'Sam' : 'Maya') : '',
    data: data,
  );
  controller.cacheFile('fam-1/d1/front.png', previewCardPng);
  controller.cacheKidPhoto('fam-1/k-alward/room.jpg', previewCardPng);
  return controller;
}

/// Kids data for the preview family: Rounza on Play (8), Alward on Pro (11).
KidsData previewKidsData(DateTime today, DateTime t, String ownerId) {
  DateTime at(int days, int h, int m) => today.subtract(Duration(days: days)).add(Duration(hours: h, minutes: m));
  const every = [1, 2, 3, 4, 5, 6, 7];
  final missions = [
    const KidMission(id: 'm1', childId: 'k-rounza', title: 'Tidy your room', points: 20, days: every, needsPhoto: true),
    const KidMission(id: 'm2', childId: 'k-rounza', title: 'Math homework', points: 20, days: every, dueTime: '19:00'),
    KidMission(id: 'm3', childId: 'k-rounza', title: 'Draw a dinosaur', points: 5, dueOn: today),
    const KidMission(id: 'm4', childId: 'k-rounza', title: 'Read 20 minutes', points: 15, days: every),
    const KidMission(id: 'm5', childId: 'k-rounza', title: 'Make your bed', points: 10, days: every),
    const KidMission(id: 'a1', childId: 'k-alward', title: 'Fractions worksheet', points: 40, days: every, dueTime: '18:00'),
    const KidMission(id: 'a2', childId: 'k-alward', title: 'Tidy your room', points: 20, days: every, needsPhoto: true),
    const KidMission(id: 'a3', childId: 'k-alward', title: 'Read 20 minutes', points: 15, days: every),
    const KidMission(id: 'a4', childId: 'k-alward', title: 'Make your bed', points: 10, days: every),
  ];
  final runs = [
    MissionRun(id: 'r-m4', missionId: 'm4', childId: 'k-rounza', onDate: today, status: RunStatus.approved, points: 15, doneAt: at(0, 16, 10)),
    MissionRun(id: 'r-m5', missionId: 'm5', childId: 'k-rounza', onDate: today, status: RunStatus.approved, points: 10, doneAt: at(0, 7, 5)),
    for (var i = 1; i <= 5; i++)
      MissionRun(id: 'r-m5-$i', missionId: 'm5', childId: 'k-rounza', onDate: today.subtract(Duration(days: i)),
          status: RunStatus.approved, points: 10, doneAt: at(i, 7, 20)),
    MissionRun(id: 'r-a2', missionId: 'a2', childId: 'k-alward', onDate: today, status: RunStatus.review,
        photoPath: 'fam-1/k-alward/room.jpg', kidNote: 'Done! Books are on the shelf too', doneAt: at(0, 17, 12)),
    MissionRun(id: 'r-a3', missionId: 'a3', childId: 'k-alward', onDate: today, status: RunStatus.approved, points: 15, doneAt: at(0, 16, 10)),
    MissionRun(id: 'r-a4', missionId: 'a4', childId: 'k-alward', onDate: today, status: RunStatus.approved, points: 10, doneAt: at(0, 7, 5)),
    for (var i = 1; i <= 6; i++)
      MissionRun(id: 'r-a4-$i', missionId: 'a4', childId: 'k-alward', onDate: today.subtract(Duration(days: i)),
          status: RunStatus.approved, points: 10, doneAt: at(i, 7, 30)),
  ];
  final points = [
    PointEntry(childId: 'k-rounza', delta: 480, reason: 'mission', createdAt: at(20, 18, 0)),
    PointEntry(childId: 'k-rounza', delta: 15, reason: 'mission', ref: 'r-m4', createdAt: at(0, 16, 10)),
    PointEntry(childId: 'k-rounza', delta: 10, reason: 'mission', ref: 'r-m5', createdAt: at(0, 7, 5)),
    PointEntry(childId: 'k-rounza', delta: 50, reason: 'cheer', createdAt: at(3, 19, 0)),
    PointEntry(childId: 'k-rounza', delta: -35, reason: 'reward', createdAt: at(8, 18, 0)),
    PointEntry(childId: 'k-alward', delta: 640, reason: 'mission', createdAt: at(30, 18, 0)),
    PointEntry(childId: 'k-alward', delta: 15, reason: 'mission', ref: 'r-a3', createdAt: at(0, 16, 10)),
    PointEntry(childId: 'k-alward', delta: 10, reason: 'mission', ref: 'r-a4', createdAt: at(0, 7, 5)),
    PointEntry(childId: 'k-alward', delta: 50, reason: 'cheer', createdAt: at(1, 20, 0)),
    PointEntry(childId: 'k-alward', delta: -105, reason: 'reward', createdAt: at(10, 18, 0)),
  ];
  return KidsData(
    missions: missions,
    runs: runs,
    points: points,
    rewards: const [
      KidReward(id: 'w1', title: '30 min tablet', icon: 'phone', cost: 50),
      KidReward(id: 'w2', title: 'Pick dinner', icon: 'star', cost: 80),
      KidReward(id: 'w3', title: 'Stay up late', icon: 'moon', cost: 100),
      KidReward(id: 'w4', title: 'Small toy', icon: 'gift', cost: 400),
      KidReward(id: 'w5', title: 'New bike', icon: 'trophy', cost: 800, forIds: ['k-rounza']),
      KidReward(id: 'w6', title: 'Football boots', icon: 'ticket', cost: 800, forIds: ['k-alward']),
    ],
    requests: [
      RewardRequest(id: 'q1', rewardId: 'w1', childId: 'k-rounza', cost: 50, status: 'pending', createdAt: t.subtract(const Duration(minutes: 2))),
      RewardRequest(id: 'q2', rewardId: 'w3', childId: 'k-alward', cost: 100, status: 'approved', createdAt: at(10, 18, 0)),
    ],
    cheers: [
      KidCheer(id: 'c1', childId: 'k-alward', fromUser: 'u-maya', badge: 'hard_worker', points: 50,
          note: 'Proud of how you prepared for the math exam this week. Keep it up, champ.', createdAt: at(1, 20, 0), seenAt: at(1, 20, 30)),
      KidCheer(id: 'c2', childId: 'k-rounza', fromUser: ownerId, badge: 'helpful', points: 50,
          note: 'Thanks for helping with dinner!', createdAt: at(3, 19, 0), seenAt: at(3, 19, 5)),
    ],
    challenges: [
      FamilyChallenge(id: 'ch1', title: 'Everyone finishes their tasks', days: 5, startsOn: today.subtract(const Duration(days: 4)),
          people: [ownerId, 'u-maya', 'k-rounza', 'k-alward'], reward: 'Movie night tonight'),
    ],
    checkins: [
      for (var i = 0; i < 5; i++) ...[
        Checkin(challengeId: 'ch1', personId: ownerId, onDate: today.subtract(Duration(days: i))),
        Checkin(challengeId: 'ch1', personId: 'u-maya', onDate: today.subtract(Duration(days: i))),
      ],
      for (var i = 1; i < 5; i++) ...[
        Checkin(challengeId: 'ch1', personId: 'k-rounza', onDate: today.subtract(Duration(days: i))),
        Checkin(challengeId: 'ch1', personId: 'k-alward', onDate: today.subtract(Duration(days: i))),
      ],
    ],
    devices: [KidDevice(userId: 'u-dev1', childId: 'k-alward', label: 'Alward’s tablet', lastSeen: t.subtract(const Duration(hours: 1)))],
  );
}

/// The kids app for a preview child, at a fixed family time.
KidSession previewKidSession(FamilyController f, String childId, {required DateTime now, bool lock = false, String? schoolOf}) {
  final child = f.kid(childId)!;
  final quiet = {...child.quiet, 'lock': lock};
  return KidSession.preview(
    api: f.api,
    profile: KidProfile(
      child: FamilyChild(id: child.id, name: child.name, bornOn: child.bornOn, mode: child.mode, proOn: child.proOn, quiet: quiet),
      familyId: f.family.id,
      familyName: f.family.name,
      adults: const [KidPerson(id: 'u-sam', name: 'Sam'), KidPerson(id: 'u-maya', name: 'Maya')],
      kids: [for (final k in f.kids) KidPerson(id: k.id, name: k.name, isChild: true)],
    ),
    data: f.kidsData,
    school: KidSchool(
      subjects: [for (final s in f.data!.subjects) if (s.childId == (schoolOf ?? childId)) s],
      homework: [for (final h in f.data!.homework) if (h.childId == (schoolOf ?? childId)) h],
      exams: [for (final e in f.data!.exams) if (e.childId == (schoolOf ?? childId)) e],
    ),
    fixedNow: now,
  );
}

/// A 1×1 PNG standing in for a scanned card in previews.
final previewCardPng = Uint8List.fromList(base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=='));

String _two(int n) => n.toString().padLeft(2, '0');
