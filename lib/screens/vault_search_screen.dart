import 'package:flutter/material.dart';

import '../data/models.dart';
import '../state/family_controller.dart';
import '../widgets/common.dart';
import '../widgets/vault_widgets.dart';
import 'vault_document_screen.dart';

/// VA13 — Search by name, person, folder, number or notes.
class VaultSearchScreen extends StatefulWidget {
  const VaultSearchScreen({super.key, required this.family});
  final FamilyController family;

  @override
  State<VaultSearchScreen> createState() => _VaultSearchScreenState();
}

class _VaultSearchScreenState extends State<VaultSearchScreen> {
  final _query = TextEditingController();
  FamilyController get f => widget.family;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  bool _matches(VaultDoc d, String q) {
    String norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[\s\-–—]'), '');
    final needle = norm(q);
    final hay = [
      d.title,
      d.folder.label,
      if (d.belongsTo != null) f.nameFor(d.belongsTo!),
      d.notes ?? '',
      d.docNumber ?? '',
      d.originalName ?? '',
    ].map(norm);
    return hay.any((h) => h.contains(needle));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: f,
          builder: (context, _) {
            final q = _query.text.trim();
            final results = q.isEmpty ? const <VaultDoc>[] : f.vault.where((d) => _matches(d, q)).toList();
            return PageBody(children: [
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: _query,
                    autofocus: true,
                    textInputAction: TextInputAction.search,
                    decoration: const InputDecoration(hintText: 'passport, Maya, 784…', prefixIcon: Icon(Icons.search_rounded)),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
              ]),
              const SizedBox(height: 14),
              if (q.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
                  child: Text('${results.length} ${results.length == 1 ? 'document' : 'documents'}',
                      style: TextStyle(color: scheme.onSurfaceVariant)),
                ),
              if (results.isNotEmpty)
                DocList(
                  docs: results,
                  family: f,
                  onOpen: (d) => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => VaultDocumentScreen(family: f, docId: d.id),
                  )),
                ),
              if (q.isEmpty)
                Text('Search by name, person, folder, number or notes.',
                    textAlign: TextAlign.center, style: TextStyle(color: scheme.onSurfaceVariant)),
            ]);
          },
        ),
      ),
    );
  }
}
