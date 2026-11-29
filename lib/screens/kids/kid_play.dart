import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/kids.dart';
import '../../data/school.dart' show clock12, isoDate;
import '../../state/kid_session.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import 'hugi.dart';
import 'kid_app.dart';
import 'kid_widgets.dart';

String _unit(KidSession s) => s.isPro ? 'points' : 'stars';
String _first(KidSession s) => s.profile.adults.isEmpty ? 'Mum' : s.profile.adults.first.name;

/// Top of the Play tabs: the child, their streak and stars.
class KidTopBar extends StatelessWidget {
  const KidTopBar({super.key, required this.session, this.title});
  final KidSession session;
  final String? title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: FamliqColors.info.withValues(alpha: 0.12), shape: BoxShape.circle),
            child: const Icon(Icons.face_rounded, color: FamliqColors.info, size: 24),
          ),
          if (title != null) ...[
            const SizedBox(width: 12),
            Expanded(child: Text(title!, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.5))),
          ] else
            const Spacer(),
          StreakPill(session.streak),
          const SizedBox(width: 6),
          StarPill(session.points),
        ]),
      );
}

// ── KA1 Today ─────────────────────────────────────────────────────────────

class PlayTodayTab extends StatelessWidget {
  const PlayTodayTab({super.key, required this.session, required this.onOpenTab});
  final KidSession session;
  final ValueChanged<int> onOpenTab;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final list = s.todayMissions();
    final left = list.where((x) => {'todo', 'redo'}.contains(runState(x.run))).length;
    final done = list.length - left;
    final hour = s.now().hour;
    final hello = hour < 12 ? 'Good morning!' : (hour < 17 ? 'Good afternoon!' : 'Good evening!');
    final redo = [for (final x in list) if (x.run?.status == RunStatus.redo) x];
    final challenge = s.data.activeChallenge(s.today());
    final String line;
    String? hl;
    if (list.isEmpty) {
      line = '$hello No missions today — enjoy your day!';
    } else if (left == 0) {
      line = 'All done today! Time to play — you earned it.';
    } else {
      hl = '$left ${left == 1 ? 'mission' : 'missions'}';
      line = '$hello Just $hl left — you’ve got this!';
    }
    return ListView(padding: const EdgeInsets.fromLTRB(18, 12, 18, 24), children: [
      KidTopBar(session: s),
      HugiSays(line, highlight: hl, mood: left == 0 && list.isNotEmpty ? HugiMood.joy : HugiMood.happy),
      if (challenge != null) ...[const SizedBox(height: 14), ChallengeStrip(session: s, challenge: challenge)],
      for (final x in redo) ...[const SizedBox(height: 14), RedoCard(session: s, mission: x.mission, run: x.run!)],
      const SizedBox(height: 20),
      Row(children: [
        const Expanded(child: Text('Today’s missions', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.4))),
        if (list.isNotEmpty) ProgressRing(done: done, total: list.length),
      ]),
      const SizedBox(height: 12),
      if (list.isEmpty)
        SoftCard(
          padding: const EdgeInsets.all(22),
          child: Column(children: [
            const Hugi(size: 80),
            const SizedBox(height: 10),
            Text('No missions yet. Ask ${s.parentWord()} to add some!', textAlign: TextAlign.center),
          ]),
        ),
      for (final x in list) ...[MissionTile(session: s, mission: x.mission, run: x.run), const SizedBox(height: 10)],
      if (list.isNotEmpty && left == 0)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: KidButton(
            label: 'See my rewards',
            icon: Icons.card_giftcard_rounded,
            onPressed: () => onOpenTab(2),
          ),
        ),
    ]);
  }
}

class ProgressRing extends StatelessWidget {
  const ProgressRing({super.key, required this.done, required this.total, this.size = 44});
  final int done;
  final int total;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: Stack(alignment: Alignment.center, children: [
          SizedBox(
            width: size,
            height: size,
            child: CircularProgressIndicator(
              value: total == 0 ? 0 : done / total,
              strokeWidth: 4,
              backgroundColor: Theme.of(context).colorScheme.outlineVariant,
              color: FamliqColors.accent,
            ),
          ),
          Text('$done/$total', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
        ]),
      );
}

/// One mission on Today (KA1).
class MissionTile extends StatelessWidget {
  const MissionTile({super.key, required this.session, required this.mission, required this.run});
  final KidSession session;
  final KidMission mission;
  final MissionRun? run;

