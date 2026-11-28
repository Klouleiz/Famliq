import 'package:flutter/material.dart';

import '../data/format.dart';
import '../data/models.dart';
import '../theme.dart';
import 'common.dart';

class PickupCard extends StatelessWidget {
  const PickupCard({super.key, required this.pickup, required this.assignee, this.actions});
  final Pickup pickup;
  final String assignee;
  final Widget? actions;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (pickup.status) {
      PickupStatus.accepted => ('Accepted', FamliqColors.success),
      PickupStatus.declined => ('Declined', FamliqColors.danger),
      PickupStatus.pending => ('Waiting', FamliqColors.warning),
    };
    return SoftCard(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const IconBadge(Icons.directions_car_outlined, size: 48),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(pickup.title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 2),
              Text('${friendlyDue(pickup.localDue)} · $assignee',
                  style: TextStyle(fontSize: 14, color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ]),
          ),
          StatusPill(label, color: color),
        ]),
        if (actions != null) ...[const SizedBox(height: 14), actions!],
      ]),
    );
  }
}

class EmptyCard extends StatelessWidget {
  const EmptyCard({super.key, required this.icon, required this.message});
  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) => SoftCard(
        padding: const EdgeInsets.all(18),
        child: Row(children: [
          IconBadge(icon, color: FamliqColors.muted, size: 48),
          const SizedBox(width: 14),
          Expanded(child: Text(message, style: const TextStyle(fontSize: 15))),
        ]),
      );
}
