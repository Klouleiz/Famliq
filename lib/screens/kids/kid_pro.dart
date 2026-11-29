import 'package:flutter/material.dart';

import '../../data/kids.dart';
import '../../data/school.dart';
import '../../state/kid_session.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../school/school_widgets.dart' show subjectIcon, subjectColor, dayDate;
import 'hugi.dart';
import 'kid_play.dart';
import 'kid_widgets.dart';

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

/// LV badge used across Pro.
class LevelBadge extends StatelessWidget {
  const LevelBadge(this.level, {super.key, this.size = 40});
  final int level;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: FamliqColors.accent, borderRadius: BorderRadius.circular(size * 0.28)),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text('LV', style: TextStyle(color: Colors.white70, fontSize: size * 0.22, fontWeight: FontWeight.w700, height: 1)),
          Text('$level', style: TextStyle(color: Colors.white, fontSize: size * 0.42, fontWeight: FontWeight.w800, height: 1.05)),
        ]),
      );
}

class XpChip extends StatelessWidget {
  const XpChip(this.xp, {super.key, this.faded = false});
  final int xp;
  final bool faded;

  @override
  Widget build(BuildContext context) => Opacity(
        opacity: faded ? 0.5 : 1,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(color: FamliqColors.teal.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.bolt_rounded, size: 13, color: FamliqColors.teal),
            Text('+$xp XP', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: FamliqColors.teal)),
          ]),
        ),
      );
}

// ── KP1 Home ──────────────────────────────────────────────────────────────

class ProHomeTab extends StatelessWidget {
  const ProHomeTab({super.key, required this.session, required this.onOpenTab});
  final KidSession session;
  final ValueChanged<int> onOpenTab;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final today = s.today();
    final list = s.todayMissions();
    final done = list.length - list.where((x) => {'todo', 'redo'}.contains(runState(x.run))).length;
    final earned = s.data.earned(s.child.id);
    final challenge = s.data.activeChallenge(today);
    final next = nextUp(s);
    final scheme = Theme.of(context).colorScheme;
    return ListView(padding: const EdgeInsets.fromLTRB(18, 12, 18, 24), children: [
      Row(children: [
        Expanded(
          child: Text('${_days[today.weekday - 1]}, ${today.day} ${_months[today.month - 1]}',
              style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
        ),
        StarPill(s.points),
      ]),
      const SizedBox(height: 12),
      SoftCard(
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => LevelScreen(session: s))),
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          Row(children: [
            const Icon(Icons.face_rounded, color: FamliqColors.info, size: 30),
            const SizedBox(width: 10),
            Expanded(
              child: Text('Hey ${s.name}',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            ),
            Text('${earned % 100} / 100 XP', style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant)),
            const SizedBox(width: 10),
            LevelBadge(s.level),
          ]),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: s.data.levelProgress(s.child.id),
              minHeight: 7,
              color: FamliqColors.teal,
              backgroundColor: scheme.outlineVariant,
            ),
          ),
        ]),
      ),
      if (next != null) ...[
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: FamliqColors.accent, borderRadius: BorderRadius.circular(22)),
          child: Row(children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
              child: Icon(next.icon, color: Colors.white),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(next.when, style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.4)),
                Text(next.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700)),
              ]),
            ),
          ]),
        ),
      ],
      const SizedBox(height: 20),
      Row(children: [
        const Expanded(child: Text('Today', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.4))),
        Text('$done of ${list.length} · ${s.streak}-day streak', style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
      ]),
      const SizedBox(height: 10),
      if (list.isEmpty)
        SoftCard(padding: const EdgeInsets.all(18), child: Text('Nothing set for today. Enjoy it!', style: TextStyle(color: scheme.onSurfaceVariant)))
      else
        SoftCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(children: [
            for (var i = 0; i < list.length; i++) ...[
              if (i > 0) const Divider(indent: 56, endIndent: 16),
              ProTaskRow(session: s, mission: list[i].mission, run: list[i].run),
            ],
          ]),
        ),
      if (challenge != null) ...[const SizedBox(height: 14), ChallengeStrip(session: s, challenge: challenge)],
      for (final x in list.where((x) => x.run?.status == RunStatus.redo)) ...[
        const SizedBox(height: 14),
        RedoCard(session: s, mission: x.mission, run: x.run!),
      ],
    ]);
  }
}