  @override
  Widget build(BuildContext context) {
    final state = runState(run);
    final color = missionColor(mission.title);
    final done = state == 'done';
    final sub = switch (state) {
      'done' => 'Done!',
      'review' => '${_first(session)} is checking',
      'redo' => 'Try again',
      _ => mission.needsPhoto
          ? '${_first(session)} checks'
          : mission.dueTime != null
              ? 'By ${clock12(mission.dueTime!)}'
              : '',
    };
    return Material(
      color: color.withValues(alpha: done ? 0.05 : 0.09),
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => openMission(context, session, mission),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
          child: Row(children: [
            KidIcon(missionIcon(mission.title), color: color, size: 50),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(mission.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
                      decoration: done ? TextDecoration.lineThrough : null,
                      color: done ? Theme.of(context).colorScheme.onSurfaceVariant : null,
                    )),
                const SizedBox(height: 5),
                Row(children: [
                  StarPill(mission.points, plus: true, faded: done),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                  ),
                ]),
              ]),
            ),
            const SizedBox(width: 8),
            MissionCheck(state: state, color: color),
          ]),
        ),
      ),
    );
  }
}

/// KA6 — a parent asked to try again.
class RedoCard extends StatelessWidget {
  const RedoCard({super.key, required this.session, required this.mission, required this.run});
  final KidSession session;
  final KidMission mission;
  final MissionRun run;

  @override
  Widget build(BuildContext context) => SoftCard(
        color: const Color(0xFFFFF8E1),
        onTap: () => openMission(context, session, mission),
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.chat_bubble_outline_rounded, size: 18, color: kidStarText),
            const SizedBox(width: 8),
            Expanded(
              child: Text('${_first(session)} says · ${mission.title}',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: kidStarText)),
            ),
          ]),
          const SizedBox(height: 6),
          Text((run.parentNote ?? '').isEmpty ? 'Almost there! Have another go and send a new photo.' : run.parentNote!,
              style: const TextStyle(fontSize: 16, height: 1.35, color: FamliqColors.ink)),
        ]),
      );
}

/// Family team strip on Today (opens KA29).
class ChallengeStrip extends StatelessWidget {
  const ChallengeStrip({super.key, required this.session, required this.challenge});
  final KidSession session;
  final FamilyChallenge challenge;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final c = challenge;
    final last = sameDay(c.endsOn, s.today());
    final team = s.data.teamDays(c);
    return SoftCard(
      color: const Color(0xFFFFF8E1),
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => TeamScreen(session: s, challengeId: c.id))),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Row(children: [
        const KidIcon(Icons.movie_outlined, color: kidOrange, size: 42),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Family team${last ? ' · last day!' : ''}', style: const TextStyle(fontSize: 12.5, color: kidStarText)),
            Text(c.reward ?? c.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: FamliqColors.ink)),
            const SizedBox(height: 6),
            DaySegments(done: team, total: c.days),
          ]),
        ),
        const Icon(Icons.chevron_right_rounded, color: kidStarText),
      ]),
    );
  }
}

bool sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

class DaySegments extends StatelessWidget {
  const DaySegments({super.key, required this.done, required this.total, this.color = kidOrange});
  final int done;
  final int total;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(children: [
        for (var i = 0; i < total; i++) ...[
          if (i > 0) const SizedBox(width: 4),
          Expanded(
            child: Container(
              height: 7,
              decoration: BoxDecoration(
                color: i < done ? color : color.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        ],
      ]);
}

// ── KA2 Mission → KA3 photo → KA4 sent / KA5 woohoo ───────────────────────

Future<void> openMission(BuildContext context, KidSession s, KidMission m) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => MissionScreen(session: s, missionId: m.id)));

class MissionScreen extends StatefulWidget {
  const MissionScreen({super.key, required this.session, required this.missionId});
  final KidSession session;
  final String missionId;

  @override
  State<MissionScreen> createState() => _MissionScreenState();
}

class _MissionScreenState extends State<MissionScreen> {
  bool _busy = false;
  KidSession get s => widget.session;

