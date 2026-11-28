import 'package:famliq/screens/notifications_screen.dart';
import 'package:famliq/screens/shell.dart';
import 'package:famliq/state/app_settings.dart';
import 'package:famliq/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/preview_data.dart';

Widget app(Widget home) => MaterialApp(theme: famliqTheme(Brightness.light, webFonts: false), home: home);

void phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('More tab lists the ST2 rows; the organizer can invite', (tester) async {
    phone(tester);
    await tester.pumpWidget(app(MainShell(family: previewFamily(), theme: ThemeController(), initialTab: 3)));
    await tester.pump();
    for (final text in ['More', 'Sam', 'Organizer · The Klouleiz', 'Family members', '3 people', 'Invite family',
        'Notifications', 'Home services', 'Settings', 'Privacy & security', 'Help & feedback']) {
      expect(find.text(text), findsWidgets, reason: text);
    }
  });

  testWidgets('a member does not get the invite row', (tester) async {
    phone(tester);
    await tester.pumpWidget(app(MainShell(family: previewFamily(owner: false), theme: ThemeController(), initialTab: 3)));
    await tester.pump();
    expect(find.text('Member · The Klouleiz'), findsOneWidget);
    expect(find.text('Invite family'), findsNothing);
  });

  testWidgets('tab bar switches between Home, Family, Vault and More', (tester) async {
    phone(tester);
    await tester.pumpWidget(app(MainShell(family: previewFamily(), theme: ThemeController())));
    await tester.pump();
    expect(find.textContaining('needs you'), findsOneWidget);
    expect(find.text('Pay tracker'), findsOneWidget);
    await tester.tap(find.text('Family').last);
    await tester.pump();
    expect(find.text('Together', skipOffstage: false), findsOneWidget);
    await tester.tap(find.text('Vault').last);
    await tester.pump();
    expect(find.text('Folders'), findsOneWidget);
    await tester.tap(find.text('More').last);
    await tester.pump();
    expect(find.text('Help & feedback'), findsOneWidget);
  });

  testWidgets('notifications put what needs you first, with answer buttons', (tester) async {
    phone(tester);
    await tester.pumpWidget(app(NotificationsScreen(family: previewFamily())));
    await tester.pump();
    expect(find.text('School pickup for you'), findsOneWidget);
    expect(find.text('Accept'), findsOneWidget);
    expect(find.text('Maya accepted swimming pickup'), findsOneWidget);
    await tester.tap(find.text('Needs you'));
    await tester.pump();
    expect(find.text('Maya accepted swimming pickup'), findsNothing);
  });
}