class ProTaskRow extends StatelessWidget {
  const ProTaskRow({super.key, required this.session, required this.mission, required this.run});
  final KidSession session;
  final KidMission mission;
  final MissionRun? run;

  @override
  Widget build(BuildContext context) {
    final state = runState(run);
    final done = state == 'done';
    final scheme = Theme.of(context).colorScheme;
    final sub = switch (state) {
      'done' => 'Done',
      'review' => 'Photo sent · waiting',
      'redo' => 'Try again',
      _ => [
          if (mission.needsPhoto) 'Photo needed',
          if (mission.dueTime != null) 'by ${clock12(mission.dueTime!)}',
          if (!mission.needsPhoto && mission.dueTime == null) daysLabel(mission.days, mission.dueOn),
        ].join(' · '),
    };
    return InkWell(
      onTap: () => openMission(context, session, mission),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Row(children: [
          if (done)
            const Icon(Icons.check_box_rounded, color: FamliqColors.success, size: 28)
          else if (state == 'review')
            const Icon(Icons.hourglass_bottom_rounded, color: FamliqColors.warning, size: 26)
          else
            Icon(Icons.check_box_outline_blank_rounded, color: scheme.onSurfaceVariant, size: 28),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(mission.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                    decoration: done ? TextDecoration.lineThrough : null,
                    color: done ? scheme.onSurfaceVariant : null,
                  )),
              if (sub.isNotEmpty)
                Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant)),
            ]),
          ),
          XpChip(mission.points, faded: done),
        ]),
      ),
    );
  }
}

/// What's next: an exam soon, or homework due.
({IconData icon, String when, String title})? nextUp(KidSession s) {
  final today = s.today();
  final exams = s.school.exams.where((e) => !e.examOn.isBefore(today) && e.examOn.difference(today).inDays <= 7).toList()
    ..sort((a, b) => a.examOn.compareTo(b.examOn));
  final hw = s.school.homework.where((h) => !h.done && !h.dueOn.isBefore(today)).toList()..sort((a, b) => a.dueOn.compareTo(b.dueOn));
  if (exams.isNotEmpty) {
    final e = exams.first;
    final subject = s.school.subject(e.subjectId)?.name;
    return (
      icon: Icons.bar_chart_rounded,
      when: 'NEXT · EXAM ${examCountdown(e.examOn, today).toUpperCase()}',
      title: [if (subject != null) subject, e.topic].join(' — '),
    );
  }
  if (hw.isNotEmpty) {
    final h = hw.first;
    return (icon: Icons.assignment_outlined, when: 'NEXT · DUE ${homeworkDue(h, today).toUpperCase()}', title: h.title);
  }
  return null;
}

// ── KP3 School ────────────────────────────────────────────────────────────

class ProSchoolTab extends StatelessWidget {
  const ProSchoolTab({super.key, required this.session});
  final KidSession session;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final today = s.today();
    final scheme = Theme.of(context).colorScheme;
    final exams = s.school.exams.where((e) => !e.examOn.isBefore(today)).toList()..sort((a, b) => a.examOn.compareTo(b.examOn));
    final hw = s.school.homework.where((h) => !h.done).toList()..sort((a, b) => a.dueOn.compareTo(b.dueOn));
    final classes = s.school.timetable?.slots.where((x) => x.day == today.weekday).toList() ?? const <TimetableSlot>[];
    return ListView(padding: const EdgeInsets.fromLTRB(18, 12, 18, 24), children: [
      Row(children: [
        const Expanded(child: Text('School', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.5))),
        Hugi(size: 40, mood: HugiMood.happy),
      ]),
      const SizedBox(height: 14),
      if (exams.isEmpty && hw.isEmpty && classes.isEmpty)
        SoftCard(
          padding: const EdgeInsets.all(20),
          child: Text('When ${s.parentWord()} add homework and exams, you’ll see them here.',
              style: TextStyle(color: scheme.onSurfaceVariant)),
        ),
      for (final e in exams.take(2)) ...[
        _ExamCard(session: s, exam: e),
        const SizedBox(height: 12),
      ],
      if (hw.isNotEmpty) ...[
        GroupHeading('Homework', trailing: Text('${hw.length}', style: const TextStyle(color: FamliqColors.accent, fontWeight: FontWeight.w700))),
        SoftCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(children: [
            for (var i = 0; i < hw.length; i++) ...[
              if (i > 0) const Divider(indent: 70, endIndent: 16),
              _HomeworkRow(session: s, homework: hw[i]),
            ],
          ]),
        ),
      ],
      if (classes.isNotEmpty) ...[
        const GroupHeading('Classes today'),
        SoftCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(children: [
            for (final c in classes)
              ListTile(
                leading: Text(clock12(c.time), style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
                title: Text(s.school.subject(c.subjectId)?.name ?? 'Class', maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: c.room == null ? null : Text(c.room!),
              ),
          ]),
        ),
      ],
    ]);
  }
}

