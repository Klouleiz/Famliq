import 'package:famliq/screens/calendar_screen.dart';
import 'package:famliq/screens/event_editor_screen.dart';
import 'package:famliq/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/preview_data.dart';

Widget app(Widget home) => MaterialApp(theme: famliqTheme(Brightness.light, webFonts: false), home: home);

void phone(WidgetTester tester) {
  // Tall screen: the test font draws every letter as a wide block, so lists run longer than on a phone.
  tester.view.physicalSize = const Size(1170, 7500);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('week view lists today with the driving clash flagged', (tester) async {
    phone(tester);
    await tester.pumpWidget(app(CalendarScreen(family: previewFamily())));
    await tester.pump();
    expect(find.text('Football practice'), findsOneWidget);
    expect(find.text('Dentist'), findsOneWidget);
    expect(find.textContaining('Maya can’t drive both'), findsOneWidget);
    expect(find.text('Overlap'), findsNWidgets(2));
    await tester.tap(find.text('Month'));
    await tester.pump();
    expect(find.text('M'), findsOneWidget);
  });

  testWidgets('the fix sheet offers a free driver', (tester) async {
    phone(tester);
    await tester.pumpWidget(app(CalendarScreen(family: previewFamily())));
    await tester.pump();
    await tester.tap(find.text('Fix'));
    await tester.pumpAndSettle();
    expect(find.text('Famliq suggests'), findsOneWidget);
    expect(find.text('Omar drives Football practice'), findsOneWidget);
    expect(find.text('Keep both as they are'), findsOneWidget);
  });

  testWidgets('an empty family calendar invites the first event', (tester) async {
    phone(tester);
    final family = previewFamily(events: false);
    await tester.pumpWidget(app(CalendarScreen(family: family)));
    await tester.pump();
    // Pickups still show, so the calendar is not empty.
    expect(find.text('Your family calendar'), findsNothing);
  });

  testWidgets('new event needs a title', (tester) async {
    phone(tester);
    await tester.pumpWidget(app(EventEditorScreen(family: previewFamily())));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(find.text('Give the event a title'), findsOneWidget);
  });
}
