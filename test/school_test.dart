import 'package:famliq/data/calendar.dart';
import 'package:famliq/data/models.dart';
import 'package:famliq/data/school.dart';
import 'package:famliq/screens/school/exam_screens.dart';
import 'package:famliq/screens/school/grades_screens.dart';
import 'package:famliq/screens/school/homework_screens.dart';
import 'package:famliq/screens/school/notes_screens.dart';
import 'package:famliq/screens/school/school_screen.dart';
import 'package:famliq/screens/school/timetable_screens.dart';
import 'package:famliq/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/preview_data.dart';

DateTime d(int y, int m, int day) => DateTime.utc(y, m, day);

Widget app(Widget home) => MaterialApp(theme: famliqTheme(Brightness.light, webFonts: false), home: home);

void tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(1170, 7500);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

CalItem item(DateTime start, DateTime end, List<String> forIds, {bool allDay = false}) => CalItem(
    key: '$start', title: 'Football', category: EventCategory.sports, start: start, end: end, forIds: forIds, allDay: allDay);

void main() {
  test('a prep plan takes the free evenings just before the exam', () {
    final exam = d(2026, 11, 26); // Thursday
    final busy = busyEveningFor([
      item(DateTime.utc(2026, 11, 24, 16, 30), DateTime.utc(2026, 11, 24, 18), ['kid']), // Tue: football
      item(DateTime.utc(2026, 11, 23, 8), DateTime.utc(2026, 11, 23, 9), ['kid']), // Mon morning: fine
      item(DateTime.utc(2026, 11, 22, 18), DateTime.utc(2026, 11, 22, 19), ['other']), // someone else
    ], 'kid');
    final plan = makePrepPlan(examOn: exam, today: d(2026, 11, 18), busyEvening: busy);
    expect([for (final s in plan.sessions) s.on], [d(2026, 11, 21), d(2026, 11, 22), d(2026, 11, 23), d(2026, 11, 25)]);
    expect([for (final s in plan.sessions) s.title], ['Go over the notes', 'Practice questions', 'Practice test', 'Review mistakes']);
    expect(plan.sessions[2].minutes, 40);
    expect(plan.skipped, 1);
    final short = makePrepPlan(examOn: exam, today: d(2026, 11, 24), busyEvening: (_) => false);
    expect(short.sessions.length, 2);
    expect(short.sessions.last.title, 'Review mistakes');
    expect(makePrepPlan(examOn: exam, today: exam, busyEvening: (_) => false).sessions, isEmpty);
  });

  test('terms follow the UAE school year, and the term average compares with last term', () {
    expect(schoolTerm(d(2026, 11, 29)).term, 1);
    expect(schoolTerm(d(2027, 2, 1)).term, 2);
    expect(schoolTerm(d(2027, 5, 1)).term, 3);
    final exams = [
      Exam(id: '1', childId: 'k', topic: 'A', examOn: d(2026, 10, 1), score: 80),
      Exam(id: '2', childId: 'k', topic: 'B', examOn: d(2026, 11, 1), score: 92),
      Exam(id: '3', childId: 'k', topic: 'C', examOn: d(2026, 5, 1), score: 82),
      Exam(id: '4', childId: 'other', topic: 'D', examOn: d(2026, 11, 2), score: 10),
      Exam(id: '5', childId: 'k', topic: 'E', examOn: d(2026, 11, 3), grade: 'A'),
    ];
    final avg = termAverage(exams, 'k', d(2026, 11, 29));
    expect(avg.term, 1);
    expect(avg.average, 86);
    expect(avg.change, 4);
  });

  test('due labels, countdowns and the class on now', () {
    final today = d(2026, 11, 22); // Sunday
    Homework hw(DateTime due, {bool done = false}) =>
        Homework(id: 'h', childId: 'k', title: 'x', dueOn: due, doneAt: done ? DateTime.utc(2026) : null);
    expect(homeworkDue(hw(today), today), 'Today');
    expect(homeworkDue(hw(d(2026, 11, 23)), today), 'Tomorrow');
    expect(homeworkDue(hw(d(2026, 11, 26)), today), 'Thu');
    expect(homeworkDue(hw(d(2026, 12, 2)), today), '2 Dec');
    expect(homeworkDue(hw(d(2026, 11, 20)), today), 'Overdue');
    expect(examCountdown(d(2026, 11, 25), today), '3 days');
    expect(examCountdown(d(2026, 12, 7), today), '2 weeks');
    final t = Timetable(childId: 'k', endsAt: '13:45', slots: const [
      TimetableSlot(day: 1, time: '08:20', subjectId: 'math'),
      TimetableSlot(day: 1, time: '07:30', subjectId: 'arabic'),
      TimetableSlot(day: 1, time: '13:00', subjectId: 'art'),
      TimetableSlot(day: 2, time: '07:30', subjectId: 'english'),
    ]);
    expect([for (final s in t.on(1)) s.subjectId], ['arabic', 'math', 'art']);
    expect(t.current(DateTime.utc(2026, 11, 23, 8, 45))?.subjectId, 'math'); // Monday
    expect(t.current(DateTime.utc(2026, 11, 23, 13, 30))?.subjectId, 'art');
    expect(t.current(DateTime.utc(2026, 11, 23, 14, 0)), isNull);
    expect(t.times, ['07:30', '08:20', '13:00']);
    expect(clock12('13:45'), '1:45 PM');
  });

  test('rows from the server read back, and saving writes plain JSON', () {
    final h = Homework.fromRow({
      'id': 'h1', 'child_id': 'k', 'subject_id': null, 'title': 'Worksheet', 'due_on': '2026-11-25', 'minutes': 30,
      'steps': [{'text': 'Q1–6', 'done': true}, {'text': 'Q7–12', 'done': false}], 'remind': 'same_day', 'done_at': null,
    });
    expect(h.dueOn, d(2026, 11, 25));
    expect(h.steps.first.done, isTrue);
    expect(h.remind, HomeworkRemind.sameDay);
    expect(h.toRow('fam')['steps'], [{'text': 'Q1–6', 'done': true}, {'text': 'Q7–12', 'done': false}]);
    expect(h.toRow('fam')['remind'], 'same_day');
    final e = Exam.fromRow({
      'id': 'e', 'child_id': 'k', 'topic': 'Fractions', 'exam_on': '2026-11-26', 'exam_time': '08:00:00', 'score': '78.50',
      'prep': [{'on': '2026-11-24', 'at': '18:30', 'min': 30, 'title': 'Basics', 'done': true}],
    });
    expect(e.examTime, '08:00');
    expect(e.score, 78.5);
    expect(e.resultText, '78.5%');
    expect(e.ready, 1);
    expect(e.toRow('fam')['prep'], [{'on': '2026-11-24', 'at': '18:30', 'min': 30, 'title': 'Basics', 'done': true}]);
    final n = SchoolNote.fromRow({'id': 'n', 'kind': 'permission', 'title': 'Trip', 'event_on': '2026-12-03', 'event_start': '09:00:00'});
    expect(n.needsAction, isTrue);
    expect(n.childId, isNull);
    expect(n.toRow('fam')['event_start'], '09:00');
  });

  test('grades note when a subject dips, and the school nudge', () {
    final subjects = [const SchoolSubject(id: 'm', childId: 'k', name: 'Math', kind: SubjectKind.math)];
    final exams = [
      Exam(id: '1', childId: 'k', subjectId: 'm', topic: 'Fractions', examOn: d(2026, 11, 20), score: 78),
      Exam(id: '2', childId: 'k', subjectId: 'm', topic: 'Unit 1', examOn: d(2026, 10, 1), score: 88),
    ];
    expect(gradesNote(exams, subjects), 'Math dipped after fractions. The next prep plan can focus on that.');
    final now = DateTime.utc(2026, 11, 22, 14);
    final note = schoolNote(
      childName: 'Alward',
      homework: [Homework(id: 'h', childId: 'k', subjectId: 'm', title: 'Worksheet: fractions', dueOn: d(2026, 11, 23))],
      exams: const [],
      childItems: [item(DateTime.utc(2026, 11, 22, 16, 30), DateTime.utc(2026, 11, 22, 18), ['k'])],
      subjectName: (id) => id == 'm' ? 'Math' : '',
      now: now,
    );
    expect(note, 'Math worksheet is due tomorrow and Alward has Football at 4:30 PM. Do it right after school?');
  });

  testWidgets('School home: next exam, homework this week, subjects', (tester) async {
    tall(tester);
    await tester.pumpWidget(app(SchoolScreen(family: previewFamily())));
    await tester.pumpAndSettle();
    expect(find.text('Exam in 3 days'), findsOneWidget);
    expect(find.text('Prep 2/4'), findsOneWidget);
    expect(find.text('Worksheet: fractions'), findsOneWidget);
    expect(find.text('Tomorrow'), findsOneWidget);
    expect(find.text('Grades'), findsOneWidget);
    expect(find.text('Science'), findsWidgets);
    expect(find.textContaining('prep session'), findsOneWidget);
  });

  testWidgets('homework detail: teacher note, steps and mark done', (tester) async {
    tall(tester);
    await tester.pumpWidget(app(HomeworkScreen(family: previewFamily(), homeworkId: 'hw1')));
    await tester.pumpAndSettle();
    expect(find.text('From Ms. Lina'), findsOneWidget);
    expect(find.text('Questions 7–12'), findsOneWidget);
    expect(find.text('Mark done'), findsOneWidget);
    expect(find.text('About 30 min'), findsOneWidget);
  });

  testWidgets('prep plan shows readiness and the next session', (tester) async {
    tall(tester);
    await tester.pumpWidget(app(ExamScreen(family: previewFamily(), examId: 'ex1')));
    await tester.pumpAndSettle();
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('2 of 4 sessions'), findsOneWidget);
    expect(find.text('Next'), findsOneWidget);
    expect(find.text('Done'), findsNWidgets(2));
  });

  testWidgets('grades: term average and last results', (tester) async {
    tall(tester);
    await tester.pumpWidget(app(GradesScreen(family: previewFamily())));
    await tester.pumpAndSettle();
    expect(find.textContaining('average'), findsOneWidget);
    expect(find.text('78%'), findsOneWidget);
    expect(find.text('A'), findsOneWidget);
    expect(find.textContaining('Math dipped'), findsOneWidget);
  });

  testWidgets('from school: sign, RSVP, and the slip to sign', (tester) async {
    tall(tester);
    final f = previewFamily();
    await tester.pumpWidget(app(SchoolNotesScreen(family: f)));
    await tester.pumpAndSettle();
    expect(find.text('Sign'), findsOneWidget);
    expect(find.text('RSVP'), findsOneWidget);
    expect(find.text('Term 1 report card'), findsOneWidget);
    await tester.pumpWidget(app(SchoolNoteScreen(family: f, noteId: 'n1')));
    await tester.pumpAndSettle();
    expect(find.text('Trip permission'), findsOneWidget);
    expect(find.text('Sign here'), findsOneWidget);
    expect(find.text('Sign and send'), findsOneWidget);
  });

  testWidgets('timetable and the empty states', (tester) async {
    tall(tester);
    await tester.pumpWidget(app(TimetableScreen(family: previewFamily())));
    await tester.pumpAndSettle();
    expect(find.text('Pick-up at 1:45 PM'), findsOneWidget);
    await tester.pumpWidget(app(SchoolScreen(family: previewFamily(school: false))));
    await tester.pumpAndSettle();
    expect(find.text('Stay on top of school'), findsOneWidget);
    await tester.pumpWidget(app(SchoolScreen(family: previewFamily(health: false))));
    await tester.pumpAndSettle();
    expect(find.text('Add your children first'), findsOneWidget);
  });

  testWidgets('add homework and add exam forms', (tester) async {
    tall(tester);
    await tester.pumpWidget(app(HomeworkEditor(family: previewFamily(), childId: 'k-rounza')));
    await tester.pumpAndSettle();
    expect(find.text('Snap the homework page'), findsOneWidget);
    expect(find.text('Math'), findsOneWidget);
    await tester.pumpWidget(app(ExamEditor(family: previewFamily(), childId: 'k-rounza')));
    await tester.pumpAndSettle();
    expect(find.text('Make a prep plan'), findsOneWidget);
    expect(find.textContaining('fit the sessions around Rounza'), findsOneWidget);
  });
}