class _ExamCard extends StatelessWidget {
  const _ExamCard({required this.session, required this.exam});
  final KidSession session;
  final Exam exam;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final subject = s.school.subject(exam.subjectId);
    final color = subject == null ? FamliqColors.accent : subjectColor(subject.kind);
    final done = exam.prep.where((p) => p.done).length;
    final total = exam.prep.length;
    return SoftCard(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          KidIcon(subject == null ? Icons.bar_chart_rounded : subjectIcon(subject.kind), color: color, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Exam · ${examCountdown(exam.examOn, s.today())}',
                  style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.onSurfaceVariant)),
              Text([if (subject != null) subject.name, exam.topic].join(' — '),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            ]),
          ),
          if (total > 0) Text('${(done * 100 / total).round()}%', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: color)),
        ]),
        if (total > 0) ...[
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(value: done / total, minHeight: 7, color: color, backgroundColor: color.withValues(alpha: 0.15)),
          ),
          const SizedBox(height: 6),
          Text('$done of $total prep sessions done',
              style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ],
      ]),
    );
  }
}

class _HomeworkRow extends StatelessWidget {
  const _HomeworkRow({required this.session, required this.homework});
  final KidSession session;
  final Homework homework;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final h = homework;
    final subject = s.school.subject(h.subjectId);
    final color = subject == null ? FamliqColors.teal : subjectColor(subject.kind);
    final due = homeworkDue(h, s.today());
    final urgent = due == 'Today' || due == 'Tomorrow' || due == 'Overdue';
    return InkWell(
      onTap: () => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (sheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 0, 22, 20),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(h.title, style: Theme.of(sheet).textTheme.titleLarge),
              Text([if (subject != null) subject.name, 'due ${dayDate(h.dueOn)}'].join(' · '),
                  style: TextStyle(color: Theme.of(sheet).colorScheme.onSurfaceVariant)),
              if ((h.details ?? '').isNotEmpty) ...[const SizedBox(height: 12), Text(h.details!)],
              if (h.steps.isNotEmpty) ...[
                const SizedBox(height: 12),
                for (final st in h.steps)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(children: [
                      Icon(st.done ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                          color: st.done ? FamliqColors.success : null),
                      const SizedBox(width: 10),
                      Expanded(child: Text(st.text)),
                    ]),
                  ),
              ],
              const SizedBox(height: 12),
              Text('Done? Tell ${s.parentWord()} so they can tick it off.',
                  style: TextStyle(fontSize: 13, color: Theme.of(sheet).colorScheme.onSurfaceVariant)),
            ]),
          ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Row(children: [
          KidIcon(subject == null ? Icons.assignment_outlined : subjectIcon(subject.kind), color: color, size: 42),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(h.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600)),
              Text([if (subject != null) subject.name, if (h.minutes != null) '${h.minutes} min'].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ]),
          ),
          StatusPill(due, color: urgent ? FamliqColors.danger : FamliqColors.muted),
        ]),
      ),
    );
  }
}

// ── KP11 My space ─────────────────────────────────────────────────────────

