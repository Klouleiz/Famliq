import 'package:flutter/material.dart';

import '../data/models.dart';
import '../state/family_controller.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/vault_widgets.dart';
import 'vault_add.dart';
import 'vault_document_screen.dart';

/// VA2 — Folder: documents grouped by who they belong to, with a person filter.
class VaultFolderScreen extends StatefulWidget {
  const VaultFolderScreen({super.key, required this.family, required this.folder});
  final FamilyController family;
  final VaultFolder folder;

  @override
  State<VaultFolderScreen> createState() => _VaultFolderScreenState();
}

class _VaultFolderScreenState extends State<VaultFolderScreen> {
  /// null = everyone; '' = whole-family documents; otherwise a member id.
  String? _person;
  FamilyController get f => widget.family;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: SubPageBar(
          title: widget.folder.label,
          action: RoundIconButton(
            icon: Icons.add_rounded,
            tooltip: 'Add to ${widget.folder.label}',
            onPressed: () => startAddDocument(context, f, folder: widget.folder),
          ),
        ),
        body: ListenableBuilder(
          listenable: f,
          builder: (context, _) {
            final scheme = Theme.of(context).colorScheme;
            final docs = f.vault.where((d) => d.folder == widget.folder).toList()
              ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
            final members = f.data?.members ?? const <Member>[];
            final owners = <String?>[
              for (final m in members)
                if (docs.any((d) => d.belongsTo == m.userId)) m.userId,
              if (docs.any((d) => d.belongsTo == null)) null,
            ];
            final shown = owners.where((o) => _person == null || (o ?? '') == _person).toList();
            return PageBody(children: [
              if (owners.length > 1)
                SizedBox(
                  height: 44,
                  child: ListView(scrollDirection: Axis.horizontal, children: [
                    _chip('Everyone', null, null),
                    for (final o in owners)
                      _chip(o == null ? 'Whole family' : (o == f.userId ? 'Me' : f.nameFor(o)), o ?? '',
                          o == null ? null : FamliqColors.people[(f.data?.colorIndex(o) ?? 0) % FamliqColors.people.length]),
                  ]),
                ),
              if (docs.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 80),
                  child: Column(children: [
                    IconBadge(folderIcon(widget.folder), color: folderColor(widget.folder), size: 80),
                    const SizedBox(height: 16),
                    Text('Nothing in ${widget.folder.label} yet', style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 6),
                    Text('Tap + to add a photo or a PDF.', style: TextStyle(color: scheme.onSurfaceVariant)),
                  ]),
                )
              else
                for (final o in shown) ...[
                  GroupHeading(o == null ? 'Whole family' : (o == f.userId ? 'You' : f.nameFor(o))),
                  DocList(
                    docs: docs.where((d) => d.belongsTo == o).toList(),
                    family: f,
                    showOwner: false,
                    onOpen: (d) => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => VaultDocumentScreen(family: f, docId: d.id),
                    )),
                  ),
                ],
            ]);
          },
        ),
      );

  Widget _chip(String label, String? value, Color? color) {
    final scheme = Theme.of(context).colorScheme;
    final selected = _person == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        avatar: color == null ? null : Icon(Icons.person_rounded, size: 18, color: color),
        label: Text(label),
        selected: selected,
        showCheckmark: false,
        selectedColor: scheme.secondaryContainer,
        side: BorderSide(color: selected ? scheme.primary : scheme.outlineVariant),
        onSelected: (_) => setState(() => _person = value),
      ),
    );
  }
}
