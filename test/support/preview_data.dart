import 'dart:convert';
import 'dart:typed_data';

import 'package:famliq/data/famliq_api.dart';
import 'package:famliq/data/models.dart';
import 'package:famliq/data/pay.dart';
import 'package:famliq/data/school.dart';
import 'package:famliq/state/family_controller.dart';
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
    bool school = true}) {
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
      if (health) FamilyChild(id: 'k-rounza', name: 'Rounza', bornOn: DateTime.utc(2018, 3, 4), createdBy: ownerId),
    ],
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
  return controller;
}

/// A 1×1 PNG standing in for a scanned card in previews.
final previewCardPng = Uint8List.fromList(base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=='));

String _two(int n) => n.toString().padLeft(2, '0');
