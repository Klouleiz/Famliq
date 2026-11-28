import 'package:flutter/material.dart';

import '../data/calendar.dart';
import '../data/models.dart';
import '../state/family_controller.dart';
import '../theme.dart';
import 'common.dart';

IconData folderIcon(VaultFolder f) => switch (f) {
      VaultFolder.ids => Icons.verified_user_outlined,
      VaultFolder.medical => Icons.favorite_border_rounded,
      VaultFolder.school => Icons.school_outlined,
      VaultFolder.home => Icons.home_outlined,
      VaultFolder.bills => Icons.receipt_long_outlined,
      VaultFolder.warranties => Icons.check_rounded,
    };

Color folderColor(VaultFolder f) => switch (f) {
      VaultFolder.ids => FamliqColors.accent,
      VaultFolder.medical => FamliqColors.danger,
      VaultFolder.school => FamliqColors.teal,
      VaultFolder.home => FamliqColors.success,
      VaultFolder.bills => FamliqColors.warning,
      VaultFolder.warranties => FamliqColors.info,
    };

/// '23 Dec 2026'
String shortDate(DateTime d) => '${d.day} ${monthNames[d.month - 1].substring(0, 3)} ${d.year}';

/// '30 days', 'Tomorrow', 'Today', 'Expired' — with a colour by urgency.
(String, Color)? expiryBadge(int? daysLeft) {
  if (daysLeft == null) return null;
  if (daysLeft < 0) return ('Expired', FamliqColors.danger);
  if (daysLeft == 0) return ('Today', FamliqColors.danger);
  if (daysLeft == 1) return ('Tomorrow', FamliqColors.danger);
  if (daysLeft <= 30) return ('$daysLeft days', FamliqColors.danger);
  if (daysLeft <= 60) return ('$daysLeft days', FamliqColors.warning);
  if (daysLeft <= 120) return ('${(daysLeft / 30).round()} months', FamliqColors.muted);
  return null;
}

/// Document icon with a small person badge (who it belongs to), as in VA1/VA2.
class DocIcon extends StatelessWidget {
  const DocIcon({super.key, required this.doc, required this.family, this.size = 48});
  final VaultDoc doc;
  final FamilyController family;
  final double size;

  @override
  Widget build(BuildContext context) {
    final owner = doc.belongsTo;
    final color = owner == null
        ? null
        : FamliqColors.people[(family.data?.colorIndex(owner) ?? 0) % FamliqColors.people.length];
    return SizedBox(
      width: size + 4,
      height: size + 4,
      child: Stack(children: [
        IconBadge(doc.isPdf && doc.folder == VaultFolder.bills ? Icons.picture_as_pdf_outlined : folderIcon(doc.folder),
            color: folderColor(doc.folder), size: size),
        if (color != null)
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.person_rounded, size: 15, color: color),
            ),
          ),
      ]),
    );
  }
}

/// One document in a list: icon, name, who/expiry, and an urgency pill.
class VaultDocRow extends StatelessWidget {
  const VaultDocRow({super.key, required this.doc, required this.family, required this.onTap, this.showOwner = true});
  final VaultDoc doc;
  final FamilyController family;
  final VoidCallback onTap;
  final bool showOwner;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final left = doc.daysLeft(family.familyToday());
    final badge = expiryBadge(left);
    final parts = [
      if (showOwner && doc.belongsTo != null) family.labelFor(doc.belongsTo!),
      if (doc.expiresOn != null)
        left != null && left >= 0 && left <= 60 ? 'Expires in $left ${left == 1 ? 'day' : 'days'}' : 'Exp. ${shortDate(doc.expiresOn!)}',
      if (doc.expiresOn == null) doc.isPdf ? 'PDF' : (doc.isImage ? 'Photo' : 'No file'),
      if (doc.private) 'Only you',
    ];
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 14, 12),
        child: Row(children: [
          DocIcon(doc: doc, family: family),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(doc.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(parts.join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
            ]),
          ),
          if (badge != null) ...[const SizedBox(width: 8), StatusPill(badge.$1, color: badge.$2)]
          else Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
        ]),
      ),
    );
  }
}

/// A card of document rows with inset dividers.
class DocList extends StatelessWidget {
  const DocList({super.key, required this.docs, required this.family, required this.onOpen, this.showOwner = true});
  final List<VaultDoc> docs;
  final FamilyController family;
  final void Function(VaultDoc) onOpen;
  final bool showOwner;

  @override
  Widget build(BuildContext context) => SoftCard(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(children: [
          for (var i = 0; i < docs.length; i++) ...[
            if (i > 0) const Divider(indent: 84, endIndent: 18),
            VaultDocRow(doc: docs[i], family: family, showOwner: showOwner, onTap: () => onOpen(docs[i])),
          ],
        ]),
      );
}