class ProSpaceTab extends StatelessWidget {
  const ProSpaceTab({super.key, required this.session});
  final KidSession session;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final cheers = s.data.cheers.where((c) => c.childId == s.child.id).length;
    final challenge = s.data.activeChallenge(s.today());
    final saving = s.data.savingFor(s.child.id);
    void push(Widget w) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => w));
    return ListView(padding: const EdgeInsets.fromLTRB(18, 12, 18, 24), children: [
      const Text('My space', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
      const SizedBox(height: 14),
      GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 1.1,
        children: [
          SpaceTile(
            icon: Icons.card_giftcard_rounded,
            color: FamliqColors.warning,
            title: 'Rewards',
            sub: '${s.points} points',
            onTap: () => push(ProRewardsScreen(session: s)),
          ),
          SpaceTile(
            icon: Icons.flag_outlined,
            color: FamliqColors.success,
            title: 'My goal',
            sub: saving == null ? 'Pick a reward' : saving.title,
            onTap: () => push(ProRewardsScreen(session: s)),
          ),
          SpaceTile(
            icon: Icons.favorite_border_rounded,
            color: FamliqColors.danger,
            title: 'From parents',
            sub: cheers == 0 ? 'Nothing yet' : '$cheers new and old',
            onTap: () => push(CheersScreen(session: s)),
          ),
          SpaceTile(
            icon: Icons.groups_2_outlined,
            color: kidOrange,
            title: 'Family challenge',
            sub: challenge == null ? 'None right now' : challenge.reward ?? challenge.title,
            onTap: challenge == null ? null : () => push(TeamScreen(session: s, challengeId: challenge.id)),
          ),
        ],
      ),
      const SizedBox(height: 14),
      MenuGroup(children: [
        MenuRow(
          icon: Icons.visibility_outlined,
          color: FamliqColors.accent,
          title: 'What parents see',
          subtitle: 'Famliq is a family app',
          onTap: () => push(WhatParentsSeeScreen(session: s)),
        ),
      ]),
    ]);
  }
}

/// KP7 — rewards with Ask buttons.
class ProRewardsScreen extends StatelessWidget {
  const ProRewardsScreen({super.key, required this.session});
  final KidSession session;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: session,
        builder: (context, _) {
          final s = session;
          final rewards = s.rewards();
          final saving = s.data.savingFor(s.child.id);
          return Scaffold(
            appBar: SubPageBar(title: 'Rewards', action: StarPill(s.points)),
            body: PageBody(children: [
              if (saving != null) ...[
                SoftCard(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      KidIcon(rewardIcon(saving.icon), color: rewardColor(saving.icon), size: 40),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(saving.title,
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                      ),
                      Text('${(s.points * 100 / (saving.cost == 0 ? 1 : saving.cost)).clamp(0, 100).round()}%',
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                    ]),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: saving.cost == 0 ? 1 : (s.points / saving.cost).clamp(0.0, 1.0),
                        minHeight: 7,
                        color: kidOrange,
                        backgroundColor: kidOrange.withValues(alpha: 0.15),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text('${saving.cost - s.points} points to go — about ${((saving.cost - s.points) / 70).ceil()} weeks of tasks',
                        style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                  ]),
                ),
                const SizedBox(height: 14),
              ],
              if (rewards.isEmpty)
                Text('No rewards yet. Ask ${s.parentWord()} to add some.')
              else
                SoftCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(children: [
                    for (var i = 0; i < rewards.length; i++) ...[
                      if (i > 0) const Divider(indent: 70, endIndent: 16),
                      ListTile(
                        leading: KidIcon(rewardIcon(rewards[i].icon), color: rewardColor(rewards[i].icon), size: 40),
                        title: Text(rewards[i].title, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text('${rewards[i].cost} points'),
                        trailing: s.asked(rewards[i])
                            ? const StatusPill('Waiting', color: FamliqColors.warning)
                            : TextButton(onPressed: () => showAskSheet(context, s, rewards[i]), child: const Text('Ask')),
                        onTap: () => showAskSheet(context, s, rewards[i]),
                      ),
                    ],
                  ]),
                ),
              const SizedBox(height: 10),
              Text('Points come off when ${s.parentWord()} says yes',
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ]),
          );
        },
      );
}

// ── KP5 Level & XP ────────────────────────────────────────────────────────

