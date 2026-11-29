import 'package:flutter/material.dart';

import '../data/format.dart';
import '../data/models.dart';
import '../state/family_controller.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/invite_flow.dart';

/// FA1 — Family: everyone at a glance, then the things you do together.
class FamilyTab extends StatelessWidget {
  const FamilyTab({
    super.key,
    required this.family,
    required this.onOpenMembers,
    required this.onOpenHome,
    required this.onOpenCalendar,
    required this.onOpenHealth,
    required this.onOpenPay,
    required this.onOpenSchool,
    this.onOpenKids,
  });
  final FamilyController family;
  final VoidCallback onOpenMembers;
  final VoidCallback onOpenHome;
  final VoidCallback onOpenCalendar;
  final VoidCallback onOpenHealth;
  final VoidCallback onOpenPay;
  final VoidCallback onOpenSchool;
  final VoidCallback? onOpenKids;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: family,
        builder: (context, _) {
          final data = family.data;
          final now = DateTime.now();
          final pending = data?.invites.where((i) => i.stateAt(now) == InviteState.pending).toList() ?? const <Invite>[];
          return RefreshIndicator(
            onRefresh: family.load,
            child: PageBody(
              padding: const EdgeInsets.fromLTRB(22, 8, 22, tabBarClearance),
              children: [
                PageTitle('Family',
                    action: family.isOwner
                        ? RoundIconButton(
                            icon: Icons.add_rounded,
                            tooltip: 'Invite family',
                            onPressed: () => startInvite(context, family),
                          )
                        : null),
                if (data == null)
                  const Padding(padding: EdgeInsets.only(top: 100), child: Center(child: CircularProgressIndicator()))
                else ...[
                  _grid(context, data, pending),
                  const GroupHeading('Together'),
                  MenuGroup(children: [
                    MenuRow(
                      icon: Icons.directions_car_outlined,
                      title: 'School pickups',
                      subtitle: _pickupSummary(data),
                      onTap: onOpenHome,
                    ),
                    MenuRow(
                      icon: Icons.monitor_heart_outlined,
                      color: FamliqColors.danger,
                      title: 'Health',
                      subtitle: 'Medicines, visits, vaccinations',
                      onTap: onOpenHealth,
                    ),
                    if (family.kids.isNotEmpty)
                      MenuRow(
                        icon: Icons.school_outlined,
                        color: FamliqColors.teal,
                        title: 'School',
                        subtitle: _schoolSummary(),
                        onTap: onOpenSchool,
                      ),
                    if (family.kids.isNotEmpty && onOpenKids != null)
                      MenuRow(
                        icon: Icons.emoji_events_outlined,
                        color: FamliqColors.warning,
                        title: 'Kids & missions',
                        subtitle: _kidsSummary(),
                        onTap: onOpenKids,
                      ),
                    if (family.canSeePay)
                      MenuRow(
                        icon: Icons.account_balance_wallet_outlined,
                        color: FamliqColors.success,
                        title: 'Pay tracker',
                        subtitle: _paySummary(),
                        onTap: onOpenPay,
                      ),
                    MenuRow(
                      icon: Icons.calendar_month_outlined,
                      color: FamliqColors.info,
                      title: 'Family calendar',
                      subtitle: _weekSummary(),
                      onTap: onOpenCalendar,
                    ),
                    MenuRow(
                      icon: Icons.group_outlined,
                      color: FamliqColors.success,
                      title: family.isOwner ? 'Invite relatives' : 'Family members',
                      subtitle: family.isOwner ? 'Partner, grandparents, a helper' : '${data.members.length} people',
                      onTap: family.isOwner ? () => startInvite(context, family) : onOpenMembers,
                    ),
                  ]),
                ],
              ],
            ),
          );
        },
      );

  String _kidsSummary() {
    final waiting = family.kidsWaiting;
    if (waiting > 0) return '$waiting ${waiting == 1 ? 'thing needs' : 'things need'} you';
    return family.kidsData.missions.isEmpty ? 'Missions, stars and rewards' : 'Missions, rewards, quiet time';
  }

  String _schoolSummary() {
    final alerts = family.schoolAlerts().length;
    if (alerts > 0) return '$alerts ${alerts == 1 ? 'thing needs' : 'things need'} you';
    return family.hasSchool ? 'Homework, exams and notes' : 'Homework, exams, slips to sign';
  }

  String _paySummary() {
    if (family.payItems.isEmpty) return 'Bills, rent and installments';
    final late = family.paySummaryNow().late.length;
    if (late > 0) return '$late ${late == 1 ? 'payment' : 'payments'} late';
    return '${family.payItems.length} tracked';
  }

  String _weekSummary() {
    final now = family.familyNow();
    final start = DateTime.utc(now.year, now.month, now.day);
    final count = family.itemsBetween(start, start.add(const Duration(days: 7))).length;
    return count == 0 ? 'Nothing planned this week' : '$count ${count == 1 ? 'plan' : 'plans'} in the next 7 days';
  }

  String _pickupSummary(FamilySnapshot data) {
    final open = data.pickups.where((p) => p.status == PickupStatus.pending).length;
    if (data.pickups.isEmpty) return 'None planned yet';
    if (open == 0) return '${data.pickups.length} planned · all answered';
    return '${data.pickups.length} planned · $open waiting';
  }

  Widget _grid(BuildContext context, FamilySnapshot data, List<Invite> pending) {
    final cards = <Widget>[
      for (var i = 0; i < data.members.length; i++) _memberCard(context, data, data.members[i], i),
      for (final c in data.children) _childCard(data, c),
      for (final invite in pending)
        _MemberCard(
          color: FamliqColors.muted,
          name: invite.email.split('@').first,
          role: 'Invited',
          chip: 'Expires ${friendlyExpiry(invite.expiresAt!).split(',').first}',
          chipColor: FamliqColors.muted,
          dot: null,
          onTap: onOpenMembers,
        ),
    ];
    return LayoutBuilder(builder: (context, box) {
      final width = (box.maxWidth - 14) / 2;
      return Wrap(spacing: 14, runSpacing: 14, children: [
        for (final card in cards) SizedBox(width: width, child: card),
      ]);
    });
  }

  Widget _childCard(FamilySnapshot data, FamilyChild c) {
    final now = family.familyNow();
    final start = DateTime.utc(now.year, now.month, now.day);
    final upcoming = family
        .itemsBetween(start, start.add(const Duration(days: 7)))
        .where((i) => i.forIds.contains(c.id) && !i.end.isBefore(now))
        .toList();
    final next = upcoming.isEmpty ? null : upcoming.first;
    final age = family.ageOf(c.id);
    final color = FamliqColors.people[data.colorIndex(c.id) % FamliqColors.people.length];
    return _MemberCard(
      color: color,
      name: c.name,
      role: age == null ? 'Child' : 'Child · $age',
      chip: next == null ? 'No plans this week' : next.title,
      chipColor: next == null ? FamliqColors.success : FamliqColors.info,
      dot: next == null ? FamliqColors.success : FamliqColors.info,
      onTap: onOpenMembers,
      child: true,
    );
  }

  Widget _memberCard(BuildContext context, FamilySnapshot data, Member m, int i) {
    final theirs = data.pickups.where((p) => p.assigneeId == m.userId && p.status != PickupStatus.declined).toList();
    final waiting = theirs.any((p) => p.status == PickupStatus.pending);
    final me = m.userId == family.userId;
    return _MemberCard(
      color: FamliqColors.people[i % FamliqColors.people.length],
      name: me ? (family.namesSupported && (family.myName ?? '').isNotEmpty ? family.myName! : 'You') : family.nameFor(m.userId),
      role: m.userId == family.family.ownerId ? 'Organizer' : 'Member',
      chip: theirs.isEmpty ? 'Free' : 'Pickup ${friendlyDue(theirs.first.localDue).split(' · ').first.split(' ').first}',
      chipColor: theirs.isEmpty ? FamliqColors.success : (waiting ? FamliqColors.warning : FamliqColors.info),
      dot: theirs.isEmpty ? FamliqColors.success : (waiting ? FamliqColors.warning : FamliqColors.info),
      onTap: onOpenMembers,
    );
  }
}

class _MemberCard extends StatelessWidget {
  const _MemberCard({
    required this.color,
    required this.name,
    required this.role,
    required this.chip,
    required this.chipColor,
    required this.dot,
    required this.onTap,
    this.child = false,
  });
  final bool child;
  final Color color;
  final String name;
  final String role;
  final String chip;
  final Color chipColor;
  final Color? dot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SoftCard(
        onTap: onTap,
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            child
                ? Container(
                    width: 58,
                    height: 58,
                    decoration: BoxDecoration(color: color.withValues(alpha: 0.14), shape: BoxShape.circle),
                    child: Icon(Icons.child_care_rounded, color: color, size: 32),
                  )
                : PersonAvatar(color: color, size: 58),
            const Spacer(),
            if (dot != null)
              Container(width: 12, height: 12, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
          ]),
          const SizedBox(height: 14),
          Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          Text(role, style: TextStyle(fontSize: 15, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(color: chipColor.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(14)),
            child: Text(chip, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: chipColor)),
          ),
        ]),
      );
}
