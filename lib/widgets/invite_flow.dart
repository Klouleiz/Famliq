import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/format.dart';
import '../state/family_controller.dart';
import 'common.dart';

/// ON7 — invite an adult by email, then show the one-time code to share.
Future<void> startInvite(BuildContext context, FamilyController family) async {
  if (!family.isOwner) {
    showMessage(context, 'Only the family organizer can invite people.');
    return;
  }
  final email = await showDialog<String>(context: context, builder: (_) => const InviteDialog());
  if (email == null || !context.mounted) return;
  String? code;
  await guarded(context, setBusy: (_) {}, () async {
    code = await family.invite(email);
  });
  final created = code;
  if (created == null || !context.mounted) return;
  await showInviteCode(context, email: email, code: created);
}

Future<void> showInviteCode(BuildContext context, {required String email, required String code}) =>
    showDialog<void>(context: context, builder: (_) => CodeDialog(email: email, code: formatInviteCode(code)));

class InviteDialog extends StatefulWidget {
  const InviteDialog({super.key});

  @override
  State<InviteDialog> createState() => _InviteDialogState();
}

class _InviteDialogState extends State<InviteDialog> {
  final _email = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  void _submit() {
    final email = _email.text.trim();
    if (!looksLikeEmail(email)) {
      setState(() => _error = 'Enter a valid email address');
      return;
    }
    Navigator.of(context).pop(email);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Invite an adult'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('The code will only work for this email address, once, within 48 hours.'),
          const SizedBox(height: 16),
          TextField(
            controller: _email,
            autofocus: true,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(labelText: 'Their email', errorText: _error),
            onSubmitted: (_) => _submit(),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
          FilledButton(onPressed: _submit, child: const Text('Create code')),
        ],
      );
}

class CodeDialog extends StatelessWidget {
  const CodeDialog({super.key, required this.email, required this.code});
  final String email;
  final String code;

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Share this code'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Send it to $email yourself — by WhatsApp or text. They join with Join with code.'),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 16),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.secondaryContainer,
              borderRadius: BorderRadius.circular(16),
            ),
            child: SelectableText(code,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: 1.5)),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Done')),
          FilledButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: code));
              if (context.mounted) {
                Navigator.of(context).pop();
                showMessage(context, 'Code copied.');
              }
            },
            icon: const Icon(Icons.copy, size: 18),
            label: const Text('Copy code'),
          ),
        ],
      );
}
