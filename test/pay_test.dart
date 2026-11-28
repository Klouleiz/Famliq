import 'package:famliq/data/pay.dart';
import 'package:famliq/screens/pay/pay_detail.dart';
import 'package:famliq/screens/pay/pay_forms.dart';
import 'package:famliq/screens/pay/pay_screens.dart';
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

PayItem bill(String id, double amount, DateTime start, {int every = 1, bool auto = false, PayCategory c = PayCategory.power}) =>
    PayItem(id: id, kind: PayKind.bill, title: id, category: c, amount: amount, startOn: start, everyMonths: every, autoPay: auto);

void main() {
  test('months move on the same day, or the last day of a short month', () {
    expect(addMonths(d(2026, 1, 31), 1), d(2026, 2, 28));
    expect(addMonths(d(2026, 2, 28), 1, 31), d(2026, 3, 31));
    expect(addMonths(d(2026, 12, 5), 1), d(2027, 1, 5));
    expect(addMonths(d(2026, 11, 24), -11, 1), d(2025, 12, 1));
  });

  final car = PayItem(id: 'car', kind: PayKind.plan, title: 'Car — Nissan Patrol', category: PayCategory.car,
      amount: 1850, total: 88800, alreadyPaid: 25900, startOn: d(2026, 11, 24));

  test('a plan: 88,800 with 25,900 already paid, 1,850 a month', () {
    final p = planProgress(car, const []);
    expect(p.count, 48);
    expect(p.paidCount, 14);
    expect(p.leftCount, 34);
    expect(p.left, 62900);
    expect(p.next!.index, 15);
    expect(p.next!.dueOn, d(2026, 11, 24));
    expect(p.lastDue, d(2029, 8, 24));
    expect((p.fraction * 100).floor(), 29);
    final preview = planPreview(total: 88800, alreadyPaid: 25900, monthly: 1850, first: d(2026, 11, 24));
    expect(preview.left, 34);
    expect(preview.last, d(2029, 8, 24));

    final paid = [PayRecord(id: 'r', itemId: 'car', dueOn: d(2026, 11, 24), paidOn: d(2026, 11, 23), amount: 1850)];
    final after = planProgress(car, paid);
    expect(after.paidCount, 15);
    expect(after.next!.index, 16);
    expect(after.next!.dueOn, d(2026, 12, 24));
    expect(after.left, 61050);
  });

  test('the last plan payment can be smaller, and nothing is due once it is paid off', () {
    final sofa = PayItem(id: 's', kind: PayKind.plan, title: 'Sofa', category: PayCategory.furniture, amount: 1000,
        total: 2500, startOn: d(2026, 1, 10));
    expect([for (final x in payDues([sofa], const [], d(2026, 1, 1), d(2026, 12, 31))) x.amount], [1000, 1000, 500]);
    final early = [PayRecord(id: '1', itemId: 's', dueOn: d(2026, 1, 10), paidOn: d(2026, 1, 9), amount: 2500)];
    final p = planProgress(sofa, early);
    expect(p.done, isTrue);
    expect(p.next, isNull);
    expect(payDues([sofa], early, d(2026, 1, 1), d(2026, 12, 31)).length, 1);
  });

  test('bills repeat monthly, every 3 months or yearly on their day', () {
    List<DateTime> dates(PayItem i, DateTime from, DateTime to) => [for (final x in payDues([i], const [], from, to)) x.dueOn];
    expect(dates(bill('m', 10, d(2026, 1, 31)), d(2026, 1, 1), d(2026, 4, 30)),
        [d(2026, 1, 31), d(2026, 2, 28), d(2026, 3, 31), d(2026, 4, 30)]);
    expect(dates(bill('q', 10, d(2026, 12, 1), every: 3), d(2026, 11, 1), d(2027, 10, 1)),
        [d(2026, 12, 1), d(2027, 3, 1), d(2027, 6, 1), d(2027, 9, 1)]);
    expect(dates(bill('y', 10, d(2024, 2, 29), every: 12), d(2025, 1, 1), d(2028, 12, 31)),
        [d(2025, 2, 28), d(2026, 2, 28), d(2027, 2, 28), d(2028, 2, 29)]);
    expect(dates(bill('m', 10, d(2026, 6, 15)), d(2027, 3, 1), d(2027, 3, 31)), [d(2027, 3, 15)]);
  });

  test('late, upcoming and automatic payments add up', () {
    final today = d(2026, 11, 20);
    final power = bill('power', 640, d(2026, 8, 18));
    final net = bill('net', 389, d(2026, 10, 22), auto: true, c: PayCategory.internet);
    final records = [
      for (final (k, a) in const [(0, 560.0), (1, 590.0), (2, 620.0)])
        PayRecord(id: '$k', itemId: 'power', dueOn: addMonths(d(2026, 8, 18), k), paidOn: addMonths(d(2026, 8, 18), k), amount: a),
    ];
    final s = paySummary([power, net], records, today);
    expect(s.late.single.dueOn, d(2026, 11, 18));
    expect(dueLabel(s.late.single, today), '2 days late');
    expect(s.upcoming.first.item.id, 'net');
    expect(s.upcoming.first.dueOn, d(2026, 11, 22));
    expect(s.paidThisMonth, 0);
    expect(s.stillThisMonth, 1029);
    expect(s.next30, 1669);
    final paid = paidBetween([power, net], records, d(2026, 10, 1), today);
    expect([for (final p in paid) p.amount], [389, 620]);
    expect(paid.first.automatic, isTrue);
    expect(dueLabel(payDueOn(net, records, d(2026, 10, 22))!, today), 'Paid automatically');
  });

  test('the next 12 months, and which months are heavy', () {
    final today = d(2026, 11, 20);
    final items = [
      bill('Electricity', 640, d(2026, 8, 18)),
      bill('Rent', 8500, d(2026, 12, 5), c: PayCategory.rent),
      bill('School fees', 12400, d(2026, 12, 1), every: 3, c: PayCategory.school),
    ];
    final months = nextTwelveMonths(items, const [], today);
    expect(months.length, 12);
    expect(months.first.month, d(2026, 11, 1));
    expect(months.first.total, 640);
    expect(months[1].total, 21540);
    expect(months[1].dues.length, 3);
    expect(heavyMonthsNote(months), 'December, March, June and September are heavy — School fees land then.');
    expect(heavyMonthsNote(nextTwelveMonths([items[0]], const [], today)), isNull);
  });

  test('money is written and read the way people type it', () {
    expect(money(24650), '24,650');
    expect(money(389.5), '389.50');
    expect(money(1234567.891), '1,234,567.89');
    expect(money(0), '0');
    expect(parseMoney('1,850'), 1850);
    expect(parseMoney(' 640.5 AED '), 640.5);
    expect(parseMoney('abc'), isNull);
    expect(ordinal(1), '1st');
    expect(ordinal(12), '12th');
    expect(ordinal(23), '23rd');
  });

  test('filters and the spreadsheet export', () {
    final rent = bill('Rent', 8500, d(2026, 12, 5), c: PayCategory.rent);
    expect(const PayFilter(groups: {PayGroup.home}).matches(rent), isTrue);
    expect(const PayFilter(groups: {PayGroup.utilities}).matches(rent), isFalse);
    expect(const PayFilter(kinds: {PayKind.plan}).matches(car), isTrue);
    expect(const PayFilter(payers: {'u-1'}).matches(car), isFalse);
    final csv = payCsv(
      [PaidEntry(item: car, paidOn: d(2026, 11, 23), dueOn: d(2026, 11, 24), amount: 1850,
          record: PayRecord(id: 'r', itemId: 'car', dueOn: d(2026, 11, 24), paidOn: d(2026, 11, 23), amount: 1850, paidBy: 'u-1'))],
      [PayDue(item: bill('Water, "big"', 120, d(2026, 12, 1)), dueOn: d(2026, 12, 1), amount: 120)],
      (id) => id == 'u-1' ? 'Sam' : '',
      'AED',
    );
    final lines = csv.trim().split('\n');
    expect(lines.first, 'Status,Name,Category,Due,Paid on,Amount (AED),Who pays / paid');
    expect(lines[1], 'Paid,Car — Nissan Patrol,Car,2026-11-24,2026-11-23,1850.00,Sam');
    expect(lines[2], 'To pay,"Water, ""big""",Electricity,2026-12-01,,120.00,');
  });

  testWidgets('Pay tracker: late bill, next 30 days, plans and paid', (tester) async {
    tall(tester);
    await tester.pumpWidget(app(PayTrackerScreen(family: previewFamily())));
    await tester.pumpAndSettle();
    expect(find.text('Next 30 days'), findsOneWidget);
    expect(find.textContaining('Electricity & water is'), findsOneWidget);
    expect(find.text('Paid this month'), findsOneWidget);
    await tester.tap(find.text('Plans'));
    await tester.pumpAndSettle();
    expect(find.text('Left on all plans'), findsOneWidget);
    expect(find.text('Car — Nissan Patrol'), findsOneWidget);
    expect(find.text('Regular bills'), findsOneWidget);
    await tester.tap(find.text('Paid').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Paid in '), findsOneWidget);
    expect(find.text('Rent'), findsWidgets);
  });

  testWidgets('plan detail shows payment 15 of 48 and the next payment', (tester) async {
    tall(tester);
    await tester.pumpWidget(app(PlanDetailScreen(family: previewFamily(), itemId: 'pl1')));
    await tester.pumpAndSettle();
    expect(find.text('Car — Nissan Patrol'), findsOneWidget);
    expect(find.textContaining('15 of 48'), findsOneWidget);
    expect(find.text('Mark next as paid'), findsOneWidget);
    expect(find.text('Car registration'), findsOneWidget);
  });

  testWidgets('a late bill: average insight and remind whoever pays', (tester) async {
    tall(tester);
    final f = previewFamily();
    final late = f.paySummaryNow().late.single;
    await tester.pumpWidget(app(PaymentDetailScreen(family: f, itemId: 'b1', dueOn: late.dueOn)));
    await tester.pumpAndSettle();
    expect(find.textContaining('late'), findsWidgets);
    expect(find.text('Last 3 bills averaged 590 AED — this one is 8% higher.'), findsOneWidget);
    expect(find.text('Mark as paid'), findsOneWidget);
    expect(find.text('Remind Maya'), findsOneWidget);
  });

  testWidgets('adding a plan works out when it is done', (tester) async {
    tall(tester);
    await tester.pumpWidget(app(PayItemEditor(family: previewFamily(), kind: PayKind.plan)));
    await tester.pumpAndSettle();
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'Car');
    await tester.enterText(fields.at(1), '88,800');
    await tester.enterText(fields.at(2), '25900');
    await tester.enterText(fields.at(3), '1850');
    await tester.pumpAndSettle();
    expect(find.textContaining('34 payments left'), findsOneWidget);
  });

  testWidgets('empty Pay tracker, and hidden from a member', (tester) async {
    tall(tester);
    await tester.pumpWidget(app(PayTrackerScreen(family: previewFamily(pay: false))));
    await tester.pumpAndSettle();
    expect(find.text('Never miss a payment'), findsOneWidget);
    await tester.pumpWidget(app(PayTrackerScreen(family: previewFamily(owner: false, payHidden: true))));
    await tester.pumpAndSettle();
    expect(find.text('The organizer keeps the Pay tracker private'), findsOneWidget);
  });
}
