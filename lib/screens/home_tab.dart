import 'package:flutter/material.dart';

import '../data/calendar.dart';
import '../data/famliq_api.dart';
import '../data/format.dart';
import '../data/models.dart';
import '../state/family_controller.dart';
import '../theme.dart';
import '../widgets/calendar_widgets.dart';
import '../widgets/common.dart';
import '../widgets/pickup_card.dart';
import 'pay/pay_widgets.dart';
import 'kids/kids_parent.dart';
import 'school/school_screen.dart';

/// HM1 — Home: greeting, what needs you, the family at a glance, and school pickups.
class HomeTab extends StatefulWidget {
  const HomeTab({
    super.key,
    required this.family,
    required this.onOpenNotifications,
    required this.onOpenFamily,
    required this.onAssign,
    required this.onAddFamily,
    required this.onOpenCalendar,
    required this.onOpenItem,
    required this.onOpenHealth,
    required this.onOpenVault,
    required this.onOpenPay,
    required this.onOpenSchool,
    this.onOpenKids,
  });
  final FamilyController family;
  final VoidCallback onOpenNotifications;
  final VoidCallback onOpenFamily;
  final VoidCallback onAssign;
  final VoidCallback onAddFamily;
  final VoidCallback onOpenCalendar;
  final void Function(CalItem item) onOpenItem;
  final VoidCallback onOpenHealth;
  final VoidCallback onOpenVault;
  final VoidCallback onOpenPay;
  final VoidCallback onOpenSchool;
  final VoidCallback? onOpenKids;

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  bool _busy = false;

  FamilyController get f => widget.family;

