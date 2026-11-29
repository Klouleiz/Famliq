import 'package:flutter/material.dart';

import '../data/calendar.dart';
import '../data/models.dart';
import '../state/app_settings.dart';
import '../state/family_controller.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/invite_flow.dart';
import 'assign_pickup_screen.dart';
import 'calendar_screen.dart';
import 'event_detail_screen.dart';
import 'event_editor_screen.dart';
import 'family_tab.dart';
import 'health/health_screens.dart';
import 'health/medicine_screens.dart';
import 'kids/kids_parent.dart';
import 'home_tab.dart';
import 'members_screen.dart';
import 'more_tab.dart';
import 'notifications_screen.dart';
import 'pay/pay_forms.dart';
import 'pay/pay_screens.dart';
import 'school/school_screen.dart';
import 'start_family_screen.dart';
import 'vault_document_screen.dart';
import 'vault_tab.dart';

/// HM6 — the app frame: four tabs and the centre Famliq button.
class MainShell extends StatefulWidget {
  const MainShell({super.key, required this.family, required this.theme, this.initialTab = 0});
  final FamilyController family;
  final ThemeController theme;
  final int initialTab;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  late int _tab = widget.initialTab;
  FamilyController get f => widget.family;

  void _push(Widget page) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  void _openNotifications() => _push(NotificationsScreen(family: f));
  void _openMembers() => _push(MembersScreen(family: f));
  void _openCalendar() => _push(CalendarScreen(family: f));
  void _openHealth() => _push(HealthHomeScreen(family: f));
  void _openPay() => _push(PayTrackerScreen(family: f));
  void _openSchool() => _push(SchoolScreen(family: f));
  void _openKids() => _push(KidsScreen(family: f));
  void _openItem(CalItem item) {
    final doc = item.document;
    _push(doc != null ? VaultDocumentScreen(family: f, docId: doc.id) : EventDetailScreen(family: f, item: item));
  }

  Future<void> _addEvent() async {
    final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => EventEditorScreen(family: f),
    ));
    if (saved == true && mounted) showMessage(context, 'Added to the family calendar.');
  }

  Future<void> _assign() async {
    final data = f.data;
    if (data == null) return;
    final others = data.members.where((m) => m.userId != f.userId).toList();
    if (others.isEmpty) {
      showMessage(context, 'Invite another adult first — then you can send them a pickup.');
      return;
    }
    final assignable = [...others, if (data.members.any((m) => m.userId == f.userId)) Member(userId: f.userId)];
    final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => AssignPickupScreen(api: f.api, family: f.family, members: assignable, labelFor: f.labelFor),
    ));
    if (saved == true && mounted) {
      showMessage(context, 'Pickup sent. Waiting for an answer.');
      await f.load();
    }
  }

  Future<void> _addFamily() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (routeContext) => StartFamilyScreen(
        api: f.api,
        canGoBack: true,
        onReady: (id) async {
          Navigator.of(routeContext).pop();
          await f.reloadFamilies(select: id);
        },
      ),
    ));
  }

  Future<void> _quickActions() async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Quick actions', style: Theme.of(sheet).textTheme.titleLarge),
            const SizedBox(height: 14),
            MenuGroup(children: [
              MenuRow(
                icon: Icons.medication_outlined,
                color: FamliqColors.danger,
                title: 'Add a medicine',
                subtitle: 'With daily times and who gives it',
                onTap: () => Navigator.of(sheet).pop('medicine'),
              ),
              if (f.kids.isNotEmpty)
                MenuRow(
                  icon: Icons.school_outlined,
                  color: FamliqColors.teal,
                  title: 'Add to School',
                  subtitle: 'Homework, an exam, a slip to sign',
                  onTap: () => Navigator.of(sheet).pop('school'),
                ),
              if (f.canSeePay)
                MenuRow(
                  icon: Icons.account_balance_wallet_outlined,
                  color: FamliqColors.success,
                  title: 'Add a payment',
                  subtitle: 'Bill, installment or one-time',
                  onTap: () => Navigator.of(sheet).pop('payment'),
                ),
              MenuRow(
                icon: Icons.event_available_outlined,
                color: FamliqColors.info,
                title: 'Add an event',
                subtitle: 'Practice, visit, appointment…',
                onTap: () => Navigator.of(sheet).pop('event'),
              ),
              if (f.isOwner) ...[
                MenuRow(
                  icon: Icons.directions_car_outlined,
                  title: 'Assign a school pickup',
                  subtitle: 'Send it to someone in ${f.family.name}',
                  onTap: () => Navigator.of(sheet).pop('assign'),
                ),
                MenuRow(
                  icon: Icons.person_add_alt_rounded,
                  color: FamliqColors.success,
                  title: 'Invite family',
                  subtitle: 'Partner, relatives, a helper',
                  onTap: () => Navigator.of(sheet).pop('invite'),
                ),
              ],
              MenuRow(
                icon: Icons.notifications_none_rounded,
                color: FamliqColors.warning,
                title: 'What needs me',
                subtitle: f.needsMeCount == 0 ? 'Nothing right now' : '${f.needsMeCount} waiting for you',
                onTap: () => Navigator.of(sheet).pop('notifications'),
              ),
              MenuRow(
                icon: Icons.add_home_outlined,
                color: FamliqColors.info,
                title: 'Create or join another family',
                onTap: () => Navigator.of(sheet).pop('family'),
              ),
            ]),
          ]),
        ),
      ),
    );
    if (!mounted) return;
    switch (action) {
      case 'medicine':
        await openMedicineEditor(context, f);
      case 'payment':
        await startAddPayment(context, f);
      case 'school':
        await startAddSchool(context, f);
      case 'event':
        await _addEvent();
      case 'assign':
        await _assign();
      case 'invite':
        await startInvite(context, f);
      case 'notifications':
        _openNotifications();
      case 'family':
        await _addFamily();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        extendBody: true,
        body: IndexedStack(index: _tab, children: [
          HomeTab(
            family: f,
            onOpenNotifications: _openNotifications,
            onOpenFamily: () => setState(() => _tab = 1),
            onAssign: _assign,
            onAddFamily: _addFamily,
            onOpenCalendar: _openCalendar,
            onOpenItem: _openItem,
            onOpenHealth: _openHealth,
            onOpenVault: () => setState(() => _tab = 2),
            onOpenPay: _openPay,
            onOpenSchool: _openSchool,
            onOpenKids: _openKids,
          ),
          FamilyTab(
            family: f,
            onOpenMembers: _openMembers,
            onOpenHome: () => setState(() => _tab = 0),
            onOpenCalendar: _openCalendar,
            onOpenHealth: _openHealth,
            onOpenPay: _openPay,
            onOpenSchool: _openSchool,
            onOpenKids: _openKids,
          ),
          VaultTab(family: f),
          MoreTab(family: f, theme: widget.theme, onOpenNotifications: _openNotifications),
        ]),
        bottomNavigationBar: FamliqNavBar(
          index: _tab,
          onTap: (i) => setState(() => _tab = i),
          onCentre: _quickActions,
        ),
      );
}

