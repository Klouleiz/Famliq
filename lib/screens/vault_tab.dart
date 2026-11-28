import 'package:flutter/material.dart';

import '../data/models.dart';
import '../state/family_controller.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/vault_widgets.dart';
import 'vault_add.dart';
import 'vault_document_screen.dart';
import 'vault_folder_screen.dart';
import 'vault_renewals_screen.dart';
import 'vault_search_screen.dart';

/// VA1 — Vault home · VA10 — empty state.
class VaultTab extends StatelessWidget {
  const VaultTab({super.key, required this.family});
  final FamilyController family;

  void _push(BuildContext context, Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: family,
        builder: (context, _) {
          final data = family.data;
          final scheme = Theme.of(context).colorScheme;
          return RefreshIndicator(
            onRefresh: family.load,
            child: PageBody(
              padding: const EdgeInsets.fromLTRB(22, 8, 22, tabBarClearance),
              children: [
                PageTitle(
                  'Vault',
                  action: Row(mainAxisSize: MainAxisSize.min, children: [
                    RoundIconButton(
                      icon: Icons.lock_outline_rounded,
                      tooltip: 'App lock',
                      onPressed: () => showMessage(context, 'Face ID / fingerprint lock is coming soon.'),
                    ),
                    const SizedBox(width: 10),
                    RoundIconButton(
                      icon: Icons.add_rounded,
                      tooltip: 'Add a document',
                      onPressed: () => startAddDocument(context, family),
                    ),
                  ]),
                ),
                if (data == null)
                  const Padding(padding: EdgeInsets.only(top: 100), child: Center(child: CircularProgressIndicator()))
                else if (data.vault.isEmpty)
                  ..._empty(context)
                else ...[
                  SoftCard(
                    onTap: () => _push(context, VaultSearchScreen(family: family)),
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                    child: Row(children: [
                      Icon(Icons.search_rounded, color: scheme.onSurfaceVariant),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text('Search documents, e.g. “passport”',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 16, color: scheme.onSurfaceVariant)),
                      ),
                    ]),
                  ),
                  GroupHeading('Expiring soon',
                      trailing: TextButton(
                        onPressed: () => _push(context, VaultRenewalsScreen(family: family)),
                        child: const Text('See all'),
                      )),
                  _expiring(context),
                  const GroupHeading('Folders'),
                  _folders(context, data),
                ],
              ],
            ),
          );
        },
      );

  Widget _expiring(BuildContext context) {
    final soon = family.expiringWithin(60);
    if (soon.isEmpty) {
      return const SoftCard(
        padding: EdgeInsets.all(18),
        child: Row(children: [
          IconBadge(Icons.event_available_outlined, color: FamliqColors.success, size: 44),
          SizedBox(width: 14),
          Expanded(child: Text('Nothing expires in the next 60 days.', style: TextStyle(fontSize: 15))),
        ]),
      );
    }
    return DocList(
      docs: soon.take(3).toList(),
      family: family,
      onOpen: (d) => _push(context, VaultDocumentScreen(family: family, docId: d.id)),
    );
  }

  Widget _folders(BuildContext context, FamilySnapshot data) => LayoutBuilder(builder: (context, box) {
        final width = (box.maxWidth - 14) / 2;
        final scheme = Theme.of(context).colorScheme;
        return Wrap(spacing: 14, runSpacing: 14, children: [
          for (final folder in VaultFolder.values)
            SizedBox(
              width: width,
              child: SoftCard(
                onTap: () => _push(context, VaultFolderScreen(family: family, folder: folder)),
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  IconBadge(folderIcon(folder), color: folderColor(folder), size: 44),
                  const SizedBox(height: 16),
                  Text(folder.label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Builder(builder: (_) {
                    final n = data.vault.where((d) => d.folder == folder).length;
                    return Text('$n ${n == 1 ? 'file' : 'files'}',
                        style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant));
                  }),
                ]),
              ),
            ),
        ]);
      });

  List<Widget> _empty(BuildContext context) => [
        const SizedBox(height: 60),
        const Center(child: IconBadge(Icons.folder_special_outlined, color: FamliqColors.muted, size: 104)),
        const SizedBox(height: 28),
        Text('Your family’s documents, safe',
            textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 12),
        Text(
          'IDs, passports, medical and school papers — visible only to the people you choose in your family, '
          'with a reminder before anything expires.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 16, height: 1.4, color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 26),
        FilledButton.icon(
          onPressed: () => startAddDocument(context, family),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Add first document'),
        ),
      ];
}
