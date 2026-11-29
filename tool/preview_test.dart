// Renders screen previews as PNGs (Roboto stands in for Inter here). Run in CI:
//   flutter test tool/preview_test.dart --update-goldens
// Output: tool/previews/*.png
import 'dart:io';
import 'dart:typed_data';

import 'package:famliq/screens/calendar_screen.dart';
import 'package:famliq/screens/edit_profile_screen.dart';
import 'package:famliq/screens/event_detail_screen.dart';
import 'package:famliq/screens/event_editor_screen.dart';
import 'package:famliq/screens/help_screen.dart';
import 'package:famliq/screens/members_screen.dart';
import 'package:famliq/screens/kids/kid_app.dart';
import 'package:famliq/screens/kids/kid_link.dart';
import 'package:famliq/screens/kids/kid_play.dart';
import 'package:famliq/screens/kids/kid_pro.dart';
import 'package:famliq/screens/kids/kids_forms.dart';
import 'package:famliq/screens/kids/kids_parent.dart';
import 'package:famliq/screens/kids/kids_review.dart';
import 'package:famliq/screens/notifications_screen.dart';
import 'package:famliq/screens/privacy_screen.dart';
import 'package:famliq/screens/settings_screen.dart';
import 'package:famliq/screens/health/health_screens.dart';
import 'package:famliq/screens/health/medicine_screens.dart';
import 'package:famliq/screens/members_screen.dart';
import 'package:famliq/screens/pay/pay_detail.dart';
import 'package:famliq/screens/pay/pay_forms.dart';
import 'package:famliq/screens/pay/pay_screens.dart';
import 'package:famliq/screens/school/exam_screens.dart';
import 'package:famliq/screens/school/grades_screens.dart';
import 'package:famliq/screens/school/homework_screens.dart';
import 'package:famliq/screens/school/notes_screens.dart';
import 'package:famliq/screens/school/school_screen.dart';
import 'package:famliq/screens/school/timetable_screens.dart';
import 'package:famliq/screens/shell.dart';
import 'package:famliq/screens/name_screen.dart';
import 'package:famliq/screens/sign_in_screen.dart';
import 'package:famliq/screens/start_family_screen.dart';
import 'package:famliq/screens/welcome_screen.dart';
import 'package:famliq/screens/vault_details_screen.dart';
import 'package:famliq/screens/vault_document_screen.dart';
import 'package:famliq/screens/vault_folder_screen.dart';
import 'package:famliq/screens/vault_renewals_screen.dart';
import 'package:famliq/data/models.dart';
import 'package:famliq/data/pay.dart';
import 'package:famliq/state/app_settings.dart';
import 'package:famliq/state/family_controller.dart';
import 'package:famliq/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../test/support/preview_data.dart';

Future<void> _loadFonts() async {
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root == null) return;
  final dir = Directory('$root/bin/cache/artifacts/material_fonts');
  if (!dir.existsSync()) return;
  Future<ByteData> bytes(File f) async => ByteData.view((await f.readAsBytes()).buffer);
  final files = dir.listSync().whereType<File>().toList();
  final roboto = FontLoader('Roboto');
  for (final f in files.where((f) => f.uri.pathSegments.last.startsWith('Roboto-') && f.path.endsWith('.ttf'))) {
    roboto.addFont(bytes(f));
  }
  await roboto.load();
  final icons = files.where((f) => f.uri.pathSegments.last.startsWith('MaterialIcons-Regular'));
  if (icons.isNotEmpty) {
    final loader = FontLoader('MaterialIcons')..addFont(bytes(icons.first));
    await loader.load();
  }
}

