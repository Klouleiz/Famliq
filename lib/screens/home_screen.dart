import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/famliq_api.dart';
import '../data/format.dart';
import '../data/models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'assign_pickup_screen.dart';
import 'start_family_screen.dart';

/// HM1 — Home briefing, CA3 — pickup response, and ON7 — family members and invitations.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.api, required this.families, required this.onFamiliesChanged});
  final FamliqApi api;
  final List<Family> families;
  final Future<void> Function({String? select}) onFamiliesChanged;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late String _familyId = widget.families.first.id;
  Future<FamilySnapshot>? _snapshot;
  bool _busy = false;

  Family get _family => widget.families.firstWhere((f) => f.id == _familyId, orElse: () => widget.families.first);
  String get _me => widget.api.user?.id ?? '';
  bool get _isOwner => _family.ownerId == _me;

  @override
  void initState() {
    super.initState();
    _snapshot = widget.api.snapshot(_family.id);
  }

  @override
  void didUpdateWidget(HomeScreen old) {
    super.didUpdateWidget(old);
    if (!widget.families.any((f) => f.id == _familyId)) {
      _familyId = widget.families.first.id;
      _load();
    }
  }

  void _load() {
    // Start the request first, then store it; a setState callback must not return a Future.
    final next = widget.api.snapshot(_family.id);
    if (!mounted) return;
    setState(() {
      _snapshot = next;
    });
  }

  void select(String familyId) {
    _familyId = familyId;
    _load();
  }

  String _label(FamilySnapshot data, String userId) =>
      data.memberLabel(userId, currentUserId: _me, ownerId: _family.ownerId);

  Future<void> _respond(Pickup pickup, bool accept) async {
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b),
        () => widget.api.respond(pickup.id, accept: accept));
    if (ok && mounted) {
      showMessage(context, accept ? 'Accepted — the family can see you’ve got it.' : 'Declined — the owner will see it.');
      _load();
    }
  }

  Future<void> _invite() async {
    final email = await showDialog<String>(context: context, builder: (_) => const _InviteDialog());
    if (email == null || !mounted) return;
    String? code;
    await guarded(context, setBusy: (b) => setState(() => _busy = b), () async {
      code = await widget.api.invite(_family.id, email);
    });
    final created = code;
    if (created == null || !mounted) return;
    _load();
    await showDialog<void>(context: context, builder: (_) => _CodeDialog(email: email, code: formatInviteCode(created)));
  }

  Future<void> _revoke(Invite invite) async {
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b),
        () => widget.api.revokeInvite(invite.id));
    if (ok && mounted) {
      showMessage(context, 'Invitation for ${invite.email} revoked.');
      _load();
    }
  }

  Future<void> _assign(FamilySnapshot data) async {
    final others = data.members.where((m) => m.userId != _me).toList();
    final assignable = [...others, if (data.members.any((m) => m.userId == _me)) Member(userId: _me)];
    final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => AssignPickupScreen(
        api: widget.api,
        family: _family,
        members: assignable,
        labelFor: (id) => _label(data, id),
      ),
    ));
    if (saved == true && mounted) {
      showMessage(context, 'Pickup sent. Waiting for an answer.');
      _load();
    }
  }

  Future<void> _addFamily() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (routeContext) => StartFamilyScreen(
        api: widget.api,
        canGoBack: true,
        onReady: (id) async {
          Navigator.of(routeContext).pop();
          await widget.onFamiliesChanged(select: id);
          if (mounted) select(id);
        },
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        titleSpacing: 22,
        title: Row(children: [
          const FamliqMark(size: 28),
          const SizedBox(width: 8),
          Flexible(child: _FamilySwitcher(
            families: widget.families,
            selected: _family,
            onSelect: select,
            onAdd: _addFamily,
          )),
        ]),
        actions: [
          IconButton(tooltip: 'Refresh', onPressed: _busy ? null : _load, icon: const Icon(Icons.refresh)),
          PopupMenuButton<String>(
            tooltip: 'Account',
            onSelected: (v) {
              if (v == 'out') widget.api.signOut();
            },
            itemBuilder: (_) => [
              PopupMenuItem(enabled: false, child: Text(widget.api.user?.email ?? '')),
              const PopupMenuItem(value: 'out', child: Text('Sign out')),
            ],
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: FutureBuilder<FamilySnapshot>(
        future: _snapshot,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError || !snap.hasData) {
            return PageBody(children: [
              const SizedBox(height: 60),
              const Center(child: IconBadge(Icons.cloud_off_outlined, color: FamliqColors.muted, size: 64)),
              const SizedBox(height: 16),
              Text('Couldn’t load your family', textAlign: TextAlign.center, style: text.titleMedium),
              const SizedBox(height: 6),
              Text(friendlyError(snap.error ?? 'unknown'), textAlign: TextAlign.center),
              const SizedBox(height: 18),
              OutlinedButton(onPressed: _load, child: const Text('Try again')),
            ]);
          }
          return RefreshIndicator(
            onRefresh: () async {
              _load();
              await _snapshot;
            },
            child: _briefing(snap.data!),
          );
        },
      ),
    );
  }

  Widget _briefing(FamilySnapshot data) {
    final text = Theme.of(context).textTheme;
    final mine = data.pickups.where((p) => p.assigneeId == _me && p.status == PickupStatus.pending).toList();
    final now = DateTime.now();
    final pendingInvites = data.invites.where((i) => i.stateAt(now) == InviteState.pending).length;
    final headline = mine.isEmpty
        ? 'You’re all caught up.'
        : '${mine.length} ${mine.length == 1 ? 'thing needs' : 'things need'} you.';
    return PageBody(children: [
      Text(headline, style: text.headlineSmall),
      const SizedBox(height: 4),
      Text('${_family.name} · ${_family.timezone}', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
      if (mine.isNotEmpty) ...[
        const SectionLabel('Needs your answer'),
        for (final pickup in mine) ...[
          _PickupCard(
            pickup: pickup,
            assignee: 'You',
            actions: Row(children: [
              Expanded(child: OutlinedButton(onPressed: _busy ? null : () => _respond(pickup, false), child: const Text('Decline'))),
              const SizedBox(width: 10),
              Expanded(child: FilledButton(onPressed: _busy ? null : () => _respond(pickup, true), child: const Text('Accept'))),
            ]),
          ),
          const SizedBox(height: 10),
        ],
      ],
      SectionLabel('School pickups',
          trailing: _isOwner
              ? TextButton.icon(
                  onPressed: _busy ? null : () => _assign(data),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Assign'))
              : null),
      if (data.pickups.isEmpty)
        _EmptyCard(
          icon: Icons.directions_car_outlined,
          message: _isOwner
              ? (data.members.length < 2
                  ? 'Invite another adult, then assign their first pickup.'
                  : 'No pickups yet. Tap Assign to send one.')
              : 'No pickups yet. When the owner assigns you one, it shows here.',
        )
      else
        for (final pickup in data.pickups) ...[
          _PickupCard(pickup: pickup, assignee: _label(data, pickup.assigneeId)),
          const SizedBox(height: 10),
        ],
      if (_isOwner) ...[
        SectionLabel('Family · ${data.members.length}',
            trailing: TextButton.icon(
                onPressed: _busy ? null : _invite,
                icon: const Icon(Icons.person_add_alt, size: 18),
                label: const Text('Invite'))),
        Card(
          child: Column(children: [
            for (final member in data.members)
              ListTile(
                leading: const IconBadge(Icons.person_outline, size: 36),
                title: Text(_label(data, member.userId)),
                subtitle: member.userId == _family.ownerId ? const Text('Owner') : const Text('Adult'),
              ),
          ]),
        ),
        if (data.invites.isNotEmpty) ...[
          SectionLabel('Invitations${pendingInvites > 0 ? ' · $pendingInvites pending' : ''}'),
          Card(
            child: Column(children: [
              for (final invite in data.invites) _inviteTile(invite, now),
            ]),
          ),
        ],
      ] else ...[
        const SectionLabel('Your family'),
        const _EmptyCard(icon: Icons.lock_outline, message: 'Only the owner manages members and invitations in this pilot.'),
      ],
    ]);
  }

  Widget _inviteTile(Invite invite, DateTime now) {
    final state = invite.stateAt(now);
    final (label, color) = switch (state) {
      InviteState.accepted => ('Joined', FamliqColors.success),
      InviteState.revoked => ('Revoked', FamliqColors.muted),
      InviteState.expired => ('Expired', FamliqColors.warning),
      InviteState.pending => ('Pending', FamliqColors.accent),
    };
    final expires = invite.expiresAt;
    return ListTile(
      title: Text(invite.email, overflow: TextOverflow.ellipsis),
      subtitle: state == InviteState.pending && expires != null ? Text('Expires ${friendlyExpiry(expires)}') : null,
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        StatusPill(label, color: color),
        if (state == InviteState.pending)
          IconButton(
            tooltip: 'Revoke',
            icon: const Icon(Icons.close),
            onPressed: _busy ? null : () => _revoke(invite),
          ),
      ]),
    );
  }
}

