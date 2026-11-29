import 'package:flutter/material.dart';

import '../data/format.dart';
import '../data/models.dart';
import '../data/pay.dart';
import '../state/family_controller.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'kids/kids_review.dart';
import 'pay/pay_widgets.dart';
import 'school/school_widgets.dart';

enum _Filter { all, needsYou, family }

class _Item {
  const _Item({
    required this.needsYou,
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    this.when,
    this.pickup,
    this.payment,
    this.school,
    this.open,
  });
  final bool needsYou;
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final DateTime? when;

  /// Set when the item can be answered right here.
  final Pickup? pickup;

  /// A payment that is late or due soon (opens it).
  final PayDue? payment;

  /// Homework, an exam or a note from school (opens it).
  final Object? school;

  /// Anything else that opens a screen (Kids reviews and requests).
  final void Function(BuildContext context)? open;
}

/// ST1 — Notifications: what needs you, and what changed in the family.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key, required this.family});
  final FamilyController family;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  _Filter _filter = _Filter.all;
  bool _busy = false;
  FamilyController get f => widget.family;

  Future<void> _respond(Pickup pickup, bool accept) async {
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b),
        () => f.respond(pickup, accept: accept));
    if (ok && mounted) showMessage(context, accept ? 'Accepted.' : 'Declined — the organizer will see it.');
  }

  List<_Item> _items(FamilySnapshot data) {
    final organizer = f.nameFor(f.family.ownerId);
    final items = <_Item>[];
    for (final p in data.pickups) {
      final due = friendlyDue(p.localDue);
      final mine = p.assigneeId == f.userId;
      if (mine && p.status == PickupStatus.pending) {
        items.add(_Item(
          needsYou: true,
          icon: Icons.directions_car_outlined,
          color: FamliqColors.danger,
          title: '${p.title} for you',
          subtitle: f.isOwner ? due : '$due · from $organizer',
          when: p.createdAt,
          pickup: p,
        ));
      } else if (p.status != PickupStatus.pending) {
        final accepted = p.status == PickupStatus.accepted;
        final who = mine ? 'You' : f.labelFor(p.assigneeId);
        items.add(_Item(
          needsYou: false,
          icon: accepted ? Icons.check_rounded : Icons.close_rounded,
          color: accepted ? FamliqColors.success : FamliqColors.danger,
          title: '$who ${accepted ? 'accepted' : 'declined'} ${p.title.toLowerCase()}',
          subtitle: due,
          when: p.respondedAt ?? p.createdAt,
        ));
      } else if (f.isOwner) {
        items.add(_Item(
          needsYou: false,
          icon: Icons.hourglass_empty_rounded,
          color: FamliqColors.warning,
          title: 'Waiting for ${f.labelFor(p.assigneeId)}',
          subtitle: '${p.title} · $due',
          when: p.createdAt,
        ));
      }
    }
    final today = f.familyToday();
    for (final d in f.paymentsForMe()) {
      final late = d.state(today) == PayState.late;
      items.add(_Item(
        needsYou: true,
        icon: late ? Icons.bolt_rounded : Icons.account_balance_wallet_outlined,
        color: late ? FamliqColors.danger : FamliqColors.warning,
        title: late ? '${d.item.title} is ${dueLabel(d, today)}' : '${d.item.title} is due ${shortDay(d.dueOn)}',
        subtitle: '${d.item.amountChanges ? '≈ ' : ''}${money(d.amount)} ${f.currency} · tap to mark it paid',
        payment: d,
      ));
    }
    for (final a in f.schoolAlerts()) {
      items.add(_Item(
        needsYou: true,
        icon: Icons.school_outlined,
        color: a.urgent ? FamliqColors.danger : FamliqColors.teal,
        title: a.title,
        subtitle: a.subtitle,
        school: a.target,
      ));
    }
    for (final r in f.kidsData.toReview()) {
      final m = f.kidsData.mission(r.missionId);
      items.add(_Item(
        needsYou: true,
        icon: Icons.photo_camera_outlined,
        color: FamliqColors.accent,
        title: '${f.kid(r.childId)?.name ?? 'A child'} sent a photo',
        subtitle: '${m?.title ?? 'Mission'} · tap to review',
        when: r.doneAt,
        open: (context) => Navigator.of(context).push(MaterialPageRoute<bool>(builder: (_) => ReviewScreen(family: f, runId: r.id))),
      ));
    }
    for (final q in f.kidsData.pending()) {
      items.add(_Item(
        needsYou: true,
        icon: Icons.card_giftcard_rounded,
        color: FamliqColors.warning,
        title: '${f.kid(q.childId)?.name ?? 'A child'} asked for ${f.kidsData.reward(q.rewardId)?.title ?? 'a reward'}',
        subtitle: '${q.cost} points · tap to answer',
        when: q.createdAt,
        open: (context) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => RewardsScreen(family: f))),
      ));
    }
    for (final m in data.members) {
      if (m.userId == f.userId || m.userId == f.family.ownerId || m.joinedAt == null) continue;
      items.add(_Item(
        needsYou: false,
        icon: Icons.person_add_alt_rounded,
        color: FamliqColors.accent,
        title: '${f.nameFor(m.userId)} joined the family',
        subtitle: f.family.name,
        when: m.joinedAt,
      ));
    }
    items.sort((a, b) {
      if (a.needsYou != b.needsYou) return a.needsYou ? -1 : 1;
      final x = a.when, y = b.when;
      if (x == null || y == null) return x == null ? 1 : -1;
      return y.compareTo(x);
    });
    return switch (_filter) {
      _Filter.all => items,
      _Filter.needsYou => items.where((i) => i.needsYou).toList(),
      _Filter.family => items.where((i) => !i.needsYou).toList(),
    };
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const SubPageBar(title: 'Notifications'),
        body: ListenableBuilder(
          listenable: f,
          builder: (context, _) {
            final data = f.data;
            if (data == null) return const Center(child: CircularProgressIndicator());
            final now = DateTime.now();
            final items = _items(data);
            final today = items.where((i) => i.needsYou || (i.when != null && sameDay(i.when!, now))).toList();
            final earlier = items.where((i) => !today.contains(i)).toList();
            return RefreshIndicator(
              onRefresh: f.load,
              child: PageBody(children: [
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final (filter, label) in const [
                    (_Filter.all, 'All'),
                    (_Filter.needsYou, 'Needs you'),
                    (_Filter.family, 'Family'),
                  ])
                    ChoiceChip(
                      label: Text(label),
                      selected: _filter == filter,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _filter = filter),
                    ),
                ]),
                if (items.isEmpty)
                  _empty(context)
                else ...[
                  if (today.isNotEmpty) ...[const GroupHeading('Today'), _card(context, today, now)],
                  if (earlier.isNotEmpty) ...[const GroupHeading('Earlier'), _card(context, earlier, now)],
                ],
              ]),
            );
          },
        ),
      );

  Widget _empty(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 80),
        child: Column(children: [
          const IconBadge(Icons.notifications_none_rounded, size: 72),
          const SizedBox(height: 16),
          Text('You’re all caught up', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          Text('New pickups, payments due and family updates show up here.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ]),
      );

  Widget _card(BuildContext context, List<_Item> items, DateTime now) {
    final scheme = Theme.of(context).colorScheme;
    final small = FilledButton.styleFrom(
      minimumSize: const Size(0, 38),
      padding: const EdgeInsets.symmetric(horizontal: 18),
      textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(fontSize: 14, fontWeight: FontWeight.w600),
    );
    return SoftCard(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const Divider(indent: 80, endIndent: 18),
          InkWell(
            onTap: items[i].payment != null
                ? () => openPayDue(context, f, items[i].payment!)
                : items[i].school != null
                    ? () => openSchoolTarget(context, f, items[i].school!)
                    : items[i].open != null
                        ? () => items[i].open!(context)
                        : null,
            borderRadius: BorderRadius.circular(24),
            child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              IconBadge(items[i].icon, color: items[i].color, size: 48),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(items[i].title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(items[i].subtitle, style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
                  if (items[i].pickup != null) ...[
                    const SizedBox(height: 12),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      FilledButton(
                        style: small,
                        onPressed: _busy ? null : () => _respond(items[i].pickup!, true),
                        child: const Text('Accept'),
                      ),
                      FilledButton.tonal(
                        style: small,
                        onPressed: _busy ? null : () => _respond(items[i].pickup!, false),
                        child: const Text('Decline'),
                      ),
                    ]),
                  ],
                ]),
              ),
              const SizedBox(width: 8),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(items[i].when == null ? '' : shortAgo(items[i].when!, now),
                    style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
                if (items[i].needsYou) ...[
                  const SizedBox(height: 8),
                  Container(width: 9, height: 9,
                      decoration: const BoxDecoration(color: FamliqColors.accent, shape: BoxShape.circle)),
                ],
              ]),
            ]),
          ),
          ),
        ],
      ]),
    );
  }
}
