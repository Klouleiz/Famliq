import 'package:flutter/material.dart';

import '../state/family_controller.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/vault_widgets.dart';
import 'vault_document_screen.dart';

/// VA7 — Renewals: what expires soon, this year, and later.
class VaultRenewalsScreen extends StatefulWidget {
  const VaultRenewalsScreen({super.key, required this.family});
  final FamilyController family;

  @override
  State<VaultRenewalsScreen> createState() => _VaultRenewalsScreenState();
}

class _VaultRenewalsScreenState extends State<VaultRenewalsScreen> {
  int _tab = 0;
  FamilyController get f => widget.family;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const SubPageBar(title: 'Renewals'),
        body: ListenableBuilder(
          listenable: f,
          builder: (context, _) {
            final scheme = Theme.of(context).colorScheme;
            final today = f.familyToday();
            final all = f.vault.where((d) => d.expiresOn != null).toList()
              ..sort((a, b) => a.expiresOn!.compareTo(b.expiresOn!));
            final docs = all.where((d) {
              final left = d.daysLeft(today)!;
              return switch (_tab) { 0 => left <= 60, 1 => left > 60 && left <= 365, _ => left > 365 };
            }).toList();
            return PageBody(children: [
              SoftCard(
                padding: const EdgeInsets.all(5),
                child: Row(children: [
                  for (final (i, label) in const [(0, 'Soon'), (1, 'This year'), (2, 'Later')])
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _tab = i),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          decoration: BoxDecoration(
                            color: _tab == i ? FamliqColors.accent : Colors.transparent,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Text(label,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: _tab == i ? Colors.white : scheme.onSurfaceVariant,
                              )),
                        ),
                      ),
                    ),
                ]),
              ),
              const SizedBox(height: 16),
              if (docs.isEmpty)
                SoftCard(
                  padding: const EdgeInsets.all(18),
                  child: Row(children: [
                    const IconBadge(Icons.event_available_outlined, color: FamliqColors.success, size: 44),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        switch (_tab) {
                          0 => 'Nothing expires in the next 60 days.',
                          1 => 'Nothing else expires this year.',
                          _ => 'No later expiry dates yet.',
                        },
                        style: const TextStyle(fontSize: 15),
                      ),
                    ),
                  ]),
                )
              else
                DocList(
                  docs: docs,
                  family: f,
                  onOpen: (d) => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => VaultDocumentScreen(family: f, docId: d.id),
                  )),
                ),
              const SizedBox(height: 16),
              SoftCard(
                color: scheme.secondaryContainer,
                padding: const EdgeInsets.all(16),
                child: Row(children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: const BoxDecoration(color: FamliqColors.accent, shape: BoxShape.circle),
                    child: const Center(child: FamliqMark(size: 24, onAccent: true)),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text('Renewals also show on the family calendar on the day they expire.',
                        style: TextStyle(fontSize: 15, height: 1.35)),
                  ),
                ]),
              ),
            ]);
          },
        ),
      );
}
