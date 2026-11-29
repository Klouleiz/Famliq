import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/kids.dart';
import '../../data/school.dart' show clock12;
import '../../state/kid_session.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import 'hugi.dart';
import 'kid_play.dart';
import 'kid_pro.dart';
import 'kid_widgets.dart';

/// The kids app (KA Play 6–8, KP Pro 9–13), on the child's own device or in Kids mode on a parent's phone.
class KidApp extends StatefulWidget {
  const KidApp({super.key, required this.session, required this.onGrownUp, this.startTab = 0, this.celebrate = true});
  final KidSession session;

  /// "For grown-ups": the PIN to leave Kids mode, or unlinking a kid device.
  final Future<void> Function(BuildContext context) onGrownUp;
  final int startTab;

  /// Show intros and celebrations on open (off in previews).
  final bool celebrate;

  @override
  State<KidApp> createState() => _KidAppState();
}

class _KidAppState extends State<KidApp> with WidgetsBindingObserver {
  late int _tab = widget.startTab;
  bool _checking = false;
  bool _active = true;
  bool _overLimit = false;
  int _sinceBreak = 0;
  Timer? _minute;
  KidSession get s => widget.session;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.celebrate) {
      s.startPolling();
      s.addListener(_onChange);
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_checkMoments()));
      unawaited(s.usedToday().then((used) {
        final limit = s.quiet.limit;
        if (mounted && limit > 0 && used >= limit) setState(() => _overLimit = true);
      }));
      _minute = Timer.periodic(const Duration(minutes: 1), (_) => unawaited(_tick()));
    }
  }

  @override
  void dispose() {
    _minute?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    s.removeListener(_onChange);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    if (_active && widget.celebrate) unawaited(s.refresh(quietly: true));
    if (!_active) _sinceBreak = 0;
  }

  /// Daily limit and break reminder (KD23), counted while the kids app is on screen.
  Future<void> _tick() async {
    if (!_active || !mounted || s.asleep || _overLimit) return;
    final used = await s.addMinute();
    final q = s.quiet;
    if (!mounted) return;
    if (q.limit > 0 && used >= q.limit) {
      setState(() => _overLimit = true);
      return;
    }
    _sinceBreak++;
    if (q.breakMin > 0 && _sinceBreak >= q.breakMin) {
      _sinceBreak = 0;
      await showDialog<void>(
        context: context,
        builder: (dialog) => AlertDialog(
          icon: const Hugi(size: 90, mood: HugiMood.joy),
          title: const Text('Break time!'),
          content: const Text('Stand up, stretch and look out of the window. Hugi is doing it too.'),
          actions: [FilledButton(onPressed: () => Navigator.of(dialog).pop(), child: const Text('OK, Hugi'))],
        ),
      );
    }
  }

  void _onChange() {
    if (!_checking && mounted) unawaited(_checkMoments());
  }

  /// KA0 / KP24 the first time, then any approvals and cheers that came in.
  Future<void> _checkMoments() async {
    if (_checking || !mounted || s.asleep) return;
    _checking = true;
    try {
      final intro = s.isPro ? 'pro-welcome' : 'meet-hugi';
      if (!await s.seenOnce(intro)) {
        await s.markOnce(intro);
        if (!mounted) return;
        await Navigator.of(context).push(MaterialPageRoute<void>(
          fullscreenDialog: true,
          builder: (_) => s.isPro ? ProWelcomeScreen(session: s) : MeetHugiScreen(session: s),
        ));
      }
      final approved = await s.newlyApproved();
      if (approved.isNotEmpty && mounted) {
        await s.celebrated(approved);
        final points = approved.fold(0, (sum, r) => sum + r.points);
        final m = s.data.mission(approved.first.missionId);
        if (!mounted) return;
        await Navigator.of(context).push(MaterialPageRoute<void>(
          fullscreenDialog: true,
          builder: (_) => CelebrateScreen(
            session: s,
            points: points,
            line: approved.length == 1
                ? '${_whoChecked()} loved your ${(m?.title ?? 'mission').toLowerCase().replaceFirst('your ', '')}'
                : '${_whoChecked()} said yes to ${approved.length} missions',
          ),
        ));
      }
      final cheers = s.data.unseenCheers(s.child.id);
      if (cheers.isNotEmpty && mounted) {
        await showCheerSheet(context, s, cheers);
        await s.seenCheers();
      }
    } finally {
      _checking = false;
    }
  }

  String _whoChecked() => s.profile.adults.isEmpty ? 'Your family' : s.profile.adults.first.name;

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        child: ListenableBuilder(
          listenable: s,
          builder: (context, _) {
            if (s.asleep) return QuietNightScreen(session: s, onGrownUp: widget.onGrownUp);
            if (_overLimit) return QuietNightScreen(session: s, onGrownUp: widget.onGrownUp, limitReached: true);
            final pro = s.isPro;
            final pages = pro
                ? [
                    ProHomeTab(session: s, onOpenTab: _go),
                    ProSchoolTab(session: s),
                    ProSpaceTab(session: s),
                    ProMeTab(session: s, onGrownUp: widget.onGrownUp),
                  ]
                : [
                    PlayTodayTab(session: s, onOpenTab: _go),
                    PlaySpaceTab(session: s, onOpenTab: _go),
                    PlayRewardsTab(session: s),
                    PlayMeTab(session: s, onGrownUp: widget.onGrownUp),
                  ];
            final tab = _tab.clamp(0, 3);
            return Scaffold(
              body: SafeArea(
                bottom: false,
                child: RefreshIndicator(onRefresh: s.refresh, child: pages[tab]),
              ),
              bottomNavigationBar: KidNavBar(
                index: tab,
                labels: pro ? const ['Home', 'School', 'My space', 'Me'] : const ['Today', 'My space', 'Rewards', 'Me'],
                icons: pro
                    ? const [Icons.home_outlined, Icons.school_outlined, Icons.folder_open_rounded, Icons.person_outline_rounded]
                    : const [Icons.home_outlined, Icons.folder_open_rounded, Icons.card_giftcard_rounded, Icons.people_outline_rounded],
                onTap: _go,
                onHugi: () => showHugiSheet(context, s),
              ),
            );
          },
        ),
      );

  void _go(int i) => setState(() => _tab = i);
}

