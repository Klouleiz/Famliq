import 'package:flutter/material.dart';

import '../data/calendar.dart';
import '../data/models.dart';
import '../state/family_controller.dart';
import '../theme.dart';
import 'common.dart';
import 'vault_widgets.dart';

IconData categoryIcon(EventCategory c) => switch (c) {
      EventCategory.family => Icons.favorite_border_rounded,
      EventCategory.school => Icons.school_outlined,
      EventCategory.sports => Icons.sports_soccer_outlined,
      EventCategory.health => Icons.medical_services_outlined,
      EventCategory.work => Icons.work_outline_rounded,
      EventCategory.other => Icons.event_outlined,
    };

Color categoryColor(EventCategory c) => switch (c) {
      EventCategory.family => FamliqColors.accent,
      EventCategory.school => FamliqColors.teal,
      EventCategory.sports => FamliqColors.warning,
      EventCategory.health => FamliqColors.danger,
      EventCategory.work => FamliqColors.info,
      EventCategory.other => FamliqColors.muted,
    };

IconData itemIcon(CalItem i) => i.document != null
    ? folderIcon(i.document!.folder)
    : (i.isPickup ? Icons.directions_car_outlined : categoryIcon(i.category));
Color itemColor(CalItem i) =>
    i.document != null ? FamliqColors.danger : (i.isPickup ? FamliqColors.teal : categoryColor(i.category));

/// "Maya drives", "You drive", "Maya picks up".
String? driverLine(FamilyController f, CalItem i) {
  final id = i.driverId;
  if (id == null) return null;
  final who = f.labelFor(id);
  if (i.isPickup) return who == 'You' ? 'You pick up' : '$who picks up';
  return who == 'You' ? 'You drive' : '$who drives';
}

String itemSubtitle(FamilyController f, CalItem i) => [
      if (i.document != null) 'Vault renewal${i.document!.belongsTo == null ? '' : ' · ${f.labelFor(i.document!.belongsTo!)}'}',
      if (i.location != null && i.location!.isNotEmpty) i.location!,
      if (driverLine(f, i) != null) driverLine(f, i)!,
      if (i.location == null && driverLine(f, i) == null && i.event?.weekly == true) 'Every ${weekdayLong[i.start.weekday - 1]}',
    ].join(' · ');

/// CA1 row: time on the left, the event card on the right.
class CalItemRow extends StatelessWidget {
  const CalItemRow({super.key, required this.family, required this.item, required this.onTap, this.clash = false});
  final FamilyController family;
  final CalItem item;
  final VoidCallback onTap;
  final bool clash;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final start = clock(item.start).split(' ');
    final pill = clash
        ? const StatusPill('Overlap', color: FamliqColors.danger)
        : item.pickup?.status == PickupStatus.pending
            ? const StatusPill('Waiting', color: FamliqColors.warning)
            : null;
    final sub = itemSubtitle(family, item);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: 58,
          child: Padding(
            padding: const EdgeInsets.only(top: 16),
            child: item.allDay
                ? Text('All day', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: scheme.onSurfaceVariant))
                : FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        Text(start.first, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                        if (clash) ...[
                          const SizedBox(width: 4),
                          Container(width: 7, height: 7,
                              decoration: const BoxDecoration(color: FamliqColors.danger, shape: BoxShape.circle)),
                        ],
                      ]),
                      Text(item.isPickup ? start.last : clock(item.end).split(' ').first,
                          style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
                    ]),
                  ),
          ),
        ),
        Expanded(
          child: SoftCard(
            onTap: onTap,
            padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
            child: Row(children: [
              IconBadge(itemIcon(item), color: itemColor(item), size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  if (sub.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
                  ],
                ]),
              ),
              if (pill != null) ...[const SizedBox(width: 6), pill],
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Up to three coloured dots under a day number.
class DayDots extends StatelessWidget {
  const DayDots({super.key, required this.items, this.onAccent = false});
  final List<CalItem> items;
  final bool onAccent;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 6,
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (final i in items.take(3))
            Container(
              width: 5,
              height: 5,
              margin: const EdgeInsets.symmetric(horizontal: 1.5),
              decoration: BoxDecoration(color: onAccent ? Colors.white : itemColor(i), shape: BoxShape.circle),
            ),
        ]),
      );
}
