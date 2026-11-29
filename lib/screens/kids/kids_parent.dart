import 'package:flutter/material.dart';

import '../../data/kids.dart';
import '../../data/school.dart' show clock12;
import '../../state/family_controller.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/people.dart';
import '../members_screen.dart';
import '../school/homework_screens.dart' show listCard;
import 'kid_link.dart';
import 'kid_play.dart' show DaySegments;
import 'kid_widgets.dart';
import 'kids_forms.dart';
import 'kids_review.dart';

Future<bool?> _push(BuildContext context, Widget w, {bool dialog = false}) =>
    Navigator.of(context).push<bool>(MaterialPageRoute(fullscreenDialog: dialog, builder: (_) => w));

Future<void> openMissionEditor(BuildContext context, FamilyController f, {String? childId, KidMission? mission}) async {
  if (f.kids.isEmpty) return showMessage(context, 'Add your children in Family members first.');
  final saved = await _push(context, MissionEditor(family: f, childId: childId, mission: mission), dialog: true);
  if (saved == true && context.mounted) showMessage(context, mission == null ? 'Mission added.' : 'Mission saved.');
}

/// "+" on Kids: a mission, a reward, a cheer or a family challenge.
Future<void> startAddKids(BuildContext context, FamilyController f, {String? childId}) async {
  if (f.kids.isEmpty) return showMessage(context, 'Add your children in Family members first.');
  final choice = await showModalBottomSheet<String>(
    context: context,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Add to Kids', style: Theme.of(sheet).textTheme.titleLarge),
          const SizedBox(height: 14),
          MenuGroup(children: [
            MenuRow(icon: Icons.task_alt_rounded, title: 'A mission', subtitle: 'Something to do, for points', onTap: () => Navigator.of(sheet).pop('mission')),
            MenuRow(
              icon: Icons.card_giftcard_rounded,
              color: FamliqColors.danger,
              title: 'A reward',
              subtitle: 'What points can buy',
              onTap: () => Navigator.of(sheet).pop('reward'),
            ),
            MenuRow(
              icon: Icons.favorite_border_rounded,
              color: kidOrange,
              title: 'Encourage',
              subtitle: 'A badge, a note, bonus points',
              onTap: () => Navigator.of(sheet).pop('cheer'),
            ),
            MenuRow(
              icon: Icons.groups_2_outlined,
              color: FamliqColors.success,
              title: 'Family challenge',
              subtitle: 'Everyone on the same team',
              onTap: () => Navigator.of(sheet).pop('challenge'),
            ),
          ]),
        ]),
      ),
    ),
  );
  if (!context.mounted || choice == null) return;
  switch (choice) {
    case 'mission':
      await openMissionEditor(context, f, childId: childId);
    case 'reward':
      final ok = await _push(context, RewardEditor(family: f), dialog: true);
      if (ok == true && context.mounted) showMessage(context, 'Reward added.');
    case 'cheer':
      await _push(context, EncourageScreen(family: f, childId: childId), dialog: true);
    case 'challenge':
      final ok = await _push(context, ChallengeEditor(family: f), dialog: true);
      if (ok == true && context.mounted) showMessage(context, 'Challenge started.');
  }
}

// ── KD1 Kids & missions / KD10 empty ──────────────────────────────────────

class KidsScreen extends StatefulWidget {
  const KidsScreen({super.key, required this.family});
  final FamilyController family;

  @override
  State<KidsScreen> createState() => _KidsScreenState();
}

