import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../data/kids.dart';
import '../../state/family_controller.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/people.dart';
import '../school/homework_screens.dart' show listCard, confirmRemove;
import 'kid_play.dart' show DaySegments, sameDay;
import 'kid_widgets.dart';
import 'kids_forms.dart';

String timeOf(DateTime? t) {
  if (t == null) return '';
  final l = t.toLocal();
  final h = l.hour % 12 == 0 ? 12 : l.hour % 12;
  return '$h:${l.minute.toString().padLeft(2, '0')} ${l.hour < 12 ? 'AM' : 'PM'}';
}

// ── KD4 Review a photo / KD18 Ask to redo ─────────────────────────────────

class ReviewScreen extends StatefulWidget {
  const ReviewScreen({super.key, required this.family, required this.runId});
  final FamilyController family;
  final String runId;

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  bool _busy = false;
  Future<Uint8List>? _photo;

  FamilyController get f => widget.family;

  Future<void> _approve(MissionRun r, {String? note}) async {
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b), () => f.reviewRun(r, approve: true, note: note));
    if (ok && mounted) {
      Navigator.of(context).pop(true);
      showMessage(context, 'Approved — ${f.kid(r.childId)?.name ?? 'they'} got the points.');
    }
  }

  Future<void> _note(MissionRun r) async {
    final c = TextEditingController();
    final note = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Add a note'),
        content: TextField(controller: c, autofocus: true, maxLength: 200, maxLines: 3, decoration: const InputDecoration(hintText: 'Great job!')),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialog).pop(), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.of(dialog).pop(c.text), child: const Text('Approve with note')),
        ],
      ),
    );
    c.dispose();
    if (note != null && mounted) await _approve(r, note: note.trim().isEmpty ? null : note.trim());
  }

  Future<void> _redo(MissionRun r, KidMission? m) async {
    final sent = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(sheet).viewInsets.bottom),
        child: RedoSheet(family: f, run: r, mission: m),
      ),
    );
    if (sent == true && mounted) {
      Navigator.of(context).pop(true);
      showMessage(context, 'Sent to ${f.kid(r.childId)?.name ?? 'your child'}.');
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: f,
        builder: (context, _) {
          final r = f.kidsData.run(widget.runId);
          if (r == null) return const Scaffold(appBar: SubPageBar(title: 'Review'), body: Center(child: Text('Already reviewed.')));
          final m = f.kidsData.mission(r.missionId);
          final kid = f.kid(r.childId);
          final scheme = Theme.of(context).colorScheme;
          final path = r.photoPath;
          if (path != null) _photo ??= f.kidPhoto(path);
          final waiting = r.status == RunStatus.review;
          return Scaffold(
            appBar: const SubPageBar(title: 'Review'),
            body: PageBody(children: [
              Row(children: [
                PersonDot(family: f, id: r.childId, size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(m?.title ?? 'Mission', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                    Text('${kid?.name ?? 'Child'} · sent ${timeOf(r.doneAt)}', style: TextStyle(color: scheme.onSurfaceVariant)),
                  ]),
                ),
                StarPill(m?.points ?? r.points, plus: true),
              ]),
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: AspectRatio(
                  aspectRatio: 3 / 4,
                  child: _photo == null
                      ? Container(color: scheme.secondaryContainer, child: const Center(child: Text('No photo')))
                      : FutureBuilder<Uint8List>(
                          future: _photo,
                          builder: (context, snap) => snap.hasData
                              ? Image.memory(snap.data!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => _photoBox(context, kid?.name))
                              : snap.hasError
                                  ? _photoBox(context, kid?.name, error: true)
                                  : Container(color: scheme.secondaryContainer, child: const Center(child: CircularProgressIndicator())),
                        ),
                ),
              ),
              if ((r.kidNote ?? '').isNotEmpty) ...[
                const SizedBox(height: 12),
                SoftCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${kid?.name ?? 'They'} wrote', style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
                    const SizedBox(height: 4),
                    Text('“${r.kidNote}”', style: const TextStyle(fontSize: 15.5)),
                  ]),
                ),
              ],
              const SizedBox(height: 20),
              if (waiting) ...[
                BusyButton(label: 'Approve +${m?.points ?? 0}', busy: _busy, onPressed: () => _approve(r)),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(child: OutlinedButton(onPressed: _busy ? null : () => _redo(r, m), child: const Text('Ask to redo'))),
                  const SizedBox(width: 10),
                  Expanded(child: OutlinedButton(onPressed: _busy ? null : () => _note(r), child: const Text('Add a note'))),
                ]),
              ] else
                Text(r.status == RunStatus.approved ? 'Approved.' : 'Sent back to try again.',
                    textAlign: TextAlign.center, style: TextStyle(color: scheme.onSurfaceVariant)),
            ]),
          );
        },
      );

  Widget _photoBox(BuildContext context, String? name, {bool error = false}) => Container(
        color: Theme.of(context).colorScheme.secondaryContainer,
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.image_outlined, size: 36, color: FamliqColors.accent),
            const SizedBox(height: 8),
            Text(error ? 'Couldn’t load the photo' : 'Photo from ${name ?? 'your child'}'),
          ]),
        ),
      );
}