void main() {
  Future<void> shot(WidgetTester tester, String name, Widget home, {Brightness brightness = Brightness.light}) async {
    await tester.runAsync(_loadFonts);
    debugDisableShadows = false; // draw real shadows instead of the test outline
    addTearDown(() => debugDisableShadows = true);
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: famliqTheme(Brightness.light, webFonts: false),
      darkTheme: famliqTheme(Brightness.dark, webFonts: false),
      themeMode: brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
      home: home,
    ));
    await tester.pump(const Duration(milliseconds: 400));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('previews/$name.png'));
  }

  ThemeController theme() => ThemeController(ThemeMode.light);

  testWidgets('01 home', (t) => shot(t, '01-home', MainShell(family: previewFamily(), theme: theme())));
  testWidgets('02 family', (t) => shot(t, '02-family', MainShell(family: previewFamily(), theme: theme(), initialTab: 1)));
  testWidgets('03 vault', (t) => shot(t, '03-vault', MainShell(family: previewFamily(), theme: theme(), initialTab: 2)));
  testWidgets('04 more', (t) => shot(t, '04-more', MainShell(family: previewFamily(), theme: theme(), initialTab: 3)));
  testWidgets('05 notifications', (t) => shot(t, '05-notifications', NotificationsScreen(family: previewFamily())));
  testWidgets('06 members', (t) => shot(t, '06-members', MembersScreen(family: previewFamily())));
  testWidgets('07 edit profile', (t) => shot(t, '07-edit-profile', EditProfileScreen(family: previewFamily())));
  testWidgets('08 settings', (t) => shot(t, '08-settings', SettingsScreen(family: previewFamily(), theme: theme())));
  testWidgets('09 privacy', (t) => shot(t, '09-privacy', PrivacyScreen(family: previewFamily())));
  testWidgets('10 help', (t) => shot(t, '10-help', HelpScreen(family: previewFamily())));
  testWidgets('11 more dark', (t) => shot(t, '11-more-dark',
      MainShell(family: previewFamily(), theme: ThemeController(ThemeMode.dark), initialTab: 3),
      brightness: Brightness.dark));
  testWidgets('12 member view', (t) => shot(t, '12-more-member', MainShell(family: previewFamily(owner: false), theme: theme(), initialTab: 3)));
  testWidgets('13 calendar week', (t) => shot(t, '13-calendar-week', CalendarScreen(family: previewFamily())));
  testWidgets('14 calendar month',
      (t) => shot(t, '14-calendar-month', CalendarScreen(family: previewFamily(), initialView: CalView.month)));
  testWidgets('15 event detail', (t) {
    final family = previewFamily();
    final item = family.itemsOn(family.familyNow()).firstWhere((i) => i.title == 'Football practice');
    return shot(t, '15-event-detail', EventDetailScreen(family: family, item: item));
  });
  testWidgets('16 new event', (t) => shot(t, '16-new-event', EventEditorScreen(family: previewFamily())));
  testWidgets('17 home with calendar', (t) => shot(t, '17-home-calendar',
      MainShell(family: previewFamily(), theme: theme())));
  testWidgets('18 fix sheet', (t) async {
    await shot(t, '18-fix-sheet-before', CalendarScreen(family: previewFamily()));
    await t.tap(find.text('Fix'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('previews/18-fix-sheet.png'));
  });
  testWidgets('19 nothing planned', (t) {
    final family = previewFamily(events: false);
    return shot(t, '19-calendar-nothing-planned', CalendarScreen(family: family, initialDay: DateTime.utc(2030, 1, 1)));
  });
  testWidgets('20 vault', (t) => shot(t, '20-vault', MainShell(family: previewFamily(), theme: theme(), initialTab: 2)));
  testWidgets('21 vault folder',
      (t) => shot(t, '21-vault-folder', VaultFolderScreen(family: previewFamily(), folder: VaultFolder.ids)));
  testWidgets('22 vault document', (t) => shot(t, '22-vault-document', VaultDocumentScreen(family: previewFamily(), docId: 'd1')));
  testWidgets('23 vault details', (t) => shot(t, '23-vault-details', VaultDetailsScreen(family: previewFamily(), doc: previewFamily().document('d1'))));
  testWidgets('24 vault renewals', (t) => shot(t, '24-vault-renewals', VaultRenewalsScreen(family: previewFamily())));
  testWidgets('25 vault empty',
      (t) => shot(t, '25-vault-empty', MainShell(family: previewFamily(vault: false), theme: theme(), initialTab: 2)));
  testWidgets('26 health', (t) => shot(t, '26-health', HealthHomeScreen(family: previewFamily())));
  testWidgets('27 person health', (t) => shot(t, '27-person-health', PersonHealthScreen(family: previewFamily(), personId: 'k-rounza')));
  testWidgets('28 medicine', (t) => shot(t, '28-medicine', MedicineDetailScreen(family: previewFamily(), medicineId: 'm1')));
  testWidgets('29 add medicine', (t) => shot(t, '29-add-medicine', MedicineEditorScreen(family: previewFamily())));
  testWidgets('30 emergency card', (t) => shot(t, '30-emergency-card', EmergencyCardScreen(family: previewFamily(), personId: 'k-rounza')));
  testWidgets('31 vaccinations', (t) => shot(t, '31-vaccinations', VaccinationsScreen(family: previewFamily(), personId: 'k-rounza')));
  testWidgets('32 members with children', (t) => shot(t, '32-members', MembersScreen(family: previewFamily())));
  testWidgets('33 home sections', (t) => shot(t, '33-home', MainShell(family: previewFamily(), theme: theme())));
  testWidgets('34 health empty', (t) => shot(t, '34-health-empty', HealthHomeScreen(family: previewFamily(health: false, events: false))));
  testWidgets('35 pay tracker', (t) => shot(t, '35-pay-tracker', PayTrackerScreen(family: previewFamily())));
  testWidgets('36 pay plans', (t) => shot(t, '36-pay-plans', PayTrackerScreen(family: previewFamily(), initialTab: 1)));
  testWidgets('37 pay paid', (t) => shot(t, '37-pay-paid', PayTrackerScreen(family: previewFamily(), initialTab: 2)));
  testWidgets('38 plan detail', (t) => shot(t, '38-pay-plan-detail', PlanDetailScreen(family: previewFamily(), itemId: 'pl1')));
  testWidgets('39 bill detail', (t) {
    final f = previewFamily();
    return shot(t, '39-pay-bill-detail', PaymentDetailScreen(family: f, itemId: 'b1', dueOn: f.paySummaryNow().late.first.dueOn));
  });
  testWidgets('40 pay add', (t) => shot(t, '40-pay-add', PayChooserScreen(family: previewFamily())));
  testWidgets('41 plan form', (t) {
    final f = previewFamily();
    return shot(t, '41-pay-plan-form', PayItemEditor(family: f, kind: PayKind.plan, item: f.payItem('pl1')));
  });
  testWidgets('42 bill form', (t) {
    final f = previewFamily();
    return shot(t, '42-pay-bill-form', PayItemEditor(family: f, kind: PayKind.bill, item: f.payItem('b1')));
  });
  testWidgets('43 next 12 months', (t) => shot(t, '43-pay-year', PayYearScreen(family: previewFamily())));
  testWidgets('44 pay settings', (t) => shot(t, '44-pay-settings', PaySettingsScreen(family: previewFamily())));
  testWidgets('45 pay empty', (t) => shot(t, '45-pay-empty', PayTrackerScreen(family: previewFamily(pay: false))));
  testWidgets('46 one-time form', (t) => shot(t, '46-pay-once-form', PayItemEditor(family: previewFamily(), kind: PayKind.once)));
  testWidgets('47 plan history', (t) => shot(t, '47-pay-history', PayHistoryScreen(family: previewFamily(), itemId: 'pl1')));
  testWidgets('48 all set', (t) => shot(t, '48-pay-all-set', PayAllSetScreen(family: previewFamily(), itemId: 'pl1')));
  testWidgets('49 home with pay', (t) => shot(t, '49-home-pay', MainShell(family: previewFamily(), theme: theme())));
  testWidgets('50 pay tracker dark', (t) => shot(t, '50-pay-tracker-dark', PayTrackerScreen(family: previewFamily()),
      brightness: Brightness.dark));
  testWidgets('51 school', (t) => shot(t, '51-school', SchoolScreen(family: previewFamily())));
  testWidgets('52 homework', (t) => shot(t, '52-homework', HomeworkScreen(family: previewFamily(), homeworkId: 'hw1')));
  testWidgets('53 add homework', (t) => shot(t, '53-add-homework', HomeworkEditor(family: previewFamily(), childId: 'k-rounza')));
  testWidgets('54 exams', (t) => shot(t, '54-exams', ExamsScreen(family: previewFamily())));
  testWidgets('55 prep plan', (t) => shot(t, '55-prep-plan', ExamScreen(family: previewFamily(), examId: 'ex1')));
  testWidgets('56 grades', (t) => shot(t, '56-grades', GradesScreen(family: previewFamily())));
  testWidgets('57 timetable', (t) => shot(t, '57-timetable', TimetableScreen(family: previewFamily())));
  testWidgets('58 from school', (t) => shot(t, '58-from-school', SchoolNotesScreen(family: previewFamily())));
  testWidgets('59 school empty', (t) => shot(t, '59-school-empty', SchoolScreen(family: previewFamily(school: false))));
  testWidgets('60 add exam', (t) => shot(t, '60-add-exam', ExamEditor(family: previewFamily(), childId: 'k-rounza')));
  testWidgets('61 subject', (t) => shot(t, '61-subject', SubjectScreen(family: previewFamily(), subjectId: 's-math')));
  testWidgets('62 trip permission', (t) => shot(t, '62-trip-permission', SchoolNoteScreen(family: previewFamily(), noteId: 'n1')));
  testWidgets('63 edit timetable', (t) => shot(t, '63-edit-timetable', TimetableEditor(family: previewFamily(), childId: 'k-rounza')));
  testWidgets('64 school dark', (t) => shot(t, '64-school-dark', SchoolScreen(family: previewFamily()), brightness: Brightness.dark));
  testWidgets('65 welcome', (t) => shot(t, '65-welcome', WelcomeScreen(api: previewFamily().api)));
  testWidgets('66 sign in', (t) => shot(t, '66-sign-in', SignInScreen(api: previewFamily().api, mode: AuthMode.signIn)));
  testWidgets('67 create account', (t) => shot(t, '67-create-account', SignInScreen(api: previewFamily().api, mode: AuthMode.create)));
  testWidgets('68 your name', (t) => shot(t, '68-your-name', NameScreen(api: previewFamily().api, onDone: () {})));
  testWidgets('69 start a family', (t) => shot(t, '69-start-family', StartFamilyScreen(api: previewFamily().api, onReady: (_) {})));

  // Kids (parent KD, Play KA, Pro KP, ON16)
  FamilyController kf() => previewFamily(kids: true);
  DateTime at(FamilyController f, int h, [int m = 0]) => f.familyToday().add(Duration(hours: h, minutes: m));
  Widget play(FamilyController f, {int tab = 0, bool night = false}) => KidApp(
      session: previewKidSession(f, 'k-rounza', now: at(f, night ? 22 : 16, 30), lock: night),
      onGrownUp: (_) async {},
      startTab: tab,
      celebrate: false);
  Widget pro(FamilyController f, {int tab = 0, bool night = false}) => KidApp(
      session: previewKidSession(f, 'k-alward', now: at(f, night ? 22 : 16, 30), lock: night, schoolOf: 'k-rounza'),
      onGrownUp: (_) async {},
      startTab: tab,
      celebrate: false);
  testWidgets('70 kids', (t) => shot(t, '70-kids', KidsScreen(family: kf())));
  testWidgets('71 kid detail', (t) => shot(t, '71-kid-detail', KidDetailScreen(family: kf(), childId: 'k-alward')));
  testWidgets('72 new mission', (t) => shot(t, '72-new-mission', MissionEditor(family: kf(), childId: 'k-rounza')));
  testWidgets('73 review photo', (t) => shot(t, '73-review', ReviewScreen(family: kf(), runId: 'r-a2')));
  testWidgets('74 rewards', (t) => shot(t, '74-rewards', RewardsScreen(family: kf())));
  testWidgets('75 new reward', (t) => shot(t, '75-new-reward', RewardEditor(family: kf())));
  testWidgets('76 encourage', (t) => shot(t, '76-encourage', EncourageScreen(family: kf(), childId: 'k-alward')));
  testWidgets('77 kid activity', (t) => shot(t, '77-kid-activity', KidActivityScreen(family: kf(), childId: 'k-alward')));
  testWidgets('78 new challenge', (t) => shot(t, '78-new-challenge', ChallengeEditor(family: kf())));
  testWidgets('79 challenge', (t) => shot(t, '79-challenge', ChallengeScreen(family: kf(), challengeId: 'ch1')));
  testWidgets('80 quiet time', (t) => shot(t, '80-quiet-time', QuietTimeScreen(family: kf(), childId: 'k-rounza')));
  testWidgets('81 move to pro', (t) => shot(t, '81-move-to-pro', MoveToProScreen(family: kf(), childId: 'k-rounza')));
  testWidgets('82 kids empty', (t) => shot(t, '82-kids-empty', KidsScreen(family: previewFamily())));
  testWidgets('83 kid phone', (t) => shot(t, '83-kid-phone', KidPhoneScreen(family: kf(), childId: 'k-alward')));
  testWidgets('84 who is using', (t) => shot(t, '84-who-is-using', WhoIsUsingScreen(family: kf())));
  testWidgets('85 link phone', (t) => shot(t, '85-link-phone', KidLinkScreen(api: kf().api, onLinked: () async {})));
  testWidgets('86 parent pin', (t) => shot(t, '86-parent-pin', PinScreen(userId: 'u-sam', setting: true, childName: 'Rounza')));
  testWidgets('87 play today', (t) => shot(t, '87-play-today', play(kf())));
  testWidgets('88 play mission', (t) {
    final f = kf();
    return shot(t, '88-play-mission', MissionScreen(session: previewKidSession(f, 'k-rounza', now: at(f, 16, 30)), missionId: 'm1'));
  });
  testWidgets('89 play space', (t) => shot(t, '89-play-space', play(kf(), tab: 1)));
  testWidgets('90 play rewards', (t) => shot(t, '90-play-rewards', play(kf(), tab: 2)));
  testWidgets('91 play ask', (t) {
    final f = kf();
    final s = previewKidSession(f, 'k-rounza', now: at(f, 16, 30));
    return shot(t, '91-play-ask', Scaffold(
        body: Align(alignment: Alignment.bottomCenter, child: AskRewardSheet(session: s, reward: f.kidsData.reward('w2')!))));
  });
  testWidgets('92 play me', (t) => shot(t, '92-play-me', play(kf(), tab: 3)));
  testWidgets('93 woohoo', (t) {
    final f = kf();
    return shot(t, '93-woohoo',
        CelebrateScreen(session: previewKidSession(f, 'k-rounza', now: at(f, 16, 30)), points: 20, line: 'Sam loved your tidy room'));
  });
  testWidgets('94 all done', (t) {
    final f = kf();
    return shot(t, '94-all-done', AllDoneScreen(session: previewKidSession(f, 'k-rounza', now: at(f, 16, 30))));
  });
  testWidgets('95 meet hugi', (t) {
    final f = kf();
    return shot(t, '95-meet-hugi', MeetHugiScreen(session: previewKidSession(f, 'k-rounza', now: at(f, 16, 30))));
  });
  testWidgets('96 sent', (t) {
    final f = kf();
    return shot(t, '96-sent',
        SentScreen(session: previewKidSession(f, 'k-rounza', now: at(f, 16, 30)), mission: f.kidsData.mission('m1')!));
  });
  testWidgets('97 family team', (t) {
    final f = kf();
    return shot(t, '97-family-team', TeamScreen(session: previewKidSession(f, 'k-rounza', now: at(f, 16, 30)), challengeId: 'ch1'));
  });
  testWidgets('98 goodnight', (t) => shot(t, '98-goodnight', play(kf(), night: true)));
  testWidgets('99 play today dark', (t) => shot(t, '99-play-today-dark', play(kf()), brightness: Brightness.dark));
  testWidgets('100 pro home', (t) => shot(t, '100-pro-home', pro(kf())));
  testWidgets('101 pro school', (t) => shot(t, '101-pro-school', pro(kf(), tab: 1)));
  testWidgets('102 pro space', (t) => shot(t, '102-pro-space', pro(kf(), tab: 2)));
  testWidgets('103 pro me', (t) => shot(t, '103-pro-me', pro(kf(), tab: 3)));
  testWidgets('104 pro level', (t) {
    final f = kf();
    return shot(t, '104-pro-level', LevelScreen(session: previewKidSession(f, 'k-alward', now: at(f, 16, 30))));
  });
  testWidgets('105 pro rewards', (t) {
    final f = kf();
    return shot(t, '105-pro-rewards', ProRewardsScreen(session: previewKidSession(f, 'k-alward', now: at(f, 16, 30))));
  });
  testWidgets('106 pro welcome', (t) {
    final f = kf();
    return shot(t, '106-pro-welcome', ProWelcomeScreen(session: previewKidSession(f, 'k-alward', now: at(f, 16, 30))));
  });
  testWidgets('107 wind-down', (t) => shot(t, '107-wind-down', pro(kf(), night: true)));
  testWidgets('108 home with kids', (t) => shot(t, '108-home-kids', MainShell(family: kf(), theme: theme())));
  testWidgets('109 family with kids', (t) => shot(t, '109-family-kids', MainShell(family: kf(), theme: theme(), initialTab: 1)));
}
