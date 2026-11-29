import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/famliq_api.dart';
import '../../state/family_controller.dart';
import '../../state/kid_session.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import 'hugi.dart';
import 'kid_app.dart';
import 'kid_widgets.dart';
import 'kids_forms.dart' show KidPhoneScreen;

/// Welcome → "This is my child's phone": sign in without an email, then enter a parent's code.
Future<void> startKidPhone(BuildContext context, FamliqApi api) async {
  final go = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: const Text('Set up a child’s phone'),
      content: const Text(
          'Your child gets the simple kids app here — missions, stars and rewards. No payments, no Vault.\n\n'
          'You’ll need a code from a parent’s Famliq: Kids → your child → Kid’s phone.'),
      actions: [
        TextButton(onPressed: () => Navigator.of(dialog).pop(false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.of(dialog).pop(true), child: const Text('I have a code')),
      ],
    ),
  );
  if (go != true || !context.mounted) return;
  try {
    await api.signInKidDevice();
  } catch (error) {
    if (context.mounted) showMessage(context, friendlyError(error));
  }
}

/// A kid device (signed in without an email): link it, then the kids app.
class KidDeviceGate extends StatefulWidget {
  const KidDeviceGate({super.key, required this.api});
  final FamliqApi api;

  @override
  State<KidDeviceGate> createState() => _KidDeviceGateState();
}

class _KidDeviceGateState extends State<KidDeviceGate> {
  KidSession? _session;
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _session?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final p = await widget.api.kidProfile();
      if (!mounted) return;
      final old = _session;
      if (p == null) {
        _session = null;
      } else {
        final s = KidSession.device(widget.api, KidProfile.fromJson(p));
        await s.refresh();
        _session = s;
      }
      old?.dispose();
      setState(() => _loading = false);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error;
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final s = _session;
    if (_error != null && s == null) {
      return Scaffold(
        body: PageBody(children: [
          const SizedBox(height: 80),
          const Center(child: Hugi(size: 110, mood: HugiMood.unsure)),
          const SizedBox(height: 16),
          const Text('Couldn’t reach Famliq', textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text(friendlyError(_error!), textAlign: TextAlign.center),
          const SizedBox(height: 20),
          FilledButton(onPressed: _load, child: const Text('Try again')),
        ]),
      );
    }
    if (s == null) return KidLinkScreen(api: widget.api, onLinked: _load);
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) => s.unlinked
          ? KidLinkScreen(api: widget.api, onLinked: _load, removed: true)
          : KidApp(session: s, onGrownUp: (ctx) => _grownUp(ctx, s)),
    );
  }

  Future<void> _grownUp(BuildContext context, KidSession s) async {
    if (!await parentGate(context) || !context.mounted) return;
    final unlink = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('For grown-ups'),
        content: Text('This phone is linked to ${s.name} in ${s.profile.familyName}.\n\n'
            'To stop it, remove it from a parent’s Famliq (Kids → ${s.name} → Kid’s phone), or unlink it here. '
            'You’ll need a new code to link it again.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialog).pop(false), child: const Text('Close')),
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(true),
            style: TextButton.styleFrom(foregroundColor: FamliqColors.danger),
            child: const Text('Unlink this phone'),
          ),
        ],
      ),
    );
    if (unlink == true) await widget.api.signOut();
  }
}

/// A grown-up check before settings on a kid device: a times-table question.
Future<bool> parentGate(BuildContext context) async {
  final r = math.Random();
  final a = 6 + r.nextInt(4), b = 6 + r.nextInt(4);
  final answer = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: const Text('Ask a grown-up'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('What is $a × $b?'),
        const SizedBox(height: 10),
        TextField(
          controller: answer,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onSubmitted: (v) => Navigator.of(dialog).pop(v.trim() == '${a * b}'),
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.of(dialog).pop(false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.of(dialog).pop(answer.text.trim() == '${a * b}'), child: const Text('OK')),
      ],
    ),
  );
  answer.dispose();
  if (ok == false && context.mounted) showMessage(context, 'That’s not it — ask a grown-up.');
  return ok == true;
}

/// ON16 on a kid device — type the code from a parent's phone.
class KidLinkScreen extends StatefulWidget {
  const KidLinkScreen({super.key, required this.api, required this.onLinked, this.removed = false});
  final FamliqApi api;
  final Future<void> Function() onLinked;
  final bool removed;

  @override
  State<KidLinkScreen> createState() => _KidLinkScreenState();
}