class RedoSheet extends StatefulWidget {
  const RedoSheet({super.key, required this.family, required this.run, this.mission});
  final FamilyController family;
  final MissionRun run;
  final KidMission? mission;

  @override
  State<RedoSheet> createState() => _RedoSheetState();
}

class _RedoSheetState extends State<RedoSheet> {
  final _note = TextEditingController(text: 'Almost there! ');
  bool _keep = true;
  bool _busy = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b),
        () => widget.family.reviewRun(widget.run, approve: false, note: _note.text.trim(), keepPoints: _keep));
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.family;
    final name = f.kid(widget.run.childId)?.name ?? 'them';
    final pts = widget.mission?.points ?? 0;
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Ask $name to redo', style: Theme.of(context).textTheme.titleLarge),
          Text(widget.mission?.title ?? '', style: TextStyle(color: scheme.onSurfaceVariant)),
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final q in const ['Almost there!', 'A few things left out', 'Show me the whole thing'])
              ActionChip(label: Text(q), onPressed: () => setState(() => _note.text = '$q ')),
          ]),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            maxLines: 3,
            maxLength: 300,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(hintText: 'Please finish … and send a new photo.', counterText: ''),
          ),
          const SizedBox(height: 10),
          MenuGroup(children: [
            MenuRow(
              icon: Icons.star_outline_rounded,
              color: FamliqColors.warning,
              title: 'Keep the $pts points',
              subtitle: 'Given after the new photo',
              trailing: Switch(value: _keep, onChanged: (v) => setState(() => _keep = v)),
              onTap: () => setState(() => _keep = !_keep),
            ),
          ]),
          const SizedBox(height: 16),
          BusyButton(label: 'Send to $name', busy: _busy, onPressed: _send),
        ]),
      ),
    );
  }
}

// ── KD5 Rewards: requests and the reward list ─────────────────────────────

class RewardsScreen extends StatefulWidget {
  const RewardsScreen({super.key, required this.family});
  final FamilyController family;

  @override
  State<RewardsScreen> createState() => _RewardsScreenState();
}

class _RewardsScreenState extends State<RewardsScreen> {
  bool _busy = false;
  FamilyController get f => widget.family;