  Future<void> _respond(Pickup pickup, bool accept) async {
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b),
        () => f.respond(pickup, accept: accept));
    if (ok && mounted) {
      showMessage(context, accept ? 'Accepted — the family can see you’ve got it.' : 'Declined — the organizer will see it.');
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: f,
        builder: (context, _) {
          final data = f.data;
          return RefreshIndicator(
            onRefresh: f.load,
            child: PageBody(
              padding: const EdgeInsets.fromLTRB(22, 8, 22, tabBarClearance),
              children: [
                _topBar(context),
                const SizedBox(height: 18),
                if (data == null && f.error != null)
                  _loadError(context)
                else if (data == null)
                  const Padding(padding: EdgeInsets.only(top: 120), child: Center(child: CircularProgressIndicator()))
                else
                  ..._content(context, data),
              ],
            ),
          );
        },
      );

  Widget _topBar(BuildContext context) => Row(children: [
        const FamliqMark(size: 30),
        const SizedBox(width: 8),
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: PopupMenuButton<String>(
              tooltip: 'Switch family',
              onSelected: (v) => v == '+' ? widget.onAddFamily() : f.select(v),
              itemBuilder: (_) => [
                for (final family in f.families)
                  CheckedPopupMenuItem(value: family.id, checked: family.id == f.family.id, child: Text(family.name)),
                const PopupMenuDivider(),
                const PopupMenuItem(value: '+', child: Text('Create or join another family')),
              ],
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Flexible(
                  child: Text(f.family.name,
                      overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleMedium),
                ),
                const Icon(Icons.expand_more_rounded),
              ]),
            ),
          ),
        ),
        RoundIconButton(
          icon: Icons.notifications_none_rounded,
          tooltip: 'Notifications',
          badge: f.needsMeCount,
          onPressed: widget.onOpenNotifications,
        ),
      ]);

  String _when(CalItem item) {
    final now = f.familyNow();
    final day = sameDate(item.start, now)
        ? 'Today'
        : sameDate(item.start, now.add(const Duration(days: 1)))
            ? 'Tomorrow'
            : '${weekdayShort[item.start.weekday - 1]} ${item.start.day}';
    return item.allDay ? '$day · all day' : '$day · ${clock(item.start)}';
  }

  Widget _loadError(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 60),
        child: Column(children: [
          const IconBadge(Icons.cloud_off_outlined, color: FamliqColors.muted, size: 64),
          const SizedBox(height: 16),
          Text('Couldn’t load your family', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(friendlyError(f.error!), textAlign: TextAlign.center),
          const SizedBox(height: 18),
          OutlinedButton(onPressed: f.load, child: const Text('Try again')),
        ]),
      );

  List<Widget> _content(BuildContext context, FamilySnapshot data) {
    final scheme = Theme.of(context).colorScheme;
    final mine = f.needsMe;
    final today = f.itemsOn(f.familyNow());
    final coming = f.upcoming();
    return [
      Row(children: [
        PersonAvatar(color: FamliqColors.people[data.colorIndex(f.userId) % FamliqColors.people.length], size: 46),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(greeting(DateTime.now()), style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
            Text(f.namesSupported && (f.myName ?? '').isNotEmpty ? f.myName! : f.family.name,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
          ]),
        ),
      ]),
      const SizedBox(height: 16),
      Text.rich(
        TextSpan(children: [
          TextSpan(
            text: mine.isEmpty ? 'You’re all caught up' : '${mine.length} ${mine.length == 1 ? 'thing needs' : 'things need'} you',
            style: TextStyle(color: scheme.primary),
          ),
          TextSpan(text: mine.isEmpty ? '.' : ' — answer below.', style: TextStyle(color: scheme.onSurfaceVariant)),
        ]),
        style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontSize: 30, height: 1.15),
      ),
      const SizedBox(height: 18),
      Row(children: [
        Expanded(child: _StatTile(
          icon: Icons.directions_car_outlined,
          color: FamliqColors.danger,
          value: '${mine.length}',
          unit: mine.length == 1 ? 'pickup' : 'pickups',
          caption: 'To answer',
        )),
        const SizedBox(width: 10),
        Expanded(child: _StatTile(
          icon: Icons.calendar_month_outlined,
          color: FamliqColors.warning,
          value: '${today.length}',
          unit: today.length == 1 ? 'plan' : 'plans',
          caption: 'Today',
          onTap: widget.onOpenCalendar,
        )),
        const SizedBox(width: 10),
        Expanded(child: _StatTile(
          icon: Icons.workspaces_outline,
          color: FamliqColors.info,
          value: '${data.members.length}',
          unit: data.members.length == 1 ? 'person' : 'people',
          caption: 'Family',
        )),
      ]),
      const SizedBox(height: 12),
      Row(children: [
        _Section(icon: Icons.calendar_month_outlined, color: FamliqColors.info, label: 'Calendar', onTap: widget.onOpenCalendar),
        const SizedBox(width: 10),
        _Section(icon: Icons.monitor_heart_outlined, color: FamliqColors.danger, label: 'Health', onTap: widget.onOpenHealth),
        const SizedBox(width: 10),
        _Section(icon: Icons.shield_outlined, color: FamliqColors.accent, label: 'Vault', onTap: widget.onOpenVault),
        const SizedBox(width: 10),
        _Section(
          icon: Icons.account_balance_wallet_outlined,
          color: FamliqColors.success,
          label: 'Pay',
          onTap: widget.onOpenPay,
        ),
      ]),
      if (f.canSeePay && f.payItems.isNotEmpty) ...[
        const SizedBox(height: 12),
        PayHomeCard(family: f, onTap: widget.onOpenPay),
      ],
      if (f.kids.isNotEmpty && f.hasSchool) ...[
        const SizedBox(height: 12),
        SchoolHomeCard(family: f, onTap: widget.onOpenSchool),
      ],
      if (f.kids.isNotEmpty && f.kidsData.missions.isNotEmpty && widget.onOpenKids != null) ...[
        const SizedBox(height: 12),
        KidsHomeCard(family: f, onTap: widget.onOpenKids!),
      ],
      GroupHeading('Family', trailing: TextButton(onPressed: widget.onOpenFamily, child: const Text('See all'))),
      SizedBox(
        height: 64,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: data.members.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (context, i) {
            final m = data.members[i];
            final theirs = data.pickups.where((p) => p.assigneeId == m.userId && p.status != PickupStatus.declined);
            return SoftCard(
              onTap: widget.onOpenFamily,
              padding: const EdgeInsets.fromLTRB(10, 8, 16, 8),
              child: Row(children: [
                PersonAvatar(color: FamliqColors.people[i % FamliqColors.people.length], size: 40),
                const SizedBox(width: 10),
                Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(m.userId == f.userId ? 'You' : f.nameFor(m.userId),
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  Text(theirs.isEmpty ? 'No pickups' : 'Pickup ${friendlyDue(theirs.first.localDue).split(' · ').last}',
                      style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
                ]),
              ]),
            );
          },
        ),
      ),
      if (mine.isNotEmpty) ...[
        const GroupHeading('Needs your answer'),
        for (final pickup in mine) ...[
          PickupCard(
            pickup: pickup,
            assignee: 'You',
            actions: Row(children: [
              Expanded(child: OutlinedButton(onPressed: _busy ? null : () => _respond(pickup, false), child: const Text('Decline'))),
              const SizedBox(width: 10),
              Expanded(child: FilledButton(onPressed: _busy ? null : () => _respond(pickup, true), child: const Text('Accept'))),
            ]),
          ),
          const SizedBox(height: 10),
        ],
      ],
      GroupHeading('Coming up', trailing: TextButton(onPressed: widget.onOpenCalendar, child: const Text('Calendar'))),
      if (coming.isEmpty)
        SoftCard(
          onTap: widget.onOpenCalendar,
          padding: const EdgeInsets.all(18),
          child: const Row(children: [
            IconBadge(Icons.calendar_month_outlined, color: FamliqColors.info, size: 48),
            SizedBox(width: 14),
            Expanded(child: Text('Nothing in the next two weeks. Add practices, visits and school runs.',
                style: TextStyle(fontSize: 15))),
          ]),
        )
      else
        MenuGroup(children: [
          for (final item in coming)
            MenuRow(
              icon: itemIcon(item),
              color: itemColor(item),
              title: item.title,
              subtitle: [
                _when(item),
                if (driverLine(f, item) != null) driverLine(f, item)!,
              ].join(' · '),
              onTap: () => widget.onOpenItem(item),
            ),
        ]),
      GroupHeading('School pickups',
          trailing: f.isOwner
              ? TextButton.icon(
                  onPressed: widget.onAssign,
                  icon: const Icon(Icons.add_rounded, size: 20),
                  label: const Text('Assign'))
              : null),
      if (data.pickups.isEmpty)
        EmptyCard(
          icon: Icons.directions_car_outlined,
          message: f.isOwner
              ? (data.members.length < 2
                  ? 'Invite another adult, then assign their first pickup.'
                  : 'No pickups yet. Tap Assign to send one.')
              : 'No pickups yet. When the organizer assigns you one, it shows here.',
        )
      else
        for (final pickup in data.pickups) ...[
          PickupCard(pickup: pickup, assignee: f.labelFor(pickup.assigneeId)),
          const SizedBox(height: 10),
        ],
    ];
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.color,
    required this.value,
    required this.unit,
    required this.caption,
    this.onTap,
  });
  final IconData icon;
  final Color color;
  final String value;
  final String unit;
  final String caption;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SoftCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        IconBadge(icon, color: color, size: 36),
        const SizedBox(height: 12),
        Text.rich(
          TextSpan(children: [
            TextSpan(text: value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
            if (unit.isNotEmpty)
              TextSpan(text: ' $unit', style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
          ]),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 2),
        Text(caption, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
      ]),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.icon, required this.color, required this.label, required this.onTap});
  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
        child: SoftCard(
          onTap: onTap,
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
          child: Column(children: [
            IconBadge(icon, color: color, size: 40),
            const SizedBox(height: 6),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          ]),
        ),
      );
}
