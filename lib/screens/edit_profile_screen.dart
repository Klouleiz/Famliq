import 'package:flutter/material.dart';

import '../state/family_controller.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// ST7 — Edit profile: the name your family sees. Email and role are shown, not edited here.
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key, required this.family});
  final FamilyController family;

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final _name = TextEditingController(text: widget.family.myName ?? '');
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty || name.length > 40) {
      setState(() => _error = 'Enter a name between 1 and 40 characters');
      return;
    }
    setState(() => _error = null);
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b), () => widget.family.setName(name));
    if (ok && mounted) {
      showMessage(context, 'Saved. Your family will see “$name”.');
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.family;
    final scheme = Theme.of(context).colorScheme;
    final colorIndex = f.data?.colorIndex(f.userId) ?? 0;
    return Scaffold(
      appBar: SubPageBar(
        title: 'Edit profile',
        action: _busy
            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.2))
            : null,
      ),
      body: PageBody(children: [
        const SizedBox(height: 8),
        Center(child: PersonAvatar(color: FamliqColors.people[colorIndex % FamliqColors.people.length], size: 112)),
        const SizedBox(height: 24),
        if (!f.namesSupported)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text('Names need the latest Famliq server update. You can still use everything else.',
                textAlign: TextAlign.center, style: TextStyle(color: scheme.onSurfaceVariant)),
          ),
        _label(context, 'Name'),
        TextField(
          controller: _name,
          enabled: f.namesSupported && !_busy,
          textCapitalization: TextCapitalization.words,
          maxLength: 40,
          decoration: InputDecoration(hintText: 'What your family calls you', errorText: _error, counterText: ''),
          onSubmitted: (_) => _save(),
        ),
        const SizedBox(height: 14),
        _label(context, 'Email'),
        TextFormField(initialValue: f.email, enabled: false),
        const SizedBox(height: 22),
        MenuGroup(children: [
          MenuRow(icon: Icons.group_outlined, title: 'Role', value: f.roleLabel),
          MenuRow(icon: Icons.home_outlined, color: FamliqColors.success, title: 'Family', value: f.family.name),
        ]),
        const SizedBox(height: 26),
        BusyButton(label: 'Save', busy: _busy, onPressed: f.namesSupported ? _save : null),
      ]),
    );
  }

  Widget _label(BuildContext context, String text) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
        child: Text(text, style: TextStyle(fontSize: 15, color: Theme.of(context).colorScheme.onSurfaceVariant)),
      );
}