  Future<void> _done(KidMission m) async {
    if (m.needsPhoto) {
      final shot = await takeProofPhoto(context);
      if (shot == null || !mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => PhotoSendScreen(session: s, mission: m, bytes: shot.$1, mime: shot.$2),
      ));
      if (mounted && s.data.runFor(m.id, s.today()) != null) Navigator.of(context).pop();
      return;
    }
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b), () => s.markDone(m));
    if (!ok || !mounted) return;
    final nav = Navigator.of(context);
    await nav.push(MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => CelebrateScreen(session: s, points: m.points, line: 'You finished “${m.title}”'),
    ));
    await maybeAllDone(context, s);
    if (mounted) nav.pop();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: s,
        builder: (context, _) {
          final m = s.data.mission(widget.missionId);
          if (m == null) return const Scaffold(body: Center(child: Text('This mission was removed.')));
          final run = s.data.runFor(m.id, s.today());
          final state = runState(run);
          final color = missionColor(m.title);
          final canDo = state == 'todo' || state == 'redo';
          return Scaffold(
            appBar: SubPageBar(title: '', action: StarPill(m.points, plus: true)),
            body: PageBody(children: [
              const SizedBox(height: 10),
              Center(child: KidIcon(missionIcon(m.title), color: color, size: 84)),
              const SizedBox(height: 18),
              Text(m.title,
                  textAlign: TextAlign.center, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
              const SizedBox(height: 6),
              Text(
                [daysLabel(m.days, m.dueOn), if (m.dueTime != null) 'by ${clock12(m.dueTime!)}'].join(' · '),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15, color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 22),
              if (state == 'redo' && run != null) ...[RedoCard(session: s, mission: m, run: run), const SizedBox(height: 16)],
              if (state == 'review')
                HugiSays('Sent! ${_first(s)} will check your photo soon. Your ${m.points} ${_unit(s)} are waiting.')
              else if (state == 'done')
                HugiSays('Done — great job! You got ${run?.points ?? m.points} ${_unit(s)}.', mood: HugiMood.joy)
              else if (m.needsPhoto)
                HugiSays('When you’re done, snap a photo so ${_first(s)} can see it.')
              else
                const HugiSays('Tip: start with the biggest bit first!'),
              const SizedBox(height: 30),
              if (canDo)
                KidButton(
                  label: m.needsPhoto ? (state == 'redo' ? 'Take a new photo' : 'Snap a photo') : 'I did it!',
                  icon: m.needsPhoto ? Icons.photo_camera_outlined : Icons.check_rounded,
                  busy: _busy,
                  onPressed: () => _done(m),
                ),
            ]),
          );
        },
      );
}

/// Opens the camera (or the photo library when there is no camera). Returns bytes and type.
Future<(Uint8List, String)?> takeProofPhoto(BuildContext context) async {
  XFile? shot;
  try {
    shot = await ImagePicker().pickImage(source: ImageSource.camera, imageQuality: 80, maxWidth: 1600, maxHeight: 1600);
  } catch (_) {
    try {
      shot = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 80, maxWidth: 1600, maxHeight: 1600);
    } catch (_) {
      if (context.mounted) showMessage(context, 'Couldn’t open the camera.');
    }
  }
  if (shot == null) return null;
  final bytes = await shot.readAsBytes();
  final name = shot.name.toLowerCase();
  final mime = shot.mimeType ?? (name.endsWith('.png') ? 'image/png' : (name.endsWith('.webp') ? 'image/webp' : 'image/jpeg'));
  return (bytes, mime);
}

/// KA3 — check the photo and send it.
class PhotoSendScreen extends StatefulWidget {
  const PhotoSendScreen({super.key, required this.session, required this.mission, required this.bytes, required this.mime});
  final KidSession session;
  final KidMission mission;
  final Uint8List bytes;
  final String mime;

  @override
  State<PhotoSendScreen> createState() => _PhotoSendScreenState();
}

class _PhotoSendScreenState extends State<PhotoSendScreen> {
  late Uint8List _bytes = widget.bytes;
  late String _mime = widget.mime;
  final _note = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final s = widget.session;
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b),
        () => s.markDone(widget.mission, photo: _bytes, mime: _mime, note: _note.text));
    if (!ok || !mounted) return;
    await Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => SentScreen(session: s, mission: widget.mission),
    ));
  }

  Future<void> _retake() async {
    final shot = await takeProofPhoto(context);
    if (shot != null && mounted) {
      setState(() {
        _bytes = shot.$1;
        _mime = shot.$2;
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFF0E0D16),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
            child: Column(children: [
              Row(children: [
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                  tooltip: 'Close',
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(18)),
                  child: Text(widget.mission.title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                ),
              ]),
              const SizedBox(height: 14),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: Image.memory(_bytes, fit: BoxFit.cover, width: double.infinity, gaplessPlayback: true,
                      errorBuilder: (_, __, ___) => Container(color: Colors.white10)),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _note,
                maxLength: 200,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  hintText: 'Anything to tell ${_first(widget.session)}? (optional)',
                  hintStyle: const TextStyle(color: Colors.white54),
                  counterText: '',
                  filled: true,
                  fillColor: Colors.white.withValues(alpha: 0.08),
                ),
              ),
              const SizedBox(height: 12),
              KidButton(label: 'Send to ${_first(widget.session)}', icon: Icons.send_rounded, busy: _busy, onPressed: _send),
              TextButton(onPressed: _busy ? null : _retake, child: const Text('Take it again', style: TextStyle(color: Colors.white70))),
            ]),
          ),
        ),
      );
}