class _KidsScreenState extends State<KidsScreen> {
  bool _busy = false;
  FamilyController get f => widget.family;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: f,
        builder: (context, _) {
          final d = f.kidsData;
          if (f.kids.isEmpty || (d.missions.isEmpty && d.rewards.isEmpty && d.challenges.isEmpty)) return _empty(context);
          final today = f.familyToday();
          final reviews = d.toReview();
          final requests = d.pending();
          final challenge = d.activeChallenge(today);
          final tip = kidsTip(f);
          return Scaffold(
            appBar: SubPageBar(
              title: 'Kids & missions',
              action: RoundIconButton(
                icon: Icons.card_giftcard_rounded,
                tooltip: 'Rewards',
                badge: requests.isEmpty ? null : requests.length,
                onPressed: () => _push(context, RewardsScreen(family: f)),
              ),
            ),
            floatingActionButton: FloatingActionButton(
              onPressed: () => startAddKids(context, f),
              tooltip: 'Add',
              child: const Icon(Icons.add_rounded),
            ),
            body: RefreshIndicator(
              onRefresh: f.load,
              child: PageBody(children: [
                for (final k in f.kids) ...[_KidCard(family: f, childId: k.id), const SizedBox(height: 12)],
                GroupHeading('Needs you',
                    trailing: Text('${reviews.length + requests.length}', style: const TextStyle(color: FamliqColors.accent, fontWeight: FontWeight.w700))),
                if (reviews.isEmpty && requests.isEmpty)
                  SoftCard(
                    padding: const EdgeInsets.all(16),
                    child: Text('Nothing to check right now. Photos and reward requests show up here.',
                        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                  )
                else
                  listCard([
                    for (final r in reviews) _ReviewRow(family: f, run: r),
                    for (final q in requests) _RequestRow(family: f, request: q, busy: _busy, onDecide: (yes) => _decide(q, yes)),
                  ]),
                const SizedBox(height: 12),
                if (challenge != null)
                  SoftCard(
                    onTap: () => _push(context, ChallengeScreen(family: f, challengeId: challenge.id)),
                    padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
                    child: Row(children: [
                      const KidIcon(Icons.movie_outlined, color: kidOrange, size: 44),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Family challenge · ${challenge.reward ?? challenge.title}',
                              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                          const SizedBox(height: 6),
                          DaySegments(done: d.teamDays(challenge), total: challenge.days),
                        ]),
                      ),
                      const Icon(Icons.chevron_right_rounded),
                    ]),
                  )
                else
                  MenuGroup(children: [
                    MenuRow(
                      icon: Icons.groups_2_outlined,
                      color: FamliqColors.success,
                      title: 'Start a family challenge',
                      subtitle: 'Kids try harder with you on the team',
                      onTap: () => _push(context, ChallengeEditor(family: f), dialog: true),
                    ),
                  ]),
                if (tip != null) ...[
                  const SizedBox(height: 12),
                  SoftCard(
                    color: Theme.of(context).colorScheme.secondaryContainer,
                    padding: const EdgeInsets.all(14),
                    child: Row(children: [
                      const Icon(Icons.auto_awesome_outlined, color: FamliqColors.accent),
                      const SizedBox(width: 10),
                      Expanded(child: Text(tip)),
                    ]),
                  ),
                ],
                const SizedBox(height: 12),
                MenuGroup(children: [
                  MenuRow(
                    icon: Icons.child_care_rounded,
                    color: FamliqColors.info,
                    title: 'Kids mode on this phone',
                    subtitle: 'Hand your phone over — a PIN gets you back',
                    onTap: () => openKidsMode(context, f),
                  ),
                ]),
                const SizedBox(height: 70),
              ]),
            ),
          );
        },
      );

  Future<void> _decide(RewardRequest q, bool yes) async {
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b), () => f.decideRequest(q, yes));
    if (ok && mounted) showMessage(context, yes ? 'Approved.' : 'Not today — points are back.');
  }

  Widget _empty(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final noKids = f.kids.isEmpty;
    return Scaffold(
      appBar: const SubPageBar(title: 'Kids & missions'),
      body: PageBody(children: [
        const SizedBox(height: 40),
        Center(
          child: Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(color: scheme.secondaryContainer, shape: BoxShape.circle),
            child: const Icon(Icons.sentiment_satisfied_alt_rounded, size: 48, color: FamliqColors.accent),
          ),
        ),
        const SizedBox(height: 22),
        const Text('Make chores a game', textAlign: TextAlign.center, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        Text('Give your kids missions, they earn points, and swap them for rewards you choose.',
            textAlign: TextAlign.center, style: TextStyle(fontSize: 15.5, height: 1.4, color: scheme.onSurfaceVariant)),
        const SizedBox(height: 24),
        if (!noKids)
          FilledButton.icon(
            onPressed: () => openMissionEditor(context, f),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Create first mission'),
          ),
        const SizedBox(height: 40),
        MenuGroup(children: [
          MenuRow(
            icon: Icons.group_add_outlined,
            title: 'Add a child',
            subtitle: 'They get a simple kid app',
            onTap: () => _push(context, MembersScreen(family: f)),
          ),
          if (!noKids)
            MenuRow(
              icon: Icons.card_giftcard_rounded,
              color: FamliqColors.warning,
              title: 'Set up rewards',
              subtitle: 'Tablet time, treats, outings',
              onTap: () => _push(context, RewardEditor(family: f), dialog: true),
            ),
        ]),
      ]),
    );
  }
}