  Future<void> _decide(RewardRequest q, bool yes) async {
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b), () => f.decideRequest(q, yes));
    if (ok && mounted) showMessage(context, yes ? 'Approved — points spent.' : 'Not today — their points are back.');
  }

  Future<void> _edit([KidReward? r]) => Navigator.of(context).push(MaterialPageRoute<bool>(
        fullscreenDialog: true,
        builder: (_) => RewardEditor(family: f, reward: r),
      ));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: f,
        builder: (context, _) {
          final d = f.kidsData;
          final pending = d.pending();
          final rewards = [...d.rewards.where((r) => r.active)]..sort((a, b) => a.cost.compareTo(b.cost));
          final scheme = Theme.of(context).colorScheme;
          return Scaffold(
            appBar: SubPageBar(
              title: 'Rewards',
              action: RoundIconButton(icon: Icons.add_rounded, tooltip: 'New reward', onPressed: () => _edit()),
            ),
            body: PageBody(children: [
              if (pending.isNotEmpty) ...[
                GroupHeading('Requests', trailing: Text('${pending.length}', style: const TextStyle(color: FamliqColors.accent, fontWeight: FontWeight.w700))),
                for (final q in pending) ...[
                  RequestCard(family: f, request: q, busy: _busy, onDecide: (yes) => _decide(q, yes)),
                  const SizedBox(height: 10),
                ],
              ],
              GroupHeading('Reward list',
                  trailing: TextButton(onPressed: () => _edit(), child: const Text('Add'))),
              if (rewards.isEmpty)
                SoftCard(
                  padding: const EdgeInsets.all(18),
                  child: Text('Add tablet time, treats or outings. Kids save up points and ask; you say yes.',
                      style: TextStyle(color: scheme.onSurfaceVariant)),
                )
              else
                listCard([
                  for (final r in rewards)
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      leading: KidIcon(rewardIcon(r.icon), color: rewardColor(r.icon), size: 42),
                      title: Text(r.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text([
                        r.forIds.isEmpty ? 'Every child' : r.forIds.map((id) => f.kid(id)?.name ?? '').where((n) => n.isNotEmpty).join(', '),
                        if (!r.needsOk) 'no OK needed',
                      ].join(' · ')),
                      trailing: StarPill(r.cost),
                      onTap: () => _edit(r),
                    ),
                ]),
            ]),
          );
        },
      );
}

class RequestCard extends StatelessWidget {
  const RequestCard({super.key, required this.family, required this.request, required this.busy, required this.onDecide});
  final FamilyController family;
  final RewardRequest request;
  final bool busy;
  final ValueChanged<bool> onDecide;

  @override
  Widget build(BuildContext context) {
    final f = family;
    final q = request;
    final r = f.kidsData.reward(q.rewardId);
    final kid = f.kid(q.childId);
    final scheme = Theme.of(context).colorScheme;
    return SoftCard(
      padding: const EdgeInsets.all(14),
      child: Column(children: [
        Row(children: [
          KidIcon(rewardIcon(r?.icon ?? 'gift'), color: rewardColor(r?.icon ?? 'gift'), size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(r?.title ?? 'Reward', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              Text('${kid?.name ?? 'Child'} · ${q.cost} pts · has ${f.kidsData.balance(q.childId)}',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
            ]),
          ),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: OutlinedButton(onPressed: busy ? null : () => onDecide(false), child: const Text('Not today'))),
          const SizedBox(width: 10),
          Expanded(child: FilledButton(onPressed: busy ? null : () => onDecide(true), child: const Text('Approve'))),
        ]),
      ]),
    );
  }
}

// ── KD22 Family challenge ─────────────────────────────────────────────────

class ChallengeScreen extends StatefulWidget {
  const ChallengeScreen({super.key, required this.family, required this.challengeId});
  final FamilyController family;
  final String challengeId;

  @override
  State<ChallengeScreen> createState() => _ChallengeScreenState();
}

class _ChallengeScreenState extends State<ChallengeScreen> {
  bool _busy = false;
  FamilyController get f => widget.family;

