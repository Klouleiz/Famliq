import 'package:famliq/data/calendar.dart';
import 'package:famliq/data/models.dart';
import 'package:famliq/screens/vault_document_screen.dart';
import 'package:famliq/screens/vault_tab.dart';
import 'package:famliq/state/family_controller.dart';
import 'package:famliq/theme.dart';
import 'package:famliq/widgets/vault_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/preview_data.dart';

Widget app(Widget home) => MaterialApp(theme: famliqTheme(Brightness.light, webFonts: false), home: home);

void tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(1170, 7500);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

void main() {
  test('numbers are masked except the first three and last characters', () {
    expect(maskNumber('784-1990-1234567-1'), '784-••••-•••••••-1');
    expect(maskNumber('N1234567'), 'N12••••7');
    expect(maskNumber('AB1'), '•••');
  });

  test('stored file names are safe and carry the right extension', () {
    expect(safeFileName('My passport (front).HEIC', 'image/heic'), 'My-passport-front.heic');
    expect(safeFileName('???.pdf', 'application/pdf'), 'document.pdf');
    expect(safeFileName('../../etc/passwd', 'image/jpeg'), 'passwd.jpg');
    expect(vaultMime('Scan.PDF'), 'application/pdf');
    expect(vaultMime('photo.jpeg'), 'image/jpeg');
    expect(vaultMime('movie.gif'), isNull);
  });

  test('document rows and expiry', () {
    final d = VaultDoc.fromRow({'id': 'd', 'circle_id': 'c', 'title': 'Emirates ID', 'folder': 'ids',
        'expires_on': '2026-12-23', 'visibility': 'private', 'remind': true, 'mime_type': 'image/jpeg', 'size_bytes': 1200});
    expect(d.expiresOn, DateTime.utc(2026, 12, 23));
    expect(d.private, isTrue);
    expect(d.isImage, isTrue);
    expect(d.daysLeft(DateTime(2026, 11, 23)), 30);
    expect(expiryBadge(30)!.$1, '30 days');
    expect(expiryBadge(45)!.$2, isNot(expiryBadge(30)!.$2));
    expect(expiryBadge(200), isNull);
    expect(expiryBadge(-2)!.$1, 'Expired');
  });

  test('renewals appear on the calendar on the expiry day (when reminders are on)', () {
    final on = VaultDoc(id: 'a', circleId: 'c', title: 'Passport', folder: VaultFolder.ids, expiresOn: DateTime.utc(2026, 12, 3));
    final off = VaultDoc(id: 'b', circleId: 'c', title: 'Visa', folder: VaultFolder.ids, expiresOn: DateTime.utc(2026, 12, 3), remind: false);
    final items = calendarItems(events: const [], pickups: const [], documents: [on, off],
        from: DateTime.utc(2026, 12, 1), to: DateTime.utc(2026, 12, 8));
    expect(items.map((i) => i.title), ['Passport expires']);
    expect(items.single.allDay, isTrue);
    expect(items.single.isRenewal, isTrue);
  });

  testWidgets('Vault home shows what expires soon and folder counts', (tester) async {
    tall(tester);
    await tester.pumpWidget(app(Scaffold(body: VaultTab(family: previewFamily()))));
    await tester.pump();
    expect(find.text('Expiring soon'), findsOneWidget);
    expect(find.text('Emirates ID'), findsOneWidget);
    expect(find.text('Car registration'), findsOneWidget);
    expect(find.text('IDs & passports'), findsOneWidget);
    expect(find.text('2 files'), findsWidgets);
  });

  testWidgets('an empty Vault invites the first document', (tester) async {
    tall(tester);
    await tester.pumpWidget(app(Scaffold(body: VaultTab(family: previewFamily(vault: false)))));
    await tester.pump();
    expect(find.text('Your family’s documents, safe'), findsOneWidget);
    expect(find.textContaining('encrypted'), findsNothing);
  });

  testWidgets('document page hides the number until the eye is tapped', (tester) async {
    tall(tester);
    await tester.pumpWidget(app(VaultDocumentScreen(family: previewFamily(), docId: 'd1')));
    await tester.pump();
    expect(find.text('784-••••-•••••••-1'), findsOneWidget);
    expect(find.text('784-1990-1234567-1'), findsNothing);
    await tester.tap(find.byTooltip('Show number'));
    await tester.pump();
    expect(find.text('784-1990-1234567-1'), findsOneWidget);
  });
}