/// One idea from the family's own data.
String? kidsTip(FamilyController f) {
  final d = f.kidsData;
  final today = f.familyToday();
  for (final k in f.kids) {
    final redo = d.runs.where((r) => r.childId == k.id && r.status == RunStatus.redo).length;
    if (redo >= 2) return '${k.name} has $redo missions to try again — a quick word of encouragement helps.';
    final streak = d.streak(k.id, today);
    if (streak >= 5) return '${k.name} is on a $streak-day streak. Send a cheer?';
    final saving = d.savingFor(k.id);
    if (saving != null && saving.cost - d.balance(k.id) <= 30) {
      return '${k.name} is ${saving.cost - d.balance(k.id)} points from “${saving.title}”.';
    }
  }
  return null;
}

class _KidCard extends StatelessWidget {
  const _KidCard({required this.family, required this.childId});
  final FamilyController family;
  final String childId;

  @override
  Widget build(BuildContext context) {
    final f = family;
    final k = f.kid(childId)!;
    final d = f.kidsData;
    final today = f.familyToday();
    final c = d.todayCount(k.id, today);
    final streak = d.streak(k.id, today);
    final scheme = Theme.of(context).colorScheme;
    final color = personColor(f, k.id);
    return SoftCard(
      onTap: () => _push(context, KidDetailScreen(family: f, childId: k.id)),
      padding: const EdgeInsets.all(16),
      child: Column(children: [
        Row(children: [
          PersonDot(family: f, id: k.id, size: 46),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(k.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              Text([ageText(k, today), if (streak > 0) '$streak-day streak', if (k.isProOn(today)) 'Pro'].where((x) => x.isNotEmpty).join(' · '),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
            ]),
          ),
          StarPill(d.balance(k.id)),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Text('Today’s missions', style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
          const Spacer(),
          Text('${c.done} of ${c.total}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
        ]),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: c.total == 0 ? 0 : c.done / c.total,
            minHeight: 7,
            color: color,
            backgroundColor: color.withValues(alpha: 0.15),
          ),
        ),
      ]),
    );
  }
}

class _ReviewRow extends StatelessWidget {
  const _ReviewRow({required this.family, required this.run});
  final FamilyController family;
  final MissionRun run;

  @override
  Widget build(BuildContext context) {
    final m = family.kidsData.mission(run.missionId);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: const IconBadge(Icons.photo_camera_outlined, size: 44),
      title: Text('${family.kid(run.childId)?.name ?? 'Child'}: ${m?.title ?? 'Mission'}', maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text('Photo sent ${timeOf(run.doneAt)} · +${m?.points ?? 0}'),
      trailing: const StatusPill('Review', color: FamliqColors.accent),
      onTap: () => _push(context, ReviewScreen(family: family, runId: run.id)),
    );
  }
}

class _RequestRow extends StatelessWidget {
  const _RequestRow({required this.family, required this.request, required this.busy, required this.onDecide});
  final FamilyController family;
  final RewardRequest request;
  final bool busy;
  final ValueChanged<bool> onDecide;