class LevelScreen extends StatelessWidget {
  const LevelScreen({super.key, required this.session});
  final KidSession session;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final earned = s.data.earned(s.child.id);
    final today = s.today();
    final monday = today.subtract(Duration(days: today.weekday - 1));
    final week = s.data.points.where((p) => p.childId == s.child.id && p.delta > 0 && p.reason != 'adjust' && p.createdAt != null &&
        !p.createdAt!.isBefore(monday)).toList()
      ..sort((a, b) => b.createdAt!.compareTo(a.createdAt!));
    final missions = s.data.runs.where((r) => r.childId == s.child.id && r.status == RunStatus.approved).length;
    final challenges = s.data.challenges.where((c) => c.people.contains(s.child.id)).length;
    String label(PointEntry p) {
      if (p.reason == 'mission') {
        final run = s.data.run(p.ref ?? '');
        return s.data.mission(run?.missionId ?? '')?.title ?? 'Task';
      }
      if (p.reason == 'cheer') return 'Cheer from family';
      if (p.reason == 'challenge') return 'Family challenge';
      return p.note ?? 'Bonus';
    }

    return Scaffold(
      appBar: SubPageBar(title: 'Level ${s.level}'),
      body: PageBody(children: [
        Center(child: LevelBadge(s.level, size: 92)),
        const SizedBox(height: 14),
        Text(levelName(s.level), textAlign: TextAlign.center, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
        Text('${100 - earned % 100} XP to Level ${s.level + 1}',
            textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
              value: s.data.levelProgress(s.child.id), minHeight: 8, color: FamliqColors.teal, backgroundColor: Theme.of(context).colorScheme.outlineVariant),
        ),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: StatTile(value: '$earned', label: 'Total XP', color: FamliqColors.info)),
          const SizedBox(width: 10),
          Expanded(child: StatTile(value: '$challenges', label: 'Challenges', color: FamliqColors.warning)),
          const SizedBox(width: 10),
          Expanded(child: StatTile(value: '$missions', label: 'Tasks', color: FamliqColors.success)),
        ]),
        GroupHeading('This week',
            trailing: Text('+${week.fold(0, (sum, p) => sum + p.delta)} XP',
                style: const TextStyle(color: FamliqColors.teal, fontWeight: FontWeight.w700))),
        if (week.isEmpty)
          Text('Finish a task to earn XP this week.', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))
        else
          SoftCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(children: [
              for (final p in week.take(8))
                ListTile(
                  title: Text(label(p), maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(_days[p.createdAt!.toLocal().weekday - 1]),
                  trailing: XpChip(p.delta),
                ),
            ]),
          ),
      ]),
    );
  }
}

// ── KP9 Me ────────────────────────────────────────────────────────────────

class ProMeTab extends StatelessWidget {
  const ProMeTab({super.key, required this.session, required this.onGrownUp});
  final KidSession session;
  final Future<void> Function(BuildContext context) onGrownUp;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final earned = earnedBadges(s.data, s.child.id, s.today());
    void push(Widget w) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => w));
    return ListView(padding: const EdgeInsets.fromLTRB(18, 12, 18, 24), children: [
      Row(children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(color: FamliqColors.warning.withValues(alpha: 0.14), shape: BoxShape.circle),
          child: const Icon(Icons.face_rounded, color: FamliqColors.warning, size: 32),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(s.name, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
            Text('Level ${s.level} · ${levelName(s.level)}', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ]),
        ),
        LevelBadge(s.level, size: 46),
      ]),
      const SizedBox(height: 18),
      BadgeGrid(earned: earned),
      const SizedBox(height: 18),
      MenuGroup(children: [
        MenuRow(
          icon: Icons.bolt_rounded,
          color: FamliqColors.teal,
          title: 'Level & XP',
          subtitle: '${s.data.earned(s.child.id)} XP',
          onTap: () => push(LevelScreen(session: s)),
        ),
        MenuRow(
          icon: Icons.card_giftcard_rounded,
          color: FamliqColors.warning,
          title: 'Rewards',
          subtitle: '${s.points} points',
          onTap: () => push(ProRewardsScreen(session: s)),
        ),
        MenuRow(
          icon: Icons.local_fire_department_outlined,
          color: kidOrange,
          title: 'My streak',
          subtitle: '${s.streak} ${s.streak == 1 ? 'day' : 'days'}',
          onTap: () => push(StreakScreen(session: s)),
        ),
        MenuRow(
          icon: Icons.groups_2_outlined,
          color: FamliqColors.success,
          title: 'My family',
          subtitle: s.profile.familyName,
          onTap: () => showFamilySheet(context, s),
        ),
        MenuRow(
          icon: Icons.visibility_outlined,
          color: FamliqColors.accent,
          title: 'What parents see',
          onTap: () => push(WhatParentsSeeScreen(session: s)),
        ),
        MenuRow(
          icon: Icons.lock_outline_rounded,
          color: FamliqColors.muted,
          title: 'For grown-ups',
          subtitle: s.onParentPhone ? 'Leave Kids mode' : 'This phone’s settings',
          onTap: () => onGrownUp(context),
        ),
      ]),
    ]);
  }
}

