import 'package:flutter/material.dart';

import '../data/famliq_api.dart';
import '../widgets/common.dart';

/// Asked once after sign-in: the name the family sees (ST7 can change it later).
class NameScreen extends StatefulWidget {
  const NameScreen({super.key, required this.api, required this.onDone});
  final FamliqApi api;
  final VoidCallback onDone;

  @override
  State<NameScreen> createState() => _NameScreenState();
}

class _NameScreenState extends State<NameScreen> {
  final _name = TextEditingController();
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
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b), () => widget.api.setName(name));
    if (ok && mounted) widget.onDone();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: PageBody(children: [
          const SizedBox(height: 56),
          const Center(child: FamliqMark(size: 72)),
          const SizedBox(height: 28),
          const ScreenTitle('What should your family call you?',
              subtitle: 'This is the name people in your family see on pickups and in the member list.'),
          TextField(
            controller: _name,
            autofocus: true,
            enabled: !_busy,
            maxLength: 40,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(labelText: 'Your name', errorText: _error, counterText: ''),
            onSubmitted: (_) => _save(),
          ),
          const SizedBox(height: 20),
          BusyButton(label: 'Continue', busy: _busy, onPressed: _save),
          const SizedBox(height: 8),
          TextButton(onPressed: _busy ? null : widget.api.signOut, child: const Text('Sign out')),
        ]),
      );
}