/// Floating tab bar with the raised centre button (HM6 safe-area spec).
class FamliqNavBar extends StatelessWidget {
  const FamliqNavBar({super.key, required this.index, required this.onTap, required this.onCentre});
  final int index;
  final ValueChanged<int> onTap;
  final VoidCallback onCentre;

  static const _items = [
    (Icons.home_outlined, Icons.home_rounded, 'Home'),
    (Icons.workspaces_outline, Icons.workspaces_rounded, 'Family'),
    (Icons.shield_outlined, Icons.shield_rounded, 'Vault'),
    (Icons.more_horiz_rounded, Icons.more_horiz_rounded, 'More'),
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    Widget item(int i) {
      final (icon, selectedIcon, label) = _items[i];
      final selected = i == index;
      return Expanded(
        child: Semantics(
          selected: selected,
          button: true,
          label: label,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => onTap(i),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(selected ? selectedIcon : icon, size: 26, color: selected ? scheme.primary : scheme.onSurfaceVariant),
              const SizedBox(height: 4),
              Text(label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
                  )),
            ]),
          ),
        ),
      );
    }

    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: SizedBox(
              height: 96,
              child: Stack(clipBehavior: Clip.none, alignment: Alignment.bottomCenter, children: [
                Container(
                  height: 76,
                  decoration: BoxDecoration(
                    color: scheme.surface,
                    borderRadius: BorderRadius.circular(30),
                    border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.8)),
                    boxShadow: dark
                        ? null
                        : const [BoxShadow(color: Color(0x1A1E1B4B), blurRadius: 24, offset: Offset(0, 8))],
                  ),
                  child: Row(children: [item(0), item(1), const SizedBox(width: 84), item(2), item(3)]),
                ),
                Positioned(
                  top: 0,
                  child: Tooltip(
                    message: 'Quick actions',
                    child: Material(
                      color: FamliqColors.accent,
                      shape: const CircleBorder(),
                      elevation: 6,
                      shadowColor: FamliqColors.accent.withValues(alpha: 0.5),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: onCentre,
                        child: const SizedBox(
                          width: 70,
                          height: 70,
                          child: Center(child: FamliqMark(size: 40, onAccent: true)),
                        ),
                      ),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