/// Today · My space · (Hugi) · Rewards · Me
class KidNavBar extends StatelessWidget {
  const KidNavBar({super.key, required this.index, required this.labels, required this.icons, required this.onTap, required this.onHugi});
  final int index;
  final List<String> labels;
  final List<IconData> icons;
  final ValueChanged<int> onTap;
  final VoidCallback onHugi;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget item(int i) => Expanded(
          child: InkWell(
            onTap: () => onTap(i),
            borderRadius: BorderRadius.circular(18),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                  decoration: BoxDecoration(
                    color: index == i ? scheme.secondaryContainer : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icons[i], size: 22, color: index == i ? scheme.primary : scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 3),
                Text(labels[i],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: index == i ? FontWeight.w700 : FontWeight.w500,
                      color: index == i ? scheme.primary : scheme.onSurfaceVariant,
                    )),
              ]),
            ),
          ),
        );
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
        child: SoftCard(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: Row(children: [
            item(0),
            item(1),
            Semantics(
              button: true,
              label: 'Hugi',
              child: GestureDetector(
                onTap: onHugi,
                child: Container(
                  width: 66,
                  height: 62,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: scheme.surface,
                    shape: BoxShape.circle,
                    boxShadow: [BoxShadow(color: FamliqColors.accent.withValues(alpha: 0.25), blurRadius: 12, offset: const Offset(0, 3))],
                  ),
                  alignment: Alignment.center,
                  child: const Hugi(size: 52),
                ),
              ),
            ),
            item(2),
            item(3),
          ]),
        ),
      ),
    );
  }
}

/// The purple button: Hugi says something helpful (talking to Hugi comes later).
Future<void> showHugiSheet(BuildContext context, KidSession s) {
  final left = s.todayMissions().where((x) => runState(x.run) == 'todo' || runState(x.run) == 'redo').length;
  final saving = s.data.savingFor(s.child.id);
  final tips = [
    if (left > 0) 'You have $left ${left == 1 ? 'mission' : 'missions'} left today. Start with the quickest one!',
    if (left == 0) 'All your missions are done. High five!',
    if (saving != null) '${saving.cost - s.points} more ${s.isPro ? 'points' : 'stars'} and you can ask for “${saving.title}”.',
    if (s.streak > 1) 'You are on a ${s.streak}-day streak. Keep it going tomorrow!',
    'Drink some water and stretch — Hugi does it too.',
  ];
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Hugi(size: 110, mood: HugiMood.joy),
          const SizedBox(height: 8),
          Text(s.isPro ? 'Famliq helper' : 'Hi, I’m Hugi!', style: Theme.of(sheet).textTheme.titleLarge),
          const SizedBox(height: 14),
          for (final t in tips.take(3))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: SoftCard(
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  const Icon(Icons.auto_awesome_outlined, color: FamliqColors.accent, size: 20),
                  const SizedBox(width: 10),
                  Expanded(child: Text(t, style: const TextStyle(fontSize: 15, height: 1.3))),
                ]),
              ),
            ),
          const SizedBox(height: 4),
          Text('Talking with Hugi is coming soon.',
              style: TextStyle(fontSize: 13, color: Theme.of(sheet).colorScheme.onSurfaceVariant)),
        ]),
      ),
    ),
  );
}

