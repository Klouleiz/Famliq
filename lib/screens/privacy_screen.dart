import 'package:flutter/material.dart';

import '../state/family_controller.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// ST9 — Privacy & security.
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key, required this.family});
  final FamilyController family;

  void _push(BuildContext context, Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  Future<void> _signOutEverywhere(BuildContext context) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Sign out on all devices?'),
        content: const Text('Every phone and browser signed in to this account is signed out, including this one.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialog).pop(false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.of(dialog).pop(true), child: const Text('Sign out everywhere')),
        ],
      ),
    );
    if (yes != true || !context.mounted) return;
    final ok = await guarded(context, setBusy: (_) {}, family.api.signOutEverywhere);
    if (ok && context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: const SubPageBar(title: 'Privacy & security'),
      body: PageBody(children: [
        SoftCard(
          padding: const EdgeInsets.all(18),
          child: Row(children: [
            const IconBadge(Icons.verified_user_outlined, color: FamliqColors.success, size: 52),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Your family’s data is private',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                const SizedBox(height: 3),
                Text('Only people in your family can see it. No ads, never sold.',
                    style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 18),
        MenuGroup(children: [
          MenuRow(
            icon: Icons.password_rounded,
            title: 'Change password',
            subtitle: family.email,
            onTap: () => _push(context, ChangePasswordScreen(family: family)),
          ),
          MenuRow(
            icon: Icons.devices_outlined,
            color: FamliqColors.success,
            title: 'Sign out on all devices',
            subtitle: 'If you lost a phone or shared a password',
            onTap: () => _signOutEverywhere(context),
          ),
          const MenuRow(
            icon: Icons.lock_outline_rounded,
            color: FamliqColors.muted,
            title: 'App lock',
            subtitle: 'Face ID or fingerprint',
            trailing: SoonPill(),
          ),
        ]),
        const SizedBox(height: 18),
        MenuGroup(children: [
          MenuRow(
            icon: Icons.delete_outline_rounded,
            color: FamliqColors.danger,
            title: 'Delete account',
            subtitle: 'Removes your account and the families you organize',
            onTap: () => _push(context, DeleteAccountScreen(family: family)),
          ),
        ]),
      ]),
    );
  }
}

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key, required this.family});
  final FamilyController family;

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _again = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _again.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    String? error;
    if (_current.text.isEmpty) {
      error = 'Enter your current password';
    } else if (_next.text.length < 8) {
      error = 'Use at least 8 characters for the new password';
    } else if (_next.text != _again.text) {
      error = 'The new passwords don’t match';
    }
    setState(() => _error = error);
    if (error != null) return;
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b),
        () => widget.family.api.changePassword(current: _current.text, next: _next.text));
    if (ok && mounted) {
      showMessage(context, 'Password changed.');
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const SubPageBar(title: 'Change password'),
        body: PageBody(children: [
          TextField(
            controller: _current,
            obscureText: true,
            autofillHints: const [AutofillHints.password],
            decoration: const InputDecoration(labelText: 'Current password'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _next,
            obscureText: true,
            autofillHints: const [AutofillHints.newPassword],
            decoration: const InputDecoration(labelText: 'New password', helperText: 'At least 8 characters'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _again,
            obscureText: true,
            decoration: InputDecoration(labelText: 'New password again', errorText: _error),
            onSubmitted: (_) => _save(),
          ),
          const SizedBox(height: 22),
          BusyButton(label: 'Change password', busy: _busy, onPressed: _save),
        ]),
      );
}

/// ST13 — Delete account, with a typed confirmation.
class DeleteAccountScreen extends StatefulWidget {
  const DeleteAccountScreen({super.key, required this.family});
  final FamilyController family;

  @override
  State<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends State<DeleteAccountScreen> {
  final _confirm = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    final navigator = Navigator.of(context);
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b), widget.family.deleteAccount);
    if (ok) navigator.popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.family;
    final scheme = Theme.of(context).colorScheme;
    final owned = f.families.where((x) => x.ownerId == f.userId).map((x) => x.name).toList();
    final ready = _confirm.text.trim().toUpperCase() == 'DELETE';
    Widget point(IconData icon, String text) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 20, color: FamliqColors.danger),
            const SizedBox(width: 12),
            Expanded(child: Text(text, style: const TextStyle(fontSize: 15, height: 1.35))),
          ]),
        );
    return Scaffold(
      appBar: const SubPageBar(title: 'Delete account'),
      body: PageBody(children: [
        const Center(child: IconBadge(Icons.delete_outline_rounded, color: FamliqColors.danger, size: 72)),
        const SizedBox(height: 18),
        Text('This can’t be undone', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 18),
        SoftCard(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 6),
          child: Column(children: [
            point(Icons.person_off_outlined, 'Your sign-in (${f.email}) and your name are removed.'),
            if (owned.isNotEmpty)
              point(Icons.home_outlined,
                  'You organize ${owned.join(', ')}. ${owned.length == 1 ? 'It is' : 'They are'} deleted for everyone, with all pickups and invitations.'),
            point(Icons.directions_car_outlined, 'Pickups assigned to you in other families are removed.'),
            point(Icons.folder_off_outlined, 'Vault documents you added are deleted, files included.'),
          ]),
        ),
        const SizedBox(height: 22),
        Text('Type DELETE to confirm', style: TextStyle(fontSize: 15, color: scheme.onSurfaceVariant)),
        const SizedBox(height: 8),
        TextField(
          controller: _confirm,
          enabled: !_busy,
          textCapitalization: TextCapitalization.characters,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 22),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: FamliqColors.danger, foregroundColor: Colors.white),
          onPressed: ready && !_busy ? _delete : null,
          child: _busy
              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
              : const Text('Delete my account'),
        ),
      ]),
    );
  }
}