/// KA4 — sent, waiting for a parent.
class SentScreen extends StatelessWidget {
  const SentScreen({super.key, required this.session, required this.mission});
  final KidSession session;
  final KidMission mission;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(26, 20, 26, 24),
            child: Column(children: [
              const Spacer(flex: 2),
              const Hugi(size: 160),
              const SizedBox(height: 20),
              Text('Sent to ${_first(session)}!',
                  textAlign: TextAlign.center, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
              const SizedBox(height: 10),
              Text('I’ll tell you as soon as they say yes. Your ${mission.points} ${_unit(session)} are waiting.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, height: 1.4, color: Theme.of(context).colorScheme.onSurfaceVariant)),
              const Spacer(flex: 3),
              KidButton(label: 'Next mission', onPressed: () => Navigator.of(context).pop()),
            ]),
          ),
        ),
      );
}

/// KA14 — shown once a day when every mission is done.
Future<void> maybeAllDone(BuildContext context, KidSession s) async {
  final c = s.data.todayCount(s.child.id, s.today());
  if (c.total == 0 || c.done < c.total) return;
  final key = 'alldone-${isoDate(s.today())}';
  if (await s.seenOnce(key)) return;
  await s.markOnce(key);
  if (!context.mounted) return;
  await Navigator.of(context).push(MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => AllDoneScreen(session: s)));
}

class AllDoneScreen extends StatelessWidget {
  const AllDoneScreen({super.key, required this.session});
  final KidSession session;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final list = s.todayMissions();
    final earned = list.fold(0, (sum, x) => sum + (x.run?.status == RunStatus.approved ? x.run!.points : 0));
    return Scaffold(
      body: SafeArea(
        child: Confetti(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(26, 20, 26, 24),
            child: Column(children: [
              const Spacer(flex: 2),
              const Hugi(size: 170, mood: HugiMood.joy, crown: true),
              const SizedBox(height: 18),
              const Text('All done today!', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: -0.6)),
              const SizedBox(height: 8),
              Text('${list.length} missions · $earned ${_unit(s)} earned. Time to play — you earned it!',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, height: 1.4, color: Theme.of(context).colorScheme.onSurfaceVariant)),
              const SizedBox(height: 16),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                StreakPill(s.streak, label: '${s.streak} ${s.streak == 1 ? 'day' : 'days'}'),
                const SizedBox(width: 8),
                StarPill(earned, plus: true),
              ]),
              const Spacer(flex: 3),
              KidButton(label: 'Yay!', onPressed: () => Navigator.of(context).pop()),
            ]),
          ),
        ),
      ),
    );
  }
}

// ── KA7 Rewards / KA8 Ask ─────────────────────────────────────────────────

class PlayRewardsTab extends StatelessWidget {
  const PlayRewardsTab({super.key, required this.session});
  final KidSession session;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final rewards = s.rewards();
    final saving = s.data.savingFor(s.child.id);
    final asks = s.data.requests.where((q) => q.childId == s.child.id).toList()
      ..sort((a, b) => (b.createdAt ?? DateTime(2000)).compareTo(a.createdAt ?? DateTime(2000)));
    return ListView(padding: const EdgeInsets.fromLTRB(18, 12, 18, 24), children: [
      KidTopBar(session: s),
      const Text('Rewards', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
      const SizedBox(height: 14),
      if (saving != null) ...[SavingCard(session: s, reward: saving), const SizedBox(height: 14)],
      if (rewards.isEmpty)
        SoftCard(
          padding: const EdgeInsets.all(22),
          child: Column(children: [
            const Hugi(size: 80),
            const SizedBox(height: 10),
            Text('No rewards yet. Ask ${s.parentWord()} to add some!', textAlign: TextAlign.center),
          ]),
        )
      else
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.05,
          children: [for (final r in rewards) _RewardTile(session: s, reward: r)],
        ),
      if (asks.isNotEmpty) ...[
        const SizedBox(height: 22),
        const Text('My asks', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        SoftCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(children: [
            for (final q in asks.take(5))
              ListTile(
                leading: Icon(rewardIcon(s.data.reward(q.rewardId)?.icon ?? 'gift'), color: rewardColor(s.data.reward(q.rewardId)?.icon ?? 'gift')),
                title: Text(s.data.reward(q.rewardId)?.title ?? 'Reward', maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: StatusPill(
                  q.status == 'pending' ? 'Waiting' : (q.status == 'approved' ? 'Yes!' : 'Not today'),
                  color: q.status == 'pending' ? FamliqColors.warning : (q.status == 'approved' ? FamliqColors.success : FamliqColors.muted),
                ),
              ),
          ]),
        ),
      ],
    ]);
  }
}

