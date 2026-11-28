import 'package:flutter/material.dart';

import '../theme.dart';
import '../widgets/common.dart';

/// VA1 — Vault. Not built yet: shows what's coming so the tab isn't a dead end.
class VaultTab extends StatelessWidget {
  const VaultTab({super.key});

  static const _folders = [
    (Icons.verified_user_outlined, FamliqColors.accent, 'IDs & passports'),
    (Icons.favorite_border_rounded, FamliqColors.danger, 'Medical'),
    (Icons.school_outlined, FamliqColors.teal, 'School'),
    (Icons.home_outlined, FamliqColors.success, 'Home & car'),
    (Icons.receipt_long_outlined, FamliqColors.warning, 'Bills & receipts'),
    (Icons.check_rounded, FamliqColors.info, 'Warranties'),
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PageBody(
      padding: const EdgeInsets.fromLTRB(22, 8, 22, tabBarClearance),
      children: [
        const PageTitle('Vault'),
        SoftCard(
          color: scheme.secondaryContainer,
          padding: const EdgeInsets.all(18),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const IconBadge(Icons.lock_outline_rounded, size: 48),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Coming soon', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(
                  'One private place for the family’s IDs, passports, medical records and warranties — '
                  'with a reminder before anything expires.',
                  style: TextStyle(fontSize: 15, height: 1.35, color: scheme.onSurfaceVariant),
                ),
              ]),
            ),
          ]),
        ),
        const GroupHeading('Folders'),
        LayoutBuilder(builder: (context, box) {
          final width = (box.maxWidth - 12) / 2;
          return Wrap(spacing: 12, runSpacing: 12, children: [
            for (final (icon, color, name) in _folders)
              SizedBox(
                width: width,
                child: Opacity(
                  opacity: 0.75,
                  child: SoftCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      IconBadge(icon, color: color, size: 44),
                      const SizedBox(height: 14),
                      Text(name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 2),
                      Text('Soon', style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
                    ]),
                  ),
                ),
              ),
          ]);
        }),
      ],
    );
  }
}
