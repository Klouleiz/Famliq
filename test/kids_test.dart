import 'package:famliq/data/kids.dart';
import 'package:famliq/data/models.dart';
import 'package:famliq/screens/kids/kid_app.dart';
import 'package:famliq/screens/kids/kid_link.dart';
import 'package:famliq/screens/kids/kid_widgets.dart';
import 'package:famliq/screens/kids/kids_forms.dart';
import 'package:famliq/screens/kids/kids_parent.dart';
import 'package:famliq/screens/kids/kids_review.dart';
import 'package:famliq/state/kid_session.dart';
import 'package:famliq/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/preview_data.dart';

DateTime d(int y, int m, int day, [int h = 0, int min = 0]) => DateTime.utc(y, m, day, h, min);

Widget app(Widget home) => MaterialApp(theme: famliqTheme(Brightness.light, webFonts: false), home: home);

void tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(1170, 7500);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

void main() {
  test('quiet time: school nights before school days, weekends otherwise, across midnight', () {
    const q = QuietTime(school: ('20:30', '07:00'), weekend: ('21:30', '08:00'));
    // Sunday 29 Nov 2026 → Monday is a school day.
    expect(q.asleepAt(d(2026, 11, 29, 20, 29)), isFalse);
    expect(q.asleepAt(d(2026, 11, 29, 20, 30)), isTrue);
    expect(q.asleepAt(d(2026, 11, 30, 6, 59)), isTrue); // Monday morning, last night was a school night
    expect(q.asleepAt(d(2026, 11, 30, 7, 0)), isFalse);
    // Friday night → Saturday isn't a school day: the weekend window.
    expect(q.asleepAt(d(2026, 12, 4, 21, 0)), isFalse);
    expect(q.asleepAt(d(2026, 12, 4, 21, 30)), isTrue);
    expect(q.asleepAt(d(2026, 12, 5, 7, 30)), isTrue);
    expect(q.asleepAt(d(2026, 12, 5, 8, 0)), isFalse);
    expect(const QuietTime(lock: false).asleepAt(d(2026, 11, 29, 23, 0)), isFalse);
    expect(QuietTime.fromJson(q.toJson()).toJson(), q.toJson());
  });

  test('missions: today, counts, streak, levels and what a child is saving for', () {
    final today = d(2026, 11, 29);
    final data = previewKidsData(today, DateTime.now(), 'u-sam');
    final list = data.today('k-rounza', today);
    expect(list.length, 5);
    expect(list.last.run?.status, RunStatus.approved); // done ones sink to the bottom
    expect(data.todayCount('k-rounza', today), (done: 2, total: 5));
    expect(data.streak('k-rounza', today), 6);
    expect(data.balance('k-rounza'), 520);
    expect(data.held('k-rounza'), 50);
    expect(data.savingFor('k-rounza')?.title, 'New bike');
    expect(data.level('k-alward'), 8);
    expect(data.toReview().single.id, 'r-a2');
    expect(data.pending().single.id, 'q1');
    final c = data.activeChallenge(today)!;
    expect(data.teamDays(c), 4);
    expect(data.checkedIn(c.id, 'u-sam', today), isTrue);
    expect(earnedBadges(data, 'k-rounza', today), containsAll(['on_fire', 'helper', 'saver']));
  });

  test('labels: repeat days, kid copy and levels', () {
    expect(daysLabel(const [1, 2, 3, 4, 5, 6, 7], null), 'Every day');
    expect(daysLabel(const [1, 2, 3, 4, 5], null), 'Weekdays');
    expect(daysLabel(const [6, 7], null), 'Sat & Sun');
    expect(daysLabel(const [1, 3], null), 'Mon, Wed');
    expect(daysLabel(const [], d(2026, 12, 2)), 'Once · 2 Dec');
    expect(missionIcon('Tidy your room'), Icons.home_outlined);
    expect(missionIcon('Read 20 minutes'), Icons.menu_book_outlined);
    expect(levelName(4), 'Super Helper');
  });

  test('a kid device profile sets the family clock from the server', () {
    final p = KidProfile.fromJson({
      'child': {'id': 'k1', 'name': 'Alward', 'born_on': '2015-03-02', 'mode': 'pro', 'pro_on': null, 'quiet': {'lock': true}, 'circle_id': 'f1'},
      'family': {'id': 'f1', 'name': 'Hosam Family', 'timezone': 'Asia/Dubai', 'now': '2026-11-29 18:00'},
      'adults': [
        {'id': 'u1', 'name': 'Mum'},
        {'id': 'u2', 'name': 'Dad'},
      ],
      'kids': [
        {'id': 'k1', 'name': 'Alward'},
      ],
    }, deviceNow: DateTime(2026, 11, 29, 14, 2));
    expect(p.clockOffset, const Duration(hours: 4));
    expect(p.child.mode, 'pro');
    expect(p.familyName, 'Hosam Family');
    expect(p.nameOf('u2'), 'Dad');
    expect(p.nameOf('k1'), 'Me');
  });

  testWidgets('Kids & missions: each child, what needs you, the challenge', (tester) async {
    tall(tester);
    final f = previewFamily(kids: true);
    await tester.pumpWidget(app(KidsScreen(family: f)));
    expect(find.text('Rounza'), findsOneWidget);
    expect(find.text('Alward'), findsOneWidget);
    expect(find.text('Needs you'), findsOneWidget);
    expect(find.textContaining('Tidy your room'), findsWidgets);
    expect(find.textContaining('30 min tablet'), findsOneWidget);
    expect(find.textContaining('Movie night tonight'), findsOneWidget);
    expect(f.kidsWaiting, 2);
  });

  testWidgets('Kids empty state invites the first mission', (tester) async {
    tall(tester);
    await tester.pumpWidget(app(KidsScreen(family: previewFamily())));
    expect(find.text('Make chores a game'), findsOneWidget);
    expect(find.text('Create first mission'), findsOneWidget);
  });

  testWidgets('child detail, review, rewards and forms render', (tester) async {
    tall(tester);
    final f = previewFamily(kids: true);
    await tester.pumpWidget(app(KidDetailScreen(family: f, childId: 'k-alward')));
    expect(find.text('Quiet time'), findsOneWidget);
    expect(find.text('Pro'), findsWidgets);
    await tester.pumpWidget(app(ReviewScreen(family: f, runId: 'r-a2')));
    await tester.pump();
    expect(find.text('Approve +20'), findsOneWidget);
    expect(find.textContaining('Books are on the shelf'), findsOneWidget);
    await tester.pumpWidget(app(RewardsScreen(family: f)));
    expect(find.text('Requests'), findsOneWidget);
    expect(find.text('Not today'), findsOneWidget);
    await tester.pumpWidget(app(MissionEditor(family: f, childId: 'k-rounza')));
    expect(find.text('Needs a photo'), findsOneWidget);
    await tester.pumpWidget(app(QuietTimeScreen(family: f, childId: 'k-rounza')));
    expect(find.text('Bedtime lock'), findsOneWidget);
    await tester.pumpWidget(app(MoveToProScreen(family: f, childId: 'k-rounza')));
    expect(find.textContaining('Schedule for'), findsOneWidget);
  });

  testWidgets('Play kid app: today, rewards, me', (tester) async {
    tall(tester);
    final f = previewFamily(kids: true);
    final now = f.familyToday().add(const Duration(hours: 16, minutes: 30));
    final s = previewKidSession(f, 'k-rounza', now: now);
    await tester.pumpWidget(app(KidApp(session: s, onGrownUp: (_) async {}, celebrate: false)));
    expect(find.text('Today’s missions'), findsOneWidget);
    expect(find.text('Math homework'), findsOneWidget);
    expect(find.text('2/5'), findsOneWidget);
    await tester.tap(find.text('Rewards').last);
    await tester.pump();
    expect(find.text('New bike'), findsWidgets);
    await tester.tap(find.text('Me').last);
    await tester.pump();
    expect(find.text('My badges'), findsOneWidget);
  });

  testWidgets('quiet time puts the kid app to sleep', (tester) async {
    tall(tester);
    final f = previewFamily(kids: true);
    final night = f.familyToday().add(const Duration(hours: 22));
    await tester.pumpWidget(app(KidApp(session: previewKidSession(f, 'k-rounza', now: night, lock: true), onGrownUp: (_) async {}, celebrate: false)));
    expect(find.text('Goodnight, Rounza'), findsOneWidget);
  });

  testWidgets('Pro kid app: home, school', (tester) async {
    tall(tester);
    final f = previewFamily(kids: true);
    final now = f.familyToday().add(const Duration(hours: 16, minutes: 30));
    final s = previewKidSession(f, 'k-alward', now: now, schoolOf: 'k-rounza');
    expect(s.isPro, isTrue);
    await tester.pumpWidget(app(KidApp(session: s, onGrownUp: (_) async {}, celebrate: false)));
    expect(find.text('Hey Alward'), findsOneWidget);
    expect(find.text('Fractions worksheet'), findsOneWidget);
    await tester.tap(find.text('School').last);
    await tester.pump();
    expect(find.text('Homework'), findsOneWidget);
  });

  testWidgets('kid phone: who is using it, and the link screen', (tester) async {
    tall(tester);
    final f = previewFamily(kids: true);
    await tester.pumpWidget(app(WhoIsUsingScreen(family: f)));
    expect(find.text('Who’s using this phone?'), findsOneWidget);
    expect(find.text('I’m a parent'), findsOneWidget);
    await tester.pumpWidget(app(KidLinkScreen(api: f.api, onLinked: () async {})));
    expect(find.text('Link this phone'), findsWidgets);
    await tester.pumpWidget(app(KidPhoneScreen(family: f, childId: 'k-alward')));
    expect(find.text('Get a code'), findsOneWidget);
    expect(find.text('Alward’s tablet'), findsOneWidget);
  });
}