/// "Saving for" with a jar that fills up.
class SavingCard extends StatelessWidget {
  const SavingCard({super.key, required this.session, required this.reward});
  final KidSession session;
  final KidReward reward;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final fill = reward.cost == 0 ? 1.0 : (s.points / reward.cost).clamp(0.0, 1.0);
    return SoftCard(
      padding: const EdgeInsets.all(16),
      child: Row(children: [
        Container(
          width: 56,
          height: 64,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: FamliqColors.accent, width: 3),
          ),
          clipBehavior: Clip.antiAlias,
          alignment: Alignment.bottomCenter,
          child: FractionallySizedBox(
            heightFactor: fill,
            widthFactor: 1,
            child: Container(color: const Color(0xFFFFD24D)),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Saving for', style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurfaceVariant)),
            Text(reward.title,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            Text('${s.points} of ${reward.cost} ${_unit(s)}', style: const TextStyle(fontSize: 13.5)),
          ]),
        ),
      ]),
    );
  }
}

class _RewardTile extends StatelessWidget {
  const _RewardTile({required this.session, required this.reward});
  final KidSession session;
  final KidReward reward;

  @override
  Widget build(BuildContext context) {
    final c = rewardColor(reward.icon);
    final asked = session.asked(reward);
    return Material(
      color: c.withValues(alpha: 0.09),
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => showAskSheet(context, session, reward),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            KidIcon(rewardIcon(reward.icon), color: c, size: 52),
            const SizedBox(height: 10),
            Text(reward.title,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            asked ? const StatusPill('Waiting', color: FamliqColors.warning) : StarPill(reward.cost),
          ]),
        ),
      ),
    );
  }
}

Future<void> showAskSheet(BuildContext context, KidSession s, KidReward r) => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => AskRewardSheet(session: s, reward: r),
    );

class AskRewardSheet extends StatefulWidget {
  const AskRewardSheet({super.key, required this.session, required this.reward});
  final KidSession session;
  final KidReward reward;

  @override
  State<AskRewardSheet> createState() => _AskRewardSheetState();
}

class _AskRewardSheetState extends State<AskRewardSheet> {
  bool _busy = false;

  Future<void> _ask() async {
    final s = widget.session;
    var needsOk = true;
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b), () async {
      needsOk = await s.requestReward(widget.reward);
    });
    if (!ok || !mounted) return;
    Navigator.of(context).pop();
    showMessage(context, needsOk ? 'Asked! ${s.parentWord()} will say yes or not today.' : 'It’s yours — enjoy!');
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final r = widget.reward;
    final have = s.points;
    final asked = s.asked(r);
    final short = r.cost - have;
    final c = rewardColor(r.icon);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 18),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          KidIcon(rewardIcon(r.icon), color: c, size: 76),
          const SizedBox(height: 14),
          Text(r.title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          StarPill(r.cost),
          const SizedBox(height: 10),
          Text(
            asked
                ? 'Waiting for ${s.parentWord()} to say yes.'
                : short > 0
                    ? '$short more ${_unit(s)} to go — you can do it!'
                    : 'You’ll still have ${have - r.cost} ${_unit(s)}.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 15, color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 22),
          KidButton(
            label: r.needsOk ? 'Ask ${s.parentWord()}' : 'Get it!',
            busy: _busy,
            onPressed: asked || short > 0 ? null : _ask,
          ),
          const SizedBox(height: 10),
          Text(
            r.needsOk ? '${s.isPro ? 'Points' : 'Stars'} come off only when they say yes' : 'No need to ask for this one',
            style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
        ]),
      ),
    );
  }
}

// ── KA18 My space ─────────────────────────────────────────────────────────