  Future<void> _menu(FamilyChallenge c) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.edit_outlined), title: const Text('Edit challenge'), onTap: () => Navigator.of(sheet).pop('edit')),
          ListTile(
            leading: const Icon(Icons.delete_outline_rounded, color: FamliqColors.danger),
            title: const Text('End challenge', style: TextStyle(color: FamliqColors.danger)),
            onTap: () => Navigator.of(sheet).pop('delete'),
          ),
        ]),
      ),
    );
    if (!mounted) return;
    if (choice == 'edit') {
      await Navigator.of(context).push(MaterialPageRoute<bool>(fullscreenDialog: true, builder: (_) => ChallengeEditor(family: f, challenge: c)));
    } else if (choice == 'delete') {
      if (!await confirmRemove(context, 'End “${c.title}”?', 'Check-ins are removed too.') || !mounted) return;
      final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b), () => f.deleteChallenge(c));
      if (ok && mounted) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: f,
        builder: (context, _) {
          final d = f.kidsData;
          final c = d.challenges.where((x) => x.id == widget.challengeId).firstOrNull;
          if (c == null) return const Scaffold(appBar: SubPageBar(title: 'Family challenge'), body: Center(child: Text('This challenge ended.')));
          final today = f.familyToday();
          final scheme = Theme.of(context).colorScheme;
          final last = sameDay(c.endsOn, today);
          final behind = [
            for (final p in c.people)
              if (!d.checkedIn(c.id, p, today) && f.isChild(p)) f.kid(p)?.name ?? '',
          ].where((n) => n.isNotEmpty).toList();
          return Scaffold(
            appBar: SubPageBar(
              title: 'Family challenge',
              action: RoundIconButton(icon: Icons.more_horiz_rounded, tooltip: 'More', onPressed: () => _menu(c)),
            ),
            body: PageBody(children: [
              SoftCard(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const KidIcon(Icons.movie_outlined, color: kidOrange, size: 46),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(c.reward ?? c.title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                        Text('${c.title}${last ? ' · last day' : ''}',
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
                      ]),
                    ),
                  ]),
                  const SizedBox(height: 14),
                  Row(children: [
                    Text('Team', style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
                    const Spacer(),
                    Text('${d.teamDays(c)} of ${c.days} days', style: const TextStyle(fontWeight: FontWeight.w700)),
                  ]),
                  const SizedBox(height: 8),
                  DaySegments(done: d.teamDays(c), total: c.days),
                ]),
              ),
              const GroupHeading('Today'),
              listCard([
                for (final p in c.people)
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    leading: PersonDot(family: f, id: p, size: 40),
                    title: Text(p == f.userId ? 'You' : f.nameFor(p), maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text('${d.checkinDays(c.id, p)} of ${c.days} days'),
                    trailing: d.checkedIn(c.id, p, today)
                        ? const Text('Done today', style: TextStyle(color: FamliqColors.success, fontWeight: FontWeight.w600))
                        : p == f.userId || f.isChild(p)
                            ? TextButton(
                                onPressed: _busy
                                    ? null
                                    : () => guarded(context, setBusy: (b) => setState(() => _busy = b), () => f.checkin(c, p, today, true)),
                                child: Text(p == f.userId ? 'I did it' : 'Mark done'),
                              )
                            : Text('Not yet', style: TextStyle(color: scheme.onSurfaceVariant)),
                  ),
              ], indent: 72),
              if (behind.isNotEmpty) ...[
                const SizedBox(height: 14),
                SoftCard(
                  color: scheme.secondaryContainer,
                  padding: const EdgeInsets.all(14),
                  child: Row(children: [
                    const Icon(Icons.auto_awesome_outlined, color: FamliqColors.accent),
                    const SizedBox(width: 10),
                    Expanded(child: Text('${last ? 'Last day — ' : ''}${behind.join(' and ')} still ${behind.length == 1 ? 'has' : 'have'} today to do. A quick cheer helps.')),
                    TextButton(
                      onPressed: () => Navigator.of(context).push(MaterialPageRoute<bool>(
                        fullscreenDialog: true,
                        builder: (_) => EncourageScreen(family: f, childId: c.people.firstWhere((p) => f.isChild(p) && !d.checkedIn(c.id, p, today))),
                      )),
                      child: const Text('Cheer'),
                    ),
                  ]),
                ),
              ],
            ]),
          );
        },
      );
}