  @override
  Widget build(BuildContext context) {
    final f = family;
    final r = f.kidsData.reward(request.rewardId);
    final name = f.kid(request.childId)?.name ?? 'Child';
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: IconBadge(rewardIcon(r?.icon ?? 'gift'), color: FamliqColors.warning, size: 44),
      title: Text('$name: ${r?.title ?? 'Reward'}', maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text('Costs ${request.cost} pts · has ${f.kidsData.balance(request.childId)}'),
      trailing: const StatusPill('Request', color: FamliqColors.warning),
      onTap: () => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (sheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
            child: RequestCard(
              family: f,
              request: request,
              busy: busy,
              onDecide: (yes) {
                Navigator.of(sheet).pop();
                onDecide(yes);
              },
            ),
          ),
        ),
      ),
    );
  }
}

// ── KD2 One child ─────────────────────────────────────────────────────────

class KidDetailScreen extends StatefulWidget {
  const KidDetailScreen({super.key, required this.family, required this.childId});
  final FamilyController family;
  final String childId;

  @override
  State<KidDetailScreen> createState() => _KidDetailScreenState();
}

class _KidDetailScreenState extends State<KidDetailScreen> {
  int _tab = 0;
  bool _busy = false;
  FamilyController get f => widget.family;

  Future<void> _tick(KidMission m) async {
    final name = f.kid(m.childId)?.name ?? 'them';
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text('Mark “${m.title}” done?'),
        content: Text('$name gets ${m.points} points now.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialog).pop(false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.of(dialog).pop(true), child: const Text('Mark done')),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    await guarded(context, setBusy: (b) => setState(() => _busy = b), () => f.markMissionDone(m, f.familyToday()));
  }

  Future<void> _more(BuildContext context) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.add_task_rounded), title: const Text('New mission'), onTap: () => Navigator.of(sheet).pop('mission')),
          ListTile(leading: const Icon(Icons.favorite_border_rounded), title: const Text('Encourage'), onTap: () => Navigator.of(sheet).pop('cheer')),
          ListTile(leading: const Icon(Icons.history_rounded), title: const Text('Activity'), onTap: () => Navigator.of(sheet).pop('activity')),
          ListTile(leading: const Icon(Icons.child_care_rounded), title: const Text('Kids mode on this phone'), onTap: () => Navigator.of(sheet).pop('kidsmode')),
        ]),
      ),
    );
    if (!context.mounted) return;
    switch (choice) {
      case 'mission':
        await openMissionEditor(context, f, childId: widget.childId);
      case 'cheer':
        await _push(context, EncourageScreen(family: f, childId: widget.childId), dialog: true);
      case 'activity':
        await _push(context, KidActivityScreen(family: f, childId: widget.childId));
      case 'kidsmode':
        await openKidsMode(context, f, childId: widget.childId);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: f,
        builder: (context, _) {
          final k = f.kid(widget.childId);
          if (k == null) return const Scaffold(appBar: SubPageBar(title: ''), body: Center(child: Text('Child not found')));
          final d = f.kidsData;
          final today = f.familyToday();
          final scheme = Theme.of(context).colorScheme;
          final streak = d.streak(k.id, today);
          final q = QuietTime.fromJson(k.quiet);
          final saving = d.savingFor(k.id);
          final devices = d.devices.where((x) => x.childId == k.id).length;
          final monday = today.subtract(Duration(days: today.weekday - 1));
          final rewardsGot = d.requests.where((r) => r.childId == k.id && r.status == 'approved').length;
          final List<Widget> rows;
          if (_tab == 0) {
            rows = [for (final x in d.today(k.id, today)) _missionRow(x.mission, x.run)];
          } else if (_tab == 1) {
            final week = d.runs.where((r) => r.childId == k.id && !r.onDate.isBefore(monday)).toList()
              ..sort((a, b) => b.onDate.compareTo(a.onDate));
            rows = [
              for (final r in week)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                  leading: KidIcon(missionIcon(d.mission(r.missionId)?.title ?? ''), color: missionColor(d.mission(r.missionId)?.title ?? ''), size: 40),
                  title: Text(d.mission(r.missionId)?.title ?? 'Mission', maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text('${const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][r.onDate.weekday - 1]} · +${r.points}'),
                  trailing: _statusPill(r),
                  onTap: r.status == RunStatus.review ? () => _push(context, ReviewScreen(family: f, runId: r.id)) : null,
                ),
            ];
          } else {
            rows = [
              for (final m in d.missionsOf(k.id))
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                  leading: KidIcon(missionIcon(m.title), color: missionColor(m.title), size: 40),
                  title: Text(m.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text([daysLabel(m.days, m.dueOn), '+${m.points}', if (m.needsPhoto) 'photo'].join(' · ')),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => openMissionEditor(context, f, mission: m),
                ),
            ];
          }
          return Scaffold(
            appBar: SubPageBar(
              title: '',
              action: RoundIconButton(icon: Icons.more_horiz_rounded, tooltip: 'More', onPressed: () => _more(context)),
            ),
            body: RefreshIndicator(
              onRefresh: f.load,
              child: PageBody(children: [
                Row(children: [
                  PersonDot(family: f, id: k.id, size: 52),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(k.name, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.4)),
                      Text('$streak-day streak · Level ${d.level(k.id)}', style: TextStyle(color: scheme.onSurfaceVariant)),
                    ]),
                  ),
                  StarPill(d.balance(k.id)),
                ]),
                const SizedBox(height: 16),
                Row(children: [
                  Expanded(child: _Stat(icon: Icons.check_rounded, color: FamliqColors.success, value: '${d.doneThisWeek(k.id, today)}', label: 'This week')),
                  const SizedBox(width: 10),
                  Expanded(child: _Stat(icon: Icons.star_outline_rounded, color: FamliqColors.warning, value: '${d.earned(k.id)}', label: 'Earned')),
                  const SizedBox(width: 10),
                  Expanded(child: _Stat(icon: Icons.card_giftcard_rounded, color: FamliqColors.accent, value: '$rewardsGot', label: 'Rewards')),
                ]),
                const SizedBox(height: 16),
                Segmented(labels: const ['Today', 'Week', 'All'], index: _tab, onChanged: (i) => setState(() => _tab = i)),
                const SizedBox(height: 12),
                if (rows.isEmpty)
                  SoftCard(
                    padding: const EdgeInsets.all(16),
                    child: Row(children: [
                      Expanded(
                        child: Text(_tab == 2 ? 'No missions yet.' : 'Nothing here yet.', style: TextStyle(color: scheme.onSurfaceVariant)),
                      ),
                      TextButton(onPressed: () => openMissionEditor(context, f, childId: k.id), child: const Text('Add mission')),
                    ]),
                  )
                else
                  listCard(rows, indent: 72),
                if (saving != null) ...[
                  const SizedBox(height: 12),
                  SoftCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Icon(rewardIcon(saving.icon), color: rewardColor(saving.icon)),
                        const SizedBox(width: 10),
                        Expanded(child: Text('Saving for: ${saving.title}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600))),
                      ]),
                      const SizedBox(height: 4),
                      Text('${d.balance(k.id)} of ${saving.cost} pts', style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: (d.balance(k.id) / (saving.cost == 0 ? 1 : saving.cost)).clamp(0.0, 1.0),
                          minHeight: 7,
                          color: FamliqColors.accent,
                          backgroundColor: scheme.outlineVariant,
                        ),
                      ),
                    ]),
                  ),
                ],
                const SizedBox(height: 12),
                MenuGroup(children: [
                  MenuRow(
                    icon: Icons.dark_mode_outlined,
                    title: 'Quiet time',
                    value: q.lock ? '${clock12(q.school.$1)} – ${clock12(q.school.$2)}' : 'Off',
                    onTap: () => _push(context, QuietTimeScreen(family: f, childId: k.id)),
                  ),
                  MenuRow(
                    icon: Icons.tune_rounded,
                    color: FamliqColors.teal,
                    title: 'App mode',
                    value: k.isProOn(today) ? 'Pro' : (k.proOn != null ? 'Play → Pro' : 'Play'),
                    onTap: () => _push(context, MoveToProScreen(family: f, childId: k.id)),
                  ),
                  MenuRow(
                    icon: Icons.phone_android_rounded,
                    color: FamliqColors.info,
                    title: 'Kid’s phone',
                    value: devices == 0 ? 'Not set up' : '$devices linked',
                    onTap: () => _push(context, KidPhoneScreen(family: f, childId: k.id)),
                  ),
                  MenuRow(
                    icon: Icons.history_rounded,
                    color: FamliqColors.warning,
                    title: 'Activity',
                    subtitle: 'Tasks, requests and cheers',
                    onTap: () => _push(context, KidActivityScreen(family: f, childId: k.id)),
                  ),
                  MenuRow(
                    icon: Icons.favorite_border_rounded,
                    color: FamliqColors.danger,
                    title: 'Encourage ${k.name}',
                    onTap: () => _push(context, EncourageScreen(family: f, childId: k.id), dialog: true),
                  ),
                ]),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => openKidsMode(context, f, childId: k.id),
                  icon: const Icon(Icons.child_care_rounded),
                  label: Text('Hand this phone to ${k.name}'),
                ),
              ]),
            ),
          );
        },
      );

  Widget _missionRow(KidMission m, MissionRun? r) {
    final state = runState(r);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      leading: KidIcon(missionIcon(m.title), color: missionColor(m.title), size: 40),
      title: Text(m.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text([daysLabel(m.days, m.dueOn), '+${m.points}', if (m.needsPhoto && state == 'todo') 'photo needed'].join(' · ')),
      trailing: state == 'todo'
          ? IconButton(
              tooltip: 'Mark done',
              onPressed: _busy ? null : () => _tick(m),
              icon: const Icon(Icons.radio_button_unchecked_rounded),
            )
          : _statusPill(r!),
      onTap: state == 'review' ? () => _push(context, ReviewScreen(family: f, runId: r!.id)) : () => openMissionEditor(context, f, mission: m),
    );
  }

  Widget _statusPill(MissionRun r) => switch (r.status) {
        RunStatus.approved => const Icon(Icons.check_circle_rounded, color: FamliqColors.success),
        RunStatus.review => const StatusPill('To review', color: FamliqColors.accent),
        RunStatus.redo => const StatusPill('Redo', color: FamliqColors.warning),
      };
}