class _FamilySwitcher extends StatelessWidget {
  const _FamilySwitcher({required this.families, required this.selected, required this.onSelect, required this.onAdd});
  final List<Family> families;
  final Family selected;
  final void Function(String id) onSelect;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
        tooltip: 'Switch family',
        onSelected: (v) => v == '+' ? onAdd() : onSelect(v),
        itemBuilder: (_) => [
          for (final f in families)
            CheckedPopupMenuItem(value: f.id, checked: f.id == selected.id, child: Text(f.name)),
          const PopupMenuDivider(),
          const PopupMenuItem(value: '+', child: Text('Create or join another family')),
        ],
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Flexible(child: Text(selected.name, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleMedium)),
          const Icon(Icons.expand_more),
        ]),
      );
}

class _PickupCard extends StatelessWidget {
  const _PickupCard({required this.pickup, required this.assignee, this.actions});
  final Pickup pickup;
  final String assignee;
  final Widget? actions;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (pickup.status) {
      PickupStatus.accepted => ('Accepted', FamliqColors.success),
      PickupStatus.declined => ('Declined', FamliqColors.danger),
      PickupStatus.pending => ('Waiting', FamliqColors.warning),
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const IconBadge(Icons.directions_car_outlined),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(pickup.title, style: Theme.of(context).textTheme.titleMedium),
                Text('${friendlyDue(pickup.localDue)} · $assignee',
                    style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurfaceVariant)),
              ]),
            ),
            StatusPill(label, color: color),
          ]),
          if (actions != null) ...[const SizedBox(height: 14), actions!],
        ]),
      ),
    );
  }
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({required this.icon, required this.message});
  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(children: [
            IconBadge(icon, color: FamliqColors.muted),
            const SizedBox(width: 12),
            Expanded(child: Text(message)),
          ]),
        ),
      );
}

class _InviteDialog extends StatefulWidget {
  const _InviteDialog();

  @override
  State<_InviteDialog> createState() => _InviteDialogState();
}

class _InviteDialogState extends State<_InviteDialog> {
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

class _CodeDialog extends StatelessWidget {
  const _CodeDialog({required this.email, required this.code});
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