class PlaySpaceTab extends StatelessWidget {
  const PlaySpaceTab({super.key, required this.session, required this.onOpenTab});
  final KidSession session;
  final ValueChanged<int> onOpenTab;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final cheers = s.data.cheers.where((c) => c.childId == s.child.id).length;
    final challenge = s.data.activeChallenge(s.today());
    final badges = earnedBadges(s.data, s.child.id, s.today()).length;
    void push(Widget w) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => w));
    return ListView(padding: const EdgeInsets.fromLTRB(18, 12, 18, 24), children: [
      KidTopBar(session: s),
      const Text('My space', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
      const SizedBox(height: 14),
      GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 1.05,
        children: [
          SpaceTile(
            icon: Icons.favorite_border_rounded,
            color: FamliqColors.danger,
            title: 'From ${s.isPro ? 'parents' : 'Mum & Dad'}',
            sub: cheers == 0 ? 'Nothing yet' : '$cheers ${cheers == 1 ? 'cheer' : 'cheers'}',
            onTap: () => push(CheersScreen(session: s)),
          ),
          SpaceTile(
            icon: Icons.groups_2_outlined,
            color: kidOrange,
            title: 'Family team',
            sub: challenge == null ? 'No challenge now' : challenge.reward ?? challenge.title,
            onTap: challenge == null ? null : () => push(TeamScreen(session: s, challengeId: challenge.id)),
          ),
          SpaceTile(
            icon: Icons.bolt_rounded,
            color: kidOrange,
            title: 'My streak',
            sub: '${s.streak} ${s.streak == 1 ? 'day' : 'days'} in a row',
            onTap: () => push(StreakScreen(session: s)),
          ),
          SpaceTile(
            icon: Icons.military_tech_outlined,
            color: FamliqColors.accent,
            title: 'My badges',
            sub: '$badges of ${kidBadges.length}',
            onTap: () => onOpenTab(3),
          ),
        ],
      ),
    ]);
  }
}

class SpaceTile extends StatelessWidget {
  const SpaceTile({super.key, required this.icon, required this.color, required this.title, required this.sub, required this.onTap});
  final IconData icon;
  final Color color;
  final String title;
  final String sub;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              KidIcon(icon, color: color, size: 52, filled: true),
              const SizedBox(height: 10),
              Text(title,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(sub,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ]),
          ),
        ),
      );
}

// ── KA11 Me / KA12 badge / KA13 streak ────────────────────────────────────

class PlayMeTab extends StatelessWidget {
  const PlayMeTab({super.key, required this.session, required this.onGrownUp});
  final KidSession session;
  final Future<void> Function(BuildContext context) onGrownUp;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final earned = earnedBadges(s.data, s.child.id, s.today());
    final missions = s.data.runs.where((r) => r.childId == s.child.id && r.status == RunStatus.approved).length;
    return ListView(padding: const EdgeInsets.fromLTRB(18, 12, 18, 24), children: [
      Row(children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(color: FamliqColors.info.withValues(alpha: 0.12), shape: BoxShape.circle),
          child: const Icon(Icons.face_rounded, color: FamliqColors.info, size: 32),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(s.name, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.4)),
            Text('Level ${s.level} · ${levelName(s.level)}',
                style: TextStyle(fontSize: 14, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ]),
        ),
      ]),
      const SizedBox(height: 16),
      Row(children: [
        Expanded(child: StatTile(value: '${s.streak}', label: 'day streak', color: kidOrange)),
        const SizedBox(width: 10),
        Expanded(child: StatTile(value: '$missions', label: 'missions', color: FamliqColors.success)),
        const SizedBox(width: 10),
        Expanded(child: StatTile(value: '${s.points}', label: _unit(s), color: kidStarText)),
      ]),
      const SizedBox(height: 22),
      Row(children: [
        const Expanded(child: Text('My badges', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
        Text('${earned.length} of ${kidBadges.length}', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ]),
      const SizedBox(height: 12),
      BadgeGrid(earned: earned),
      const SizedBox(height: 18),
      MenuGroup(children: [
        MenuRow(
          icon: Icons.groups_2_outlined,
          color: FamliqColors.success,
          title: 'My family',
          subtitle: s.profile.familyName,
          onTap: () => showFamilySheet(context, s),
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

class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.value, required this.label, required this.color});
  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(18)),
        child: Column(children: [
          Text(value, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: color)),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: color)),
        ]),
      );
}

class BadgeGrid extends StatelessWidget {
  const BadgeGrid({super.key, required this.earned});
  final Set<String> earned;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Wrap(spacing: 10, runSpacing: 14, children: [
      for (final b in kidBadges)
        SizedBox(
          width: 74,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => earned.contains(b.id)
                ? Navigator.of(context).push(MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => BadgeScreen(badge: b)))
                : showMessage(context, '${b.name}: ${b.how}.'),
            child: Column(children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: earned.contains(b.id) ? b.color : scheme.outlineVariant.withValues(alpha: 0.5),
                  boxShadow: earned.contains(b.id)
                      ? [BoxShadow(color: Color.lerp(b.color, Colors.black, 0.25)!, offset: const Offset(0, 3))]
                      : null,
                ),
                child: Icon(b.icon, color: earned.contains(b.id) ? Colors.white : scheme.onSurfaceVariant.withValues(alpha: 0.5)),
              ),
              const SizedBox(height: 5),
              Text(b.name,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 11.5, color: earned.contains(b.id) ? scheme.onSurface : scheme.onSurfaceVariant)),
            ]),
          ),
        ),
    ]);
  }
}