class _KidLinkScreenState extends State<KidLinkScreen> {
  final _code = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _link() async {
    final code = _code.text.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
    if (code.length != 8) {
      showMessage(context, 'The code has 8 letters and numbers.');
      return;
    }
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b), () async {
      await widget.api.claimKidDevice(code, 'Kid’s phone');
      await widget.onLinked();
    });
    if (!ok) return;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: PageBody(children: [
          const SizedBox(height: 16),
          const Row(children: [FamliqMark(size: 34), SizedBox(width: 8), Text('famliq', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700))]),
          const SizedBox(height: 30),
          const Center(child: Hugi(size: 130)),
          const SizedBox(height: 18),
          Text(widget.removed ? 'This phone was unlinked' : 'Link this phone',
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
          const SizedBox(height: 8),
          Text(
            widget.removed
                ? 'A parent removed it from the family. Ask them for a new code to link it again.'
                : 'Ask Mum or Dad to open Famliq on their phone: Kids → your name → Kid’s phone. Then type the code here.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 15.5, height: 1.4, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _code,
            textAlign: TextAlign.center,
            textCapitalization: TextCapitalization.characters,
            maxLength: 9,
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: 4),
            decoration: const InputDecoration(hintText: 'ABCD-1234', counterText: ''),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9-]'))],
            onSubmitted: (_) => _link(),
          ),
          const SizedBox(height: 18),
          KidButton(label: 'Link this phone', busy: _busy, onPressed: _link),
          const SizedBox(height: 10),
          TextButton(onPressed: _busy ? null : widget.api.signOut, child: const Text('I’m a parent')),
        ]),
      ),
    );
  }
}

// ── Kids mode on a parent's phone ─────────────────────────────────────────

/// Opens Kids mode for a child on this phone (asks who, and sets a PIN the first time).
Future<void> openKidsMode(BuildContext context, FamilyController f, {String? childId}) async {
  if (f.kids.isEmpty) {
    showMessage(context, 'Add your children in Family members first.');
    return;
  }
  var child = childId;
  if (child == null) {
    child = f.kids.length == 1
        ? f.kids.first.id
        : await Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => WhoIsUsingScreen(family: f)));
    if (child == null || !context.mounted) return;
  }
  if (!await KidsModeStore.hasPin(f.userId)) {
    if (!context.mounted) return;
    final set = await Navigator.of(context).push<bool>(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => PinScreen(userId: f.userId, setting: true, childName: f.kid(child!)?.name ?? 'your child'),
    ));
    if (set != true || !context.mounted) return;
  }
  await f.enterKidsMode(child);
}

/// Leaving Kids mode needs the parent's PIN.
Future<void> leaveKidsMode(BuildContext context, FamilyController f) async {
  final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => PinScreen(userId: f.userId, setting: false),
  ));
  if (ok == true) await f.exitKidsMode();
}

/// Kids mode on the parent's phone: the kids app with the parent's sign-in.
class KidsModeView extends StatefulWidget {
  const KidsModeView({super.key, required this.family, required this.childId});
  final FamilyController family;
  final String childId;

  @override
  State<KidsModeView> createState() => _KidsModeViewState();
}

class _KidsModeViewState extends State<KidsModeView> {
  late final KidSession _session = KidSession.parent(widget.family, widget.childId);

  @override
  void dispose() {
    _session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => KidApp(session: _session, onGrownUp: (ctx) => leaveKidsMode(ctx, widget.family));
}

/// ON16 — Who's using this phone?
class WhoIsUsingScreen extends StatefulWidget {
  const WhoIsUsingScreen({super.key, required this.family});
  final FamilyController family;

  @override
  State<WhoIsUsingScreen> createState() => _WhoIsUsingScreenState();
}

class _WhoIsUsingScreenState extends State<WhoIsUsingScreen> {
  String? _pick;

  @override
  Widget build(BuildContext context) {
    final f = widget.family;
    final scheme = Theme.of(context).colorScheme;
    final pick = _pick ?? f.kids.first.id;
    return Scaffold(
      body: SafeArea(
        child: PageBody(children: [
          const SizedBox(height: 16),
          const Center(child: FamliqMark(size: 38)),
          const SizedBox(height: 22),
          const Text('Who’s using this phone?', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -0.6)),
          Text(f.family.name, style: TextStyle(color: scheme.onSurfaceVariant)),
          const SizedBox(height: 18),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.15,
            children: [
              for (final k in f.kids)
                InkWell(
                  borderRadius: BorderRadius.circular(22),
                  onTap: () => setState(() => _pick = k.id),
                  child: Container(
                    decoration: BoxDecoration(
                      color: pick == k.id ? scheme.secondaryContainer : scheme.surface,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: pick == k.id ? scheme.primary : scheme.outlineVariant, width: pick == k.id ? 2 : 1),
                    ),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Container(
                        width: 54,
                        height: 54,
                        decoration: BoxDecoration(color: FamliqColors.warning.withValues(alpha: 0.14), shape: BoxShape.circle),
                        child: const Icon(Icons.face_rounded, color: FamliqColors.warning, size: 30),
                      ),
                      const SizedBox(height: 8),
                      Text(k.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                      Text(k.isProOn(f.familyToday()) ? 'Kids Pro' : 'Kid app', style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant)),
                    ]),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          MenuGroup(children: [
            MenuRow(
              icon: Icons.phone_android_rounded,
              title: 'Their own phone?',
              subtitle: 'Get a code to link it',
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => KidPhoneScreen(family: f, childId: pick))),
            ),
          ]),
          const SizedBox(height: 26),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(pick),
            child: Text('I’m ${f.kid(pick)?.name ?? 'a kid'}'),
          ),
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('I’m a parent')),
        ]),
      ),
    );
  }
}