/// A parent's cheer arrives (KD19 → the kid sees it once).
Future<void> showCheerSheet(BuildContext context, KidSession s, List<KidCheer> cheers) {
  final c = cheers.last;
  final from = c.fromUser == null ? 'Your family' : s.profile.nameOf(c.fromUser!);
  final badge = cheerBadges[c.badge];
  final points = cheers.fold(0, (sum, x) => sum + x.points);
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: Confetti(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (badge != null) ...[
              KidIcon(badgeIcon(c.badge), color: badgeColor(c.badge), size: 84, filled: true),
              const SizedBox(height: 12),
            ] else
              const Hugi(size: 100, mood: HugiMood.joy),
            Text('$from sent you a cheer!', textAlign: TextAlign.center, style: Theme.of(sheet).textTheme.titleLarge),
            if (badge != null) ...[
              const SizedBox(height: 4),
              Text(badge.$1, style: TextStyle(color: badgeColor(c.badge), fontWeight: FontWeight.w800, fontSize: 16)),
            ],
            if ((c.note ?? '').isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('“${c.note}”', textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, height: 1.35)),
            ],
            if (points > 0) ...[const SizedBox(height: 14), StarPill(points, plus: true, large: true)],
            const SizedBox(height: 22),
            KidButton(label: 'Thank you!', onPressed: () => Navigator.of(sheet).pop()),
          ]),
        ),
      ),
    ),
  );
}

/// KA31 / KP23 — quiet time: the kids app sleeps until morning.
class QuietNightScreen extends StatelessWidget {
  const QuietNightScreen({super.key, required this.session, required this.onGrownUp, this.limitReached = false});
  final KidSession session;
  final Future<void> Function(BuildContext context) onGrownUp;

  /// The day's time in the kids app is used up (not bedtime).
  final bool limitReached;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final q = s.quiet;
    final now = s.now();
    final tomorrow = DateTime.utc(now.year, now.month, now.day).add(Duration(days: now.hour < 12 ? 0 : 1));
    final wakeNight = schoolNight(tomorrow) ? q.school : q.weekend;
    final next = s.data.today(s.child.id, tomorrow).length;
    const navy = Color(0xFF1B1840);
    const soft = Color(0xFFB9B5DA);
    final pro = s.isPro;
    return Scaffold(
      backgroundColor: navy,
      body: SafeArea(
        child: Stack(children: [
          const Positioned.fill(child: _Stars()),
          Padding(
            padding: const EdgeInsets.fromLTRB(26, 20, 26, 20),
            child: Column(crossAxisAlignment: pro ? CrossAxisAlignment.start : CrossAxisAlignment.center, children: [
              Row(children: [
                if (pro) Text(_weekdayTime(now), style: const TextStyle(color: soft, fontSize: 14)),
                const Spacer(),
                const Icon(Icons.brightness_3_rounded, color: kidYellow, size: 34),
              ]),
              const Spacer(),
              if (pro)
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(16)),
                  child: const Icon(Icons.dark_mode_outlined, color: kidYellow),
                )
              else
                const Hugi(size: 150, mood: HugiMood.sleepy),
              const SizedBox(height: 20),
              Text(limitReached ? 'That’s all for today' : (pro ? 'Wind-down time' : 'Goodnight, ${s.name}'),
                  textAlign: pro ? TextAlign.start : TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
              const SizedBox(height: 8),
              Text(
                limitReached
                    ? 'You used your ${q.limit} minutes. Go play, read or help at home — see you tomorrow!'
                    : pro
                        ? 'Famliq is resting until ${clock12(wakeNight.$2)}. Good sleep helps you do your best tomorrow.'
                        : 'Hugi is sleeping too. Your missions wake up at ${clock12(wakeNight.$2)}.',
                textAlign: pro ? TextAlign.start : TextAlign.center,
                style: const TextStyle(color: soft, fontSize: 16, height: 1.4),
              ),
              const SizedBox(height: 22),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(20)),
                child: Row(children: [
                  const Icon(Icons.wb_sunny_outlined, color: kidYellow),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Tomorrow', style: TextStyle(color: soft, fontSize: 13)),
                      Text(next == 0 ? 'A free day' : '$next ${next == 1 ? 'mission' : 'missions'}',
                          style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
                    ]),
                  ),
                ]),
              ),
              const Spacer(),
              Center(
                child: TextButton(
                  onPressed: () => onGrownUp(context),
                  child: const Text('For grown-ups', style: TextStyle(color: soft)),
                ),
              ),
              Center(
                child: Text(
                  limitReached
                      ? 'Daily limit ${q.limit} min · set by ${s.parentWord()}'
                      : 'Quiet time ${clock12(q.school.$1)} – ${clock12(q.school.$2)} · set by ${s.parentWord()}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: soft, fontSize: 12.5),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  static bool schoolNight(DateTime morning) => const [1, 2, 3, 4, 5].contains(morning.weekday);
  static String _weekdayTime(DateTime d) =>
      '${const ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'][d.weekday - 1]} · ${clock12('${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}')}';
}

class _Stars extends StatelessWidget {
  const _Stars();
  @override
  Widget build(BuildContext context) => CustomPaint(painter: _StarsPainter());
}

class _StarsPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = Colors.white.withValues(alpha: 0.55);
    var seed = 11;
    double next() {
      seed = (seed * 1103515245 + 12345) & 0x7fffffff;
      return seed / 0x7fffffff;
    }

    for (var i = 0; i < 40; i++) {
      canvas.drawCircle(Offset(next() * size.width, next() * size.height * 0.6), next() * 1.4 + 0.4, p);
    }
  }

