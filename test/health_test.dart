import 'package:famliq/data/health.dart';
import 'package:famliq/data/models.dart';
import 'package:famliq/screens/health/health_screens.dart';
import 'package:famliq/screens/members_screen.dart';
import 'package:famliq/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/preview_data.dart';

Widget app(Widget home) => MaterialApp(theme: famliqTheme(Brightness.light, webFonts: false), home: home);

void tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(1170, 7500);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

final day = DateTime.utc(2026, 11, 28);
Medicine med({List<String> times = const ['08:00', '20:00'], DateTime? start, DateTime? end, bool active = true}) => Medicine(
    id: 'm', personId: 'p', name: 'Vitamin D', dose: '1 drop', times: times, startOn: start ?? DateTime.utc(2026, 11, 1),
    endOn: end, active: active);

void main() {
  test("today's doses: given, upcoming, due, missed", () {
    final m = med();
    final logs = [DoseLog(medicineId: 'm', on: day, time: '08:00', status: DoseStatus.given)];
    expect(dosesOn(day, [m], logs, day.add(const Duration(hours: 12))).map((s) => s.state),
        [DoseState.given, DoseState.upcoming]);
    expect(dosesOn(day, [m], logs, day.add(const Duration(hours: 19, minutes: 45))).last.state, DoseState.due);
    expect(dosesOn(day, [m], logs, day.add(const Duration(hours: 22, minutes: 30))).last.state, DoseState.missed);
    expect(dosesOn(day, [m], const [], day.add(const Duration(hours: 12))).first.state, DoseState.missed);
  });

  test('a medicine runs between its start and end, and stops when finished', () {
    final m = med(start: DateTime.utc(2026, 11, 20), end: DateTime.utc(2026, 11, 26));
    expect(m.runsOn(DateTime.utc(2026, 11, 19)), isFalse);
    expect(m.runsOn(DateTime.utc(2026, 11, 26)), isTrue);
    expect(m.finishedBy(day), isTrue);
    expect(med(active: false).runsOn(day), isFalse);
    expect(dosesOn(day, [m], const [], day), isEmpty);
  });

  test('the week view marks given and missed days', () {
    final m = med(times: const ['20:00']);
    final logs = [
      for (var i = 1; i <= 6; i++)
        DoseLog(medicineId: 'm', on: day.subtract(Duration(days: i)), time: '20:00',
            status: i == 3 ? DoseStatus.skipped : DoseStatus.given),
    ];
    final marks = weekMarks(m, logs, day.add(const Duration(hours: 12)));
    expect(marks.length, 7);
    expect(marks.last.$2, DayMark.future);
    expect(marks[3].$2, DayMark.someMissed);
    expect(marks.first.$2, DayMark.allGiven);
    expect(weekCounts(m, logs, day.add(const Duration(hours: 12))), (5, 6));
    expect(nextDose(m, logs, day.add(const Duration(hours: 12)))!.time, '20:00');
  });

  test('vaccinations: due soon, overdue, done, planned', () {
    Vaccination v({DateTime? given, DateTime? due}) => Vaccination(id: 'v', personId: 'p', name: 'Flu', givenOn: given, dueOn: due);
    expect(vaccineState(v(due: day.add(const Duration(days: 20))), day), VaccineState.due);
    expect(vaccineState(v(due: day.subtract(const Duration(days: 2))), day), VaccineState.overdue);
    expect(vaccineState(v(given: DateTime.utc(2022, 3, 1)), day), VaccineState.done);
    expect(vaccineState(v(due: day.add(const Duration(days: 200))), day), VaccineState.planned);
  });

  test('schedule text and ages', () {
    expect(scheduleText(med(times: const ['20:00'])), '1 drop · 8:00 PM daily');
    expect(scheduleText(med()), '1 drop · 2× a day');
    expect(scheduleText(med(times: const [])), '1 drop · as needed');
    final kid = FamilyChild(id: 'k', name: 'Rounza', bornOn: DateTime.utc(2018, 3, 4));
    expect(kid.ageOn(DateTime.utc(2026, 3, 3)), 7);
    expect(kid.ageOn(DateTime.utc(2026, 3, 4)), 8);
  });

  testWidgets('Health home shows today’s medicines and everyone, children included', (tester) async {
    tall(tester);
    await tester.pumpWidget(app(HealthHomeScreen(family: previewFamily())));
    await tester.pump();
    expect(find.text('Today’s medicines'), findsOneWidget);
    expect(find.text('Rounza', skipOffstage: false), findsOneWidget);
    expect(find.text('Given'), findsOneWidget);
  });

  testWidgets('the emergency card lists allergies and the doctor to call', (tester) async {
    tall(tester);
    await tester.pumpWidget(app(EmergencyCardScreen(family: previewFamily(), personId: 'k-rounza')));
    await tester.pump();
    expect(find.text('Peanuts · Penicillin'), findsOneWidget);
    expect(find.text('Dr. Sara Haddad'), findsOneWidget);
  });

  testWidgets('family members include children', (tester) async {
    tall(tester);
    await tester.pumpWidget(app(MembersScreen(family: previewFamily())));
    await tester.pump();
    expect(find.text('Children'), findsOneWidget);
    expect(find.text('Rounza'), findsOneWidget);
  });
}