class _Stat extends StatelessWidget {
  const _Stat({required this.icon, required this.color, required this.value, required this.label});
  final IconData icon;
  final Color color;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => SoftCard(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          IconBadge(icon, color: color, size: 34),
          const SizedBox(height: 8),
          Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          Text(label, style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ]),
      );
}

// ── KD20 Activity ─────────────────────────────────────────────────────────

class KidActivityScreen extends StatefulWidget {
  const KidActivityScreen({super.key, required this.family, required this.childId});
  final FamilyController family;
  final String childId;

  @override
  State<KidActivityScreen> createState() => _KidActivityScreenState();
}

class _KidActivityScreenState extends State<KidActivityScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final f = widget.family;
    final k = f.kid(widget.childId);
    final d = f.kidsData;
    final scheme = Theme.of(context).colorScheme;
    String day(DateTime t) => '${t.day} ${const ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][t.month - 1]}';
    final List<Widget> rows;
    if (_tab == 0) {
      final runs = d.runs.where((r) => r.childId == widget.childId).toList()..sort((a, b) => b.onDate.compareTo(a.onDate));
      rows = [
        for (final r in runs.take(60))
          ListTile(
            title: Text(d.mission(r.missionId)?.title ?? 'Mission', maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text('${day(r.onDate)}${r.doneAt == null ? '' : ' · ${timeOf(r.doneAt)}'} · +${r.points}'),
            trailing: StatusPill(
              switch (r.status) { RunStatus.approved => 'Done', RunStatus.review => 'To review', RunStatus.redo => 'Redo' },
              color: switch (r.status) {
                RunStatus.approved => FamliqColors.success,
                RunStatus.review => FamliqColors.accent,
                RunStatus.redo => FamliqColors.warning,
              },
            ),
          ),
      ];
    } else if (_tab == 1) {
      final reqs = d.requests.where((r) => r.childId == widget.childId).toList()
        ..sort((a, b) => (b.createdAt ?? DateTime(2000)).compareTo(a.createdAt ?? DateTime(2000)));
      rows = [
        for (final q in reqs)
          ListTile(
            leading: Icon(rewardIcon(d.reward(q.rewardId)?.icon ?? 'gift'), color: rewardColor(d.reward(q.rewardId)?.icon ?? 'gift')),
            title: Text(d.reward(q.rewardId)?.title ?? 'Reward', maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text('${q.cost} pts${q.createdAt == null ? '' : ' · ${day(q.createdAt!.toLocal())}'}'),
            trailing: StatusPill(
              q.status == 'pending' ? 'Waiting' : (q.status == 'approved' ? 'Approved' : 'Not today'),
              color: q.status == 'pending' ? FamliqColors.warning : (q.status == 'approved' ? FamliqColors.success : FamliqColors.muted),
            ),
          ),
      ];
    } else {
      final cheers = d.cheers.where((c) => c.childId == widget.childId).toList()
        ..sort((a, b) => (b.createdAt ?? DateTime(2000)).compareTo(a.createdAt ?? DateTime(2000)));
      rows = [
        for (final c in cheers)
          ListTile(
            leading: Icon(badgeIcon(c.badge), color: badgeColor(c.badge)),
            title: Text(c.note ?? cheerBadges[c.badge]?.$1 ?? 'Cheer', maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle: Text([if (c.fromUser != null) f.nameFor(c.fromUser!), if (c.points > 0) '+${c.points}', if (c.seenAt != null) 'seen'].join(' · ')),
          ),
      ];
    }
    return Scaffold(
      appBar: SubPageBar(title: '${k?.name ?? 'Kid'}’s activity'),
      body: PageBody(children: [
        if (k != null)
          Row(children: [
            PersonDot(family: f, id: k.id, size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(k.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                Text('${k.isProOn(f.familyToday()) ? 'Pro' : 'Play'} mode · Level ${d.level(k.id)}', style: TextStyle(color: scheme.onSurfaceVariant)),
              ]),
            ),
          ]),
        const SizedBox(height: 14),
        Segmented(labels: const ['Tasks', 'Requests', 'Cheers'], index: _tab, onChanged: (i) => setState(() => _tab = i)),
        const SizedBox(height: 12),
        if (rows.isEmpty)
          Text('Nothing yet.', style: TextStyle(color: scheme.onSurfaceVariant))
        else
          listCard(rows, indent: 16),
      ]),
    );
  }
}