class BadgeScreen extends StatelessWidget {
  const BadgeScreen({super.key, required this.badge});
  final KidBadge badge;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Confetti(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(26, 20, 26, 24),
              child: Column(children: [
                const Spacer(flex: 2),
                Stack(clipBehavior: Clip.none, children: [
                  Container(
                    width: 150,
                    height: 150,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: badge.color,
                      boxShadow: [BoxShadow(color: Color.lerp(badge.color, Colors.black, 0.25)!, offset: const Offset(0, 8))],
                    ),
                    child: Icon(badge.icon, color: Colors.white, size: 76),
                  ),
                  const Positioned(right: -34, bottom: -10, child: Hugi(size: 76, mood: HugiMood.joy)),
                ]),
                const SizedBox(height: 30),
                Text('BADGE', style: TextStyle(letterSpacing: 2, fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                const SizedBox(height: 4),
                Text(badge.name, style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Text('${badge.how}. Hugi is so proud of you!',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 16, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                const Spacer(flex: 3),
                KidButton(label: 'Yay!', color: badge.color, onPressed: () => Navigator.of(context).pop()),
              ]),
            ),
          ),
        ),
      );
}

class StreakScreen extends StatelessWidget {
  const StreakScreen({super.key, required this.session});
  final KidSession session;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final today = s.today();
    final doneDays = {for (final r in s.data.runs) if (r.childId == s.child.id && r.status != RunStatus.redo) isoDate(r.onDate)};
    final week = [for (var i = 6; i >= 0; i--) today.subtract(Duration(days: i))];
    return Scaffold(
      appBar: const SubPageBar(title: ''),
      body: PageBody(children: [
        const SizedBox(height: 10),
        Center(
          child: Container(
            width: 120,
            height: 120,
            decoration: const BoxDecoration(
              color: kidOrange,
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: Color(0xFFB34000), offset: Offset(0, 6))],
            ),
            child: const Icon(Icons.bolt_rounded, color: Colors.white, size: 68),
          ),
        ),
        const SizedBox(height: 18),
        Text('${s.streak} ${s.streak == 1 ? 'day' : 'days'}',
            textAlign: TextAlign.center, style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800)),
        Text(s.streak == 0 ? 'Do a mission today to start a streak' : 'Missions done in a row',
            textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        const SizedBox(height: 18),
        SoftCard(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          child: Row(children: [
            for (final d in week)
              Expanded(
                child: Column(children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: doneDays.contains(isoDate(d)) ? kidOrange : Colors.transparent,
                      border: doneDays.contains(isoDate(d)) ? null : Border.all(color: kidOrange, width: 2),
                    ),
                    child: doneDays.contains(isoDate(d)) ? const Icon(Icons.bolt_rounded, color: Colors.white, size: 20) : null,
                  ),
                  const SizedBox(height: 4),
                  Text(const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][d.weekday - 1], style: const TextStyle(fontSize: 11)),
                ]),
              ),
          ]),
        ),
        const SizedBox(height: 18),
        HugiSays(doneDays.contains(isoDate(today))
            ? 'You did a mission today — see you tomorrow to keep it going!'
            : 'Finish a mission today to make it ${s.streak + 1}!'),
      ]),
    );
  }
}

/// KP20 / From Mum & Dad — cheers and the badges they gave.
class CheersScreen extends StatelessWidget {
  const CheersScreen({super.key, required this.session});
  final KidSession session;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final cheers = s.data.cheers.where((c) => c.childId == s.child.id).toList()
      ..sort((a, b) => (b.createdAt ?? DateTime(2000)).compareTo(a.createdAt ?? DateTime(2000)));
    final badges = <String, int>{};
    for (final c in cheers) {
      if (c.badge != null) badges[c.badge!] = (badges[c.badge!] ?? 0) + c.points;
    }
    return Scaffold(
      appBar: SubPageBar(title: s.isPro ? 'From parents' : 'From Mum & Dad'),
      body: PageBody(children: [
        if (cheers.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 40),
            child: HugiSays('When your family sends you a cheer, it shows up here.'),
          ),
        for (final c in cheers.where((c) => (c.note ?? '').isNotEmpty))
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Padding(padding: EdgeInsets.only(top: 6), child: Icon(Icons.person_rounded, color: FamliqColors.accent)),
              const SizedBox(width: 10),
              Expanded(
                child: SoftCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(c.note!, style: const TextStyle(fontSize: 15.5, height: 1.35)),
                    const SizedBox(height: 6),
                    Text(c.fromUser == null ? '' : s.profile.nameOf(c.fromUser!),
                        style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                  ]),
                ),
              ),
            ]),
          ),
        if (badges.isNotEmpty) ...[
          const GroupHeading('Recognised for'),
          Wrap(spacing: 10, runSpacing: 10, children: [
            for (final e in badges.entries)
              Container(
                width: 104,
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(color: badgeColor(e.key).withValues(alpha: 0.1), borderRadius: BorderRadius.circular(18)),
                child: Column(children: [
                  Icon(badgeIcon(e.key), color: badgeColor(e.key)),
                  const SizedBox(height: 4),
                  Text(cheerBadges[e.key]?.$1 ?? e.key, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  if (e.value > 0) Text('+${e.value}', style: TextStyle(fontSize: 12, color: badgeColor(e.key))),
                ]),
              ),
          ]),
        ],
      ]),
    );
  }
}