/// Set (twice) or check the Kids mode PIN.
class PinScreen extends StatefulWidget {
  const PinScreen({super.key, required this.userId, required this.setting, this.childName});
  final String userId;
  final bool setting;
  final String? childName;

  @override
  State<PinScreen> createState() => _PinScreenState();
}

class _PinScreenState extends State<PinScreen> {
  String _pin = '';
  String? _first;
  String? _error;
  bool _busy = false;

  Future<void> _digit(String d) async {
    if (_busy || _pin.length >= 4) return;
    setState(() {
      _pin += d;
      _error = null;
    });
    if (_pin.length < 4) return;
    _busy = true;
    try {
      if (widget.setting) {
        if (_first == null) {
          setState(() {
            _first = _pin;
            _pin = '';
          });
        } else if (_first == _pin) {
          await KidsModeStore.setPin(widget.userId, _pin);
          if (mounted) Navigator.of(context).pop(true);
        } else {
          setState(() {
            _first = null;
            _pin = '';
            _error = 'Those didn’t match. Start again.';
          });
        }
      } else {
        final r = await KidsModeStore.checkPin(widget.userId, _pin);
        if (r.ok) {
          if (mounted) Navigator.of(context).pop(true);
        } else {
          setState(() {
            _pin = '';
            _error = r.waitSeconds > 0 ? 'Too many tries. Wait ${r.waitSeconds} seconds.' : 'Wrong PIN.';
          });
        }
      }
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final title = widget.setting
        ? (_first == null ? 'Choose a parent PIN' : 'Type it again')
        : 'Parent PIN';
    final sub = widget.setting
        ? 'Kids mode keeps ${widget.childName ?? 'your child'} in the kids app. You’ll need this PIN to leave it.'
        : 'Type your PIN to leave Kids mode.';
    Widget key(String label, {VoidCallback? onTap, IconData? icon}) => Expanded(
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Material(
              color: label.isEmpty && icon == null ? Colors.transparent : scheme.surface,
              borderRadius: BorderRadius.circular(20),
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: onTap,
                child: SizedBox(
                  height: 64,
                  child: Center(
                    child: icon != null ? Icon(icon) : Text(label, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w600)),
                  ),
                ),
              ),
            ),
          ),
        );
    Widget row(List<String> ds) => Row(children: [for (final d in ds) key(d, onTap: () => _digit(d))]);
    return Scaffold(
      appBar: const SubPageBar(title: 'Kids mode', close: true),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 10, 22, 22),
              child: Column(children: [
                const Icon(Icons.lock_outline_rounded, size: 40, color: FamliqColors.accent),
                const SizedBox(height: 12),
                Text(title, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text(sub, textAlign: TextAlign.center, style: TextStyle(color: scheme.onSurfaceVariant)),
                const SizedBox(height: 22),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  for (var i = 0; i < 4; i++)
                    Container(
                      width: 18,
                      height: 18,
                      margin: const EdgeInsets.symmetric(horizontal: 9),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i < _pin.length ? FamliqColors.accent : Colors.transparent,
                        border: Border.all(color: FamliqColors.accent, width: 2),
                      ),
                    ),
                ]),
                SizedBox(
                  height: 34,
                  child: Center(child: Text(_error ?? '', style: const TextStyle(color: FamliqColors.danger))),
                ),
                const Spacer(),
                row(['1', '2', '3']),
                row(['4', '5', '6']),
                row(['7', '8', '9']),
                Row(children: [
                  key(''),
                  key('0', onTap: () => _digit('0')),
                  key('', icon: Icons.backspace_outlined, onTap: () => setState(() => _pin = _pin.isEmpty ? '' : _pin.substring(0, _pin.length - 1))),
                ]),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
