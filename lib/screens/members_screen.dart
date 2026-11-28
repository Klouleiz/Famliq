import 'package:flutter/material.dart';

import '../data/format.dart';
import '../data/models.dart';
import '../state/family_controller.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/invite_flow.dart';

/// ST5 — Family members and, for the organizer, invitations.
class MembersScreen extends StatefulWidget {
  const MembersScreen({super.key, required this.family});
  final FamilyController family;

  @override
  State<MembersScreen> createState() => _MembersScreenState();
}

class _MembersScreenState extends State<MembersScreen> {
  bool _busy = false;
  FamilyController get f => widget.family;

  Future<void> _revoke(Invite invite) async {
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b), () => f.revoke(invite));
    if (ok && mounted) showMessage(context, 'Invitation for ${invite.email} revoked.');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: SubPageBar(
          title: 'Family members',
          action: f.isOwner
              ? RoundIconButton(icon: Icons.add_rounded, tooltip: 'Invite', onPressed: () => startInvite(context, f))
              : null,
        ),
        body: ListenableBuilder(
          listenable: f,
          builder: (context, _) {
            final data = f.data;
            if (data == null) return const Center(child: CircularProgressIndicator());
            final now = DateTime.now();
            final invites = data.invites.where((i) => i.stateAt(now) != InviteState.accepted).toList();
            return RefreshIndicator(
              onRefresh: f.load,
              child: PageBody(children: [
                SoftCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(children: [
                    for (var i = 0; i < data.members.length; i++) ...[
                      if (i > 0) const Divider(indent: 84, endIndent: 18),
                      _memberRow(context, data, data.members[i], i),
                    ],
                  ]),
                ),
                if (f.isOwner && invites.isNotEmpty) ...[
                  const GroupHeading('Invites'),
                  SoftCard(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(children: [
                      for (var i = 0; i < invites.length; i++) ...[
                        if (i > 0) const Divider(indent: 84, endIndent: 18),
                        _inviteRow(context, invites[i], now),
                      ],
                    ]),
                  ),
                ],
                const SizedBox(height: 18),
                SoftCard(
                  color: Theme.of(context).colorScheme.secondaryContainer,
                  padding: const EdgeInsets.all(16),
                  child: Row(children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: const BoxDecoration(color: FamliqColors.accent, shape: BoxShape.circle),
                      child: const Center(child: FamliqMark(size: 26, onAccent: true)),
                    ),
                    const SizedBox(width: 14),
                    const Expanded(
                      child: Text(
                        'Everyone here can see the family’s school pickups. Only the organizer can invite people and assign pickups.',
                        style: TextStyle(fontSize: 15, height: 1.35),
                      ),
                    ),
                  ]),
                ),
              ]),
            );
          },
        ),
      );

  Widget _memberRow(BuildContext context, FamilySnapshot data, Member m, int i) {
    final scheme = Theme.of(context).colorScheme;
    final me = m.userId == f.userId;
    final organizer = m.userId == f.family.ownerId;
    final name = f.nameFor(m.userId);
    final detail = [
      organizer ? 'Organizer' : 'Member',
      if (!me && m.email != null && m.email != name) m.email!,
      if (m.joinedAt != null && !organizer) 'joined ${friendlyDay(m.joinedAt!)}',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Row(children: [
        PersonAvatar(color: FamliqColors.people[i % FamliqColors.people.length]),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(me ? '$name (you)' : name,
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w500)),
            const SizedBox(height: 2),
            Text(detail, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
          ]),
        ),
        if (organizer) const StatusPill('Organizer', color: FamliqColors.accent),
      ]),
    );
  }

  Widget _inviteRow(BuildContext context, Invite invite, DateTime now) {
    final scheme = Theme.of(context).colorScheme;
    final state = invite.stateAt(now);
    final (label, color) = switch (state) {
      InviteState.pending => ('Pending', FamliqColors.accent),
      InviteState.revoked => ('Revoked', FamliqColors.muted),
      InviteState.expired => ('Expired', FamliqColors.warning),
      InviteState.accepted => ('Joined', FamliqColors.success),
    };
    final expires = invite.expiresAt;
    final code = invite.code;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      child: Row(children: [
        const IconBadge(Icons.mail_outline_rounded, color: FamliqColors.warning, size: 52),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(invite.email, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
            const SizedBox(height: 4),
            Row(children: [
              StatusPill(label, color: color),
              if (state == InviteState.pending && expires != null) ...[
                const SizedBox(width: 8),
                Flexible(
                  child: Text('until ${friendlyExpiry(expires)}',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
                ),
              ],
            ]),
          ]),
        ),
        if (state == InviteState.pending) ...[
          if (code != null)
            IconButton(
              tooltip: 'Show code',
              icon: const Icon(Icons.key_rounded),
              onPressed: _busy ? null : () => showInviteCode(context, email: invite.email, code: code),
            ),
          IconButton(
            tooltip: 'Revoke',
            icon: const Icon(Icons.close_rounded),
            onPressed: _busy ? null : () => _revoke(invite),
          ),
        ],
      ]),
    );
  }
}