/// KA29 / KP22 — the family challenge, from the child's side.
class TeamScreen extends StatefulWidget {
  const TeamScreen({super.key, required this.session, required this.challengeId});
  final KidSession session;
  final String challengeId;

  @override
  State<TeamScreen> createState() => _TeamScreenState();
}

class _TeamScreenState extends State<TeamScreen> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.session,
        builder: (context, _) {
          final s = widget.session;
          final c = s.data.challenges.where((x) => x.id == widget.challengeId).firstOrNull;
          if (c == null) return const Scaffold(body: Center(child: Text('This challenge has ended.')));
          final today = s.today();
          final last = sameDay(c.endsOn, today);
          final mine = s.data.checkedIn(c.id, s.child.id, today);
          final left = s.todayMissions().where((x) => {'todo', 'redo'}.contains(runState(x.run))).length;
          return Scaffold(
            appBar: const SubPageBar(title: 'Family team'),
            body: PageBody(children: [
              SoftCard(
                color: const Color(0xFFFFF8E1),
                padding: const EdgeInsets.all(18),
                child: Column(children: [
                  const KidIcon(Icons.movie_outlined, color: kidOrange, size: 60),
                  const SizedBox(height: 10),
                  Text(c.reward ?? c.title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: FamliqColors.ink)),
                  const SizedBox(height: 4),
                  Text('${c.title} · ${c.days} days',
                      textAlign: TextAlign.center, style: const TextStyle(color: kidStarText, fontSize: 14)),
                  const SizedBox(height: 12),
                  DaySegments(done: s.data.teamDays(c), total: c.days, color: kidYellow),
                  const SizedBox(height: 8),
                  Text('${s.data.teamDays(c)} of ${c.days} days${last ? ' · today is the last day!' : ''}',
                      style: const TextStyle(fontWeight: FontWeight.w700, color: FamliqColors.ink, fontSize: 13.5)),
                ]),
              ),
              const GroupHeading('Our team'),
              SoftCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(children: [
                  for (final p in c.people)
                    ListTile(
                      leading: Icon(p == s.child.id ? Icons.face_rounded : Icons.person_rounded,
                          color: p == s.child.id ? FamliqColors.info : FamliqColors.accent),
                      title: Text(s.profile.nameOf(p), maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text('${s.data.checkinDays(c.id, p)} of ${c.days} days'),
                      trailing: s.data.checkedIn(c.id, p, today)
                          ? const Icon(Icons.check_circle_rounded, color: FamliqColors.success)
                          : const Icon(Icons.radio_button_unchecked_rounded, color: FamliqColors.warning),
                    ),
                ]),
              ),
              const SizedBox(height: 16),
              if (c.people.contains(s.child.id)) ...[
                HugiSays(mine
                    ? 'You did your part today. Go team!'
                    : left > 0
                        ? 'Finish your $left ${left == 1 ? 'mission' : 'missions'}, then tap below.'
                        : 'Your missions are done — tell the team!'),
                const SizedBox(height: 18),
                KidButton(
                  label: mine ? 'Done for today' : 'I finished today!',
                  icon: Icons.check_rounded,
                  color: FamliqColors.success,
                  busy: _busy,
                  onPressed: mine ? null : () => guarded(context, setBusy: (b) => setState(() => _busy = b), () => s.checkin(c, true)),
                ),
              ],
            ]),
          );
        },
      );
}

Future<void> showFamilySheet(BuildContext context, KidSession s) => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(s.profile.familyName, style: Theme.of(sheet).textTheme.titleLarge),
            const SizedBox(height: 12),
            for (final p in [...s.profile.adults, ...s.profile.kids])
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(p.isChild ? Icons.face_rounded : Icons.person_rounded, color: p.isChild ? FamliqColors.info : FamliqColors.accent),
                title: Text(p.id == s.child.id ? '${p.name} (me)' : p.name),
              ),
          ]),
        ),
      ),
    );
