import 'package:flutter/material.dart';

import '../state/family_controller.dart';
import '../theme.dart';

Color personColor(FamilyController f, String id) =>
    FamliqColors.people[(f.data?.colorIndex(id) ?? 0) % FamliqColors.people.length];

/// Chips for everyone in the family (adults, then children). Single choice unless [multi].
class PeopleChips extends StatelessWidget {
  const PeopleChips({
    super.key,
    required this.family,
    required this.selected,
    required this.onChanged,
    this.multi = false,
    this.adultsOnly = false,
    this.enabled = true,
    this.extra,
  });
  final FamilyController family;
  final Set<String> selected;
  final ValueChanged<Set<String>> onChanged;
  final bool multi;
  final bool adultsOnly;
  final bool enabled;

  /// Optional extra chip at the end (e.g. "Whole family" or "Nobody").
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final p in family.people.where((p) => !adultsOnly || !p.isChild))
        FilterChip(
          avatar: Icon(p.isChild ? Icons.child_care_rounded : Icons.person_rounded, size: 18, color: personColor(family, p.id)),
          label: Text(p.name),
          selected: selected.contains(p.id),
          showCheckmark: false,
          selectedColor: scheme.secondaryContainer,
          side: BorderSide(color: selected.contains(p.id) ? scheme.primary : scheme.outlineVariant),
          onSelected: !enabled
              ? null
              : (on) {
                  if (!multi) {
                    onChanged({p.id});
                    return;
                  }
                  final next = {...selected};
                  on ? next.add(p.id) : next.remove(p.id);
                  onChanged(next);
                },
        ),
      if (extra != null) extra!,
    ]);
  }
}

/// Round avatar for an adult or a child.
class PersonDot extends StatelessWidget {
  const PersonDot({super.key, required this.family, required this.id, this.size = 52});
  final FamilyController family;
  final String id;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = personColor(family, id);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color.withValues(alpha: 0.14), shape: BoxShape.circle),
      child: Icon(family.isChild(id) ? Icons.child_care_rounded : Icons.person_rounded, color: color, size: size * 0.56),
    );
  }
}
