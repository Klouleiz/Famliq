import 'package:flutter/material.dart';

import '../data/calendar.dart';
import '../data/models.dart';
import '../state/family_controller.dart';
import '../theme.dart';
import '../widgets/calendar_widgets.dart';
import '../widgets/common.dart';
import 'event_editor_screen.dart';

/// CA3 — Event detail (events and school pickups).
class EventDetailScreen extends StatefulWidget {
  const EventDetailScreen({super.key, required this.family, required this.item});
  final FamilyController family;
  final CalItem item;

  @override
  State<EventDetailScreen> createState() => _EventDetailScreenState();
}

class _EventDetailScreenState extends State<EventDetailScreen> {
  bool _busy = false;
  FamilyController get f => widget.family;

  /// The latest version of this item after edits or answers (falls back to what we were opened with).
  CalItem get item {
    final day = f.itemsOn(widget.item.start);
    for (final i in day) {
      if (i.key == widget.item.key) return i;
      if (widget.item.event != null && i.event?.id == widget.item.event!.id) return i;
    }
    return widget.item;
  }

  Future<void> _edit(FamilyEvent e) async {
    final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => EventEditorScreen(family: f, event: e),
    ));
    if (saved == true && mounted) {
      showMessage(context, 'Saved.');
      Navigator.of(context).pop();
    }
  }

  Future<void> _delete(FamilyEvent e) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text('Delete “${e.title}”?'),
        content: Text(e.weekly
            ? 'This removes every week of it from the family calendar.'
            : 'This removes it from the family calendar for everyone.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialog).pop(false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: FamliqColors.danger, foregroundColor: Colors.white),
            onPressed: () => Navigator.of(dialog).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    final navigator = Navigator.of(context);
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b), () => f.deleteEvent(e));
    if (ok) navigator.pop();
  }

  Future<void> _respond(Pickup p, bool accept) async {
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b), () => f.respond(p, accept: accept));
    if (ok && mounted) showMessage(context, accept ? 'Accepted.' : 'Declined — the organizer will see it.');
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: f,
        builder: (context, _) {
          final i = item;
          final e = i.event;
          final p = i.pickup;
          final scheme = Theme.of(context).colorScheme;
          final now = f.familyNow();
          final today = sameDate(i.start, now);
          final soon = today && !i.allDay ? startsIn(i.start, now) : null;
          final forNames = [for (final id in i.forIds) f.labelFor(id)];
          final overline = [
            if (forNames.isNotEmpty) forNames.join(', '),
            p != null ? 'School pickup' : i.category.label,
          ].join(' · ');
          final driver = driverLine(f, i);
          final mine = p != null && p.assigneeId == f.userId && p.status == PickupStatus.pending;
          return Scaffold(
            appBar: SubPageBar(
              title: '',
              action: e != null && f.canEdit(e)
                  ? RoundIconButton(icon: Icons.edit_outlined, tooltip: 'Edit', onPressed: _busy ? null : () => _edit(e))
                  : null,
            ),
            body: PageBody(children: [
              Row(children: [
                IconBadge(itemIcon(i), color: itemColor(i), size: 60),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(overline, style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
                    Text(i.title, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontSize: 26)),
                  ]),
                ),
              ]),
              const SizedBox(height: 18),
              SoftCard(
                padding: const EdgeInsets.all(18),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    '${today ? 'Today · ' : ''}${weekdayShort[i.start.weekday - 1]} ${i.start.day} ${monthNames[i.start.month - 1].substring(0, 3)}',
                    style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 4),
                  Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    if (i.allDay)
                      const Text('All day', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w700, letterSpacing: -1))
                    else ...[
                      Text(clock(i.start).split(' ').first,
                          style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w700, letterSpacing: -1.2)),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 7, left: 4),
                        child: Text(
                          p != null ? clock(i.start).split(' ').last : '– ${clock(i.end)}',
                          style: TextStyle(fontSize: 17, color: scheme.onSurfaceVariant),
                        ),
                      ),
                    ],
                    const Spacer(),
                    if (soon != null)
                      Padding(padding: const EdgeInsets.only(bottom: 8), child: StatusPill(soon, color: FamliqColors.warning)),
                  ]),
                ]),
              ),
              const SizedBox(height: 16),
              MenuGroup(children: [
                if (i.location != null && i.location!.isNotEmpty)
                  MenuRow(icon: Icons.place_outlined, color: FamliqColors.success, title: i.location!, subtitle: 'Where'),
                if (driver != null)
                  MenuRow(
                    icon: Icons.directions_car_outlined,
                    title: driver,
                    subtitle: p == null
                        ? 'Who drives'
                        : switch (p.status) {
                            PickupStatus.pending => 'Waiting for an answer',
                            PickupStatus.accepted => 'Accepted',
                            PickupStatus.declined => 'Declined',
                          },
                    trailing: PersonAvatar(
                      color: FamliqColors.people[(f.data?.colorIndex(i.driverId!) ?? 0) % FamliqColors.people.length],
                      size: 34,
                    ),
                  )
                else
                  const MenuRow(icon: Icons.directions_car_outlined, color: FamliqColors.muted, title: 'No driver set'),
                if (e != null && e.weekly)
                  MenuRow(
                    icon: Icons.repeat_rounded,
                    color: FamliqColors.teal,
                    title: 'Repeats',
                    subtitle: 'Every ${weekdayLong[e.start.weekday - 1]}',
                  ),
                if (e?.createdBy != null)
                  MenuRow(
                    icon: Icons.person_outline_rounded,
                    color: FamliqColors.muted,
                    title: 'Added by ${f.labelFor(e!.createdBy!) == 'You' ? 'you' : f.labelFor(e.createdBy!)}',
                  ),
              ]),
              if (e?.notes != null && e!.notes!.isNotEmpty) ...[
                const SizedBox(height: 16),
                SoftCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Notes', style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
                    const SizedBox(height: 6),
                    Text(e.notes!, style: const TextStyle(fontSize: 16, height: 1.45)),
                  ]),
                ),
              ],
              const SizedBox(height: 26),
              if (mine)
                Row(children: [
                  Expanded(child: OutlinedButton(onPressed: _busy ? null : () => _respond(p!, false), child: const Text('Decline'))),
                  const SizedBox(width: 10),
                  Expanded(child: FilledButton(onPressed: _busy ? null : () => _respond(p!, true), child: const Text('Accept'))),
                ])
              else
                Row(children: [
                  if (e != null && f.canEdit(e)) ...[
                    Expanded(
                      child: FilledButton.tonal(
                        style: FilledButton.styleFrom(minimumSize: const Size(64, 56)),
                        onPressed: _busy ? null : () => _delete(e),
                        child: const Text('Delete', style: TextStyle(color: FamliqColors.danger)),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(child: FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Done'))),
                ]),
            ]),
          );
        },
      );
}