  @override
  bool shouldRepaint(_StarsPainter old) => false;
}

/// KA0 — Meet Hugi (first open of Play).
class MeetHugiScreen extends StatelessWidget {
  const MeetHugiScreen({super.key, required this.session});
  final KidSession session;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(26, 20, 26, 24),
            child: Column(children: [
              const Spacer(flex: 2),
              const Hugi(size: 170, mood: HugiMood.joy),
              const SizedBox(height: 22),
              Text('Hi ${session.name}!',
                  textAlign: TextAlign.center, style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: -0.6)),
              Text.rich(
                const TextSpan(children: [
                  TextSpan(text: 'I’m '),
                  TextSpan(text: 'Hugi', style: TextStyle(color: FamliqColors.accent)),
                  TextSpan(text: '.'),
                ]),
                style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: -0.6),
              ),
              const SizedBox(height: 14),
              Text('I’ll help you do your missions, earn stars and get cool rewards.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 17, height: 1.4, color: Theme.of(context).colorScheme.onSurfaceVariant)),
              const Spacer(flex: 3),
              KidButton(label: 'Let’s go!', onPressed: () => Navigator.of(context).pop()),
            ]),
          ),
        ),
      );
}

/// KA5 — Woohoo! Stars landed.
class CelebrateScreen extends StatelessWidget {
  const CelebrateScreen({super.key, required this.session, required this.points, required this.line});
  final KidSession session;
  final int points;
  final String line;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final saving = s.data.savingFor(s.child.id);
    final unit = s.isPro ? 'points' : 'stars';
    return Scaffold(
      body: SafeArea(
        child: Confetti(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(26, 20, 26, 24),
            child: Column(children: [
              const Spacer(flex: 2),
              const Hugi(size: 170, mood: HugiMood.joy),
              const SizedBox(height: 18),
              const Text('Woohoo!', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: -0.6)),
              const SizedBox(height: 6),
              Text(line,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 17, color: Theme.of(context).colorScheme.onSurfaceVariant)),
              const SizedBox(height: 18),
              if (points > 0) StarPill(points, plus: true, large: true),
              const SizedBox(height: 14),
              Text(
                saving == null
                    ? '${s.points} $unit'
                    : '${s.points} $unit · ${saving.cost - s.points} to your ${saving.title.toLowerCase()}',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
              const Spacer(flex: 3),
              KidButton(label: 'Yay, thanks Hugi!', onPressed: () => Navigator.of(context).pop()),
            ]),
          ),
        ),
      ),
    );
  }
}