/// KP21 — being open about what parents can see.
class WhatParentsSeeScreen extends StatelessWidget {
  const WhatParentsSeeScreen({super.key, required this.session});
  final KidSession session;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const SubPageBar(title: 'What parents see'),
        body: PageBody(children: [
          Text('Famliq is a family app. ${session.parentWord()} can see everything here, so they can help and keep you safe.',
              style: TextStyle(fontSize: 15.5, height: 1.4, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          const SizedBox(height: 16),
          const MenuGroup(children: [
            MenuRow(icon: Icons.task_alt_rounded, title: 'Tasks and photos', subtitle: 'What you finish and the photos you send', trailing: Icon(Icons.visibility_outlined)),
            MenuRow(
                icon: Icons.card_giftcard_rounded,
                color: FamliqColors.danger,
                title: 'Rewards you ask for',
                trailing: Icon(Icons.visibility_outlined)),
            MenuRow(
                icon: Icons.bolt_rounded,
                color: FamliqColors.teal,
                title: 'Points, streaks and levels',
                trailing: Icon(Icons.visibility_outlined)),
            MenuRow(
                icon: Icons.school_outlined,
                color: FamliqColors.info,
                title: 'School',
                subtitle: 'Homework and exams they add',
                trailing: Icon(Icons.visibility_outlined)),
          ]),
          const SizedBox(height: 16),
          HugiSays('If something is bothering you, talk to ${session.parentWord()}. They’re on your team.'),
        ]),
      );
}

/// KP24 — Welcome to Pro (first open after moving up).
class ProWelcomeScreen extends StatelessWidget {
  const ProWelcomeScreen({super.key, required this.session});
  final KidSession session;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final earned = s.data.earned(s.child.id);
    final scheme = Theme.of(context).colorScheme;
    Widget step(int n, String title, String sub) => ListTile(
          leading: CircleAvatar(
              radius: 15, backgroundColor: scheme.secondaryContainer, child: Text('$n', style: const TextStyle(fontWeight: FontWeight.w700))),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(sub),
        );
    return Scaffold(
      body: SafeArea(
        child: PageBody(children: [
          const SizedBox(height: 10),
          Row(children: [
            const Icon(Icons.face_rounded, color: FamliqColors.info, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Welcome to Pro', style: TextStyle(color: scheme.onSurfaceVariant)),
                Text('Hi ${s.name}', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
              ]),
            ),
            LevelBadge(s.level, size: 48),
          ]),
          const SizedBox(height: 16),
          SoftCard(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Level ${s.level} · ${levelName(s.level)}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 8),
              LinearProgressIndicator(value: s.data.levelProgress(s.child.id), minHeight: 7, color: FamliqColors.teal),
              const SizedBox(height: 8),
              Text('Your level came with you, and your ${s.points} stars are now ${s.points} points. You have $earned XP so far.',
                  style: TextStyle(fontSize: 13.5, color: scheme.onSurfaceVariant)),
            ]),
          ),
          const GroupHeading('Quick tour'),
          SoftCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(children: [
              step(1, 'Home', 'Your day, tasks and what’s next'),
              step(2, 'School', 'Homework, exams and classes'),
              step(3, 'My space', 'Rewards, goals and cheers'),
              step(4, 'Famliq', 'Hugi lives in the purple button'),
            ]),
          ),
          const SizedBox(height: 22),
          KidButton(label: 'Let’s start', onPressed: () => Navigator.of(context).pop()),
        ]),
      ),
    );
  }
}