/// Home card: kids' progress today and what needs a parent.
class KidsHomeCard extends StatelessWidget {
  const KidsHomeCard({super.key, required this.family, required this.onTap});
  final FamilyController family;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final f = family;
    final d = f.kidsData;
    final today = f.familyToday();
    final scheme = Theme.of(context).colorScheme;
    final waiting = f.kidsWaiting;
    return SoftCard(
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const IconBadge(Icons.emoji_events_outlined, color: kidOrange, size: 40),
          const SizedBox(width: 12),
          const Expanded(child: Text('Kids & missions', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
          if (waiting > 0) StatusPill('$waiting to check', color: FamliqColors.accent),
        ]),
        const SizedBox(height: 12),
        for (final k in f.kids) ...[
          Row(children: [
            SizedBox(width: 80, child: Text(k.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600))),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: d.todayCount(k.id, today).total == 0 ? 0 : d.todayCount(k.id, today).done / d.todayCount(k.id, today).total,
                  minHeight: 7,
                  color: personColor(f, k.id),
                  backgroundColor: scheme.outlineVariant,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text('${d.todayCount(k.id, today).done}/${d.todayCount(k.id, today).total}', style: const TextStyle(fontSize: 13)),
          ]),
          const SizedBox(height: 8),
        ],
      ]),
    );
  }
}
