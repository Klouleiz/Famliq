import 'package:flutter/material.dart';

import '../data/famliq_api.dart';
import '../data/format.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Timezones offered when creating a family. The server validates the name.
const familyTimezones = <String>[
  'Asia/Dubai', 'Asia/Riyadh', 'Asia/Qatar', 'Asia/Kuwait', 'Asia/Bahrain', 'Asia/Muscat',
  'Asia/Karachi', 'Asia/Kolkata', 'Asia/Manila', 'Africa/Cairo', 'Europe/London', 'Europe/Berlin',
  'America/New_York', 'America/Los_Angeles', 'Australia/Sydney',
];

/// ON5 — Create your family, and ON10 — Join with a code.
class StartFamilyScreen extends StatefulWidget {
  const StartFamilyScreen({super.key, required this.api, required this.onReady, this.canGoBack = false});
  final FamliqApi api;
  final void Function(String familyId) onReady;
  final bool canGoBack;

  @override
  State<StartFamilyScreen> createState() => _StartFamilyScreenState();
}

class _StartFamilyScreenState extends State<StartFamilyScreen> {
  final _name = TextEditingController();
  final _code = TextEditingController();
  String _timezone = 'Asia/Dubai';
  bool _joining = false;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final name = _name.text.trim();
    if (name.isEmpty || name.length > 80) {
      showMessage(context, 'Give your family a name (up to 80 characters).');
      return;
    }
    String? id;
    await guarded(context, setBusy: (b) => setState(() => _busy = b), () async {
      id = await widget.api.createFamily(name, _timezone);
    });
    final created = id;
    if (created != null) widget.onReady(created);
  }

  Future<void> _join() async {
    if (!looksLikeInviteCode(_code.text)) {
      showMessage(context, 'Enter the 16-character code, e.g. ABCD-1234-EF56-7890.');
      return;
    }
    String? id;
    await guarded(context, setBusy: (b) => setState(() => _busy = b), () async {
      id = await widget.api.joinWithCode(_code.text);
    });
    final joined = id;
    if (joined != null) widget.onReady(joined);
  }

  @override
  Widget build(BuildContext context) {
    final email = widget.api.user?.email ?? '';
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: widget.canGoBack,
        actions: [
          if (!widget.canGoBack)
            TextButton(onPressed: _busy ? null : widget.api.signOut, child: const Text('Sign out')),
        ],
      ),
      body: PageBody(children: [
        ScreenTitle(_joining ? 'Join your family' : 'Create your family',
            subtitle: _joining
                ? 'Enter the code your family owner shared. It only works for $email.'
                : 'You’ll be the owner. Only people you invite can see it.'),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('Create'), icon: Icon(Icons.add_home_outlined)),
            ButtonSegment(value: true, label: Text('Join with code'), icon: Icon(Icons.key_outlined)),
          ],
          selected: {_joining},
          onSelectionChanged: _busy ? null : (s) => setState(() => _joining = s.first),
        ),
        const SizedBox(height: 22),
        if (_joining) ...[
          TextField(
            controller: _code,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(labelText: 'Invitation code', hintText: 'ABCD-1234-EF56-7890'),
            style: const TextStyle(fontSize: 18, letterSpacing: 1.5, fontWeight: FontWeight.w600),
            onSubmitted: (_) => _join(),
          ),
          const SizedBox(height: 20),
          BusyButton(label: 'Join family', busy: _busy, onPressed: _join),
          const SizedBox(height: 14),
          const _Note('Codes expire 48 hours after they’re created and can be used once.'),
        ] else ...[
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Family name', hintText: 'The Rahmans'),
            maxLength: 80,
          ),
          const SizedBox(height: 4),
          InputDecorator(
            decoration: const InputDecoration(labelText: 'Family timezone'),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _timezone,
                isDense: true,
                isExpanded: true,
                items: [for (final zone in familyTimezones) DropdownMenuItem(value: zone, child: Text(zone))],
                onChanged: _busy ? null : (zone) => setState(() => _timezone = zone ?? _timezone),
              ),
            ),
          ),
          const SizedBox(height: 20),
          BusyButton(label: 'Create family', busy: _busy, onPressed: _create),
          const SizedBox(height: 14),
          const _Note('Pickup times are shown in the family timezone for everyone.'),
        ],
      ]),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Icon(Icons.info_outline, size: 18, color: FamliqColors.muted),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurfaceVariant))),
      ]);
}
