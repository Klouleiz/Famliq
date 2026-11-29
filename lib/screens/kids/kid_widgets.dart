import 'package:flutter/material.dart';

import '../../data/kids.dart';
import '../../theme.dart';
import 'hugi.dart';

const kidOrange = Color(0xFFEA580C);
const kidYellow = Color(0xFFF7B928);
const kidStarText = Color(0xFF9A5B00);

/// A mission's icon from its title (bed, reading, homework, room …).
IconData missionIcon(String title) {
  final t = title.toLowerCase();
  bool has(List<String> words) => words.any(t.contains);
  if (has(['bed'])) return Icons.wb_sunny_outlined;
  if (has(['read', 'book', 'story'])) return Icons.menu_book_outlined;
  if (has(['homework', 'math', 'study', 'worksheet', 'spelling'])) return Icons.school_outlined;
  if (has(['room', 'tidy', 'clean', 'toys'])) return Icons.home_outlined;
  if (has(['table', 'dinner', 'dish', 'kitchen'])) return Icons.restaurant_outlined;
  if (has(['teeth', 'brush', 'shower', 'bath'])) return Icons.clean_hands_outlined;
  if (has(['plant', 'water', 'garden'])) return Icons.local_florist_outlined;
  if (has(['draw', 'paint', 'art', 'colour', 'color'])) return Icons.palette_outlined;
  if (has(['dog', 'cat', 'pet', 'feed'])) return Icons.pets_outlined;
  if (has(['practice', 'piano', 'music'])) return Icons.music_note_outlined;
  if (has(['run', 'football', 'swim', 'sport', 'walk'])) return Icons.directions_run_rounded;
  return Icons.star_outline_rounded;
}

Color missionColor(String title) {
  final i = missionIcon(title);
  if (i == Icons.school_outlined) return FamliqColors.teal;
  if (i == Icons.menu_book_outlined) return FamliqColors.info;
  if (i == Icons.wb_sunny_outlined) return FamliqColors.warning;
  if (i == Icons.palette_outlined) return FamliqColors.success;
  if (i == Icons.local_florist_outlined) return FamliqColors.success;
  if (i == Icons.restaurant_outlined) return kidOrange;
  return FamliqColors.accent;
}

IconData rewardIcon(String name) => switch (name) {
      'star' => Icons.star_outline_rounded,
      'moon' => Icons.dark_mode_outlined,
      'trophy' => Icons.emoji_events_outlined,
      'phone' => Icons.phone_android_rounded,
      'food' => Icons.icecream_outlined,
      'ticket' => Icons.local_activity_outlined,
      'game' => Icons.sports_esports_outlined,
      _ => Icons.card_giftcard_rounded,
    };

Color rewardColor(String name) => switch (name) {
      'star' => FamliqColors.warning,
      'moon' => FamliqColors.accent,
      'trophy' => FamliqColors.success,
      'phone' => FamliqColors.info,
      'food' => kidOrange,
      'ticket' => FamliqColors.teal,
      'game' => FamliqColors.accent,
      _ => FamliqColors.danger,
    };

IconData badgeIcon(String? badge) => switch (badge) {
      'hard_worker' => Icons.bolt_rounded,
      'focused' => Icons.visibility_outlined,
      'kind' => Icons.favorite_border_rounded,
      'helpful' => Icons.groups_2_outlined,
      _ => Icons.favorite_border_rounded,
    };

Color badgeColor(String? badge) => switch (badge) {
      'hard_worker' => kidOrange,
      'focused' => FamliqColors.accent,
      'kind' => FamliqColors.danger,
      'helpful' => FamliqColors.success,
      _ => FamliqColors.danger,
    };

/// Stars (Play) or points (Pro) in a little yellow pill.
class StarPill extends StatelessWidget {
  const StarPill(this.points, {super.key, this.plus = false, this.large = false, this.faded = false});
  final int points;
  final bool plus;
  final bool large;
  final bool faded;

  @override
  Widget build(BuildContext context) => Opacity(
        opacity: faded ? 0.5 : 1,
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: large ? 22 : 8, vertical: large ? 10 : 3),
          decoration: BoxDecoration(
            color: const Color(0xFFFFD24D),
            borderRadius: BorderRadius.circular(large ? 22 : 10),
            boxShadow: large ? const [BoxShadow(color: Color(0xFFE0A800), offset: Offset(0, 4))] : null,
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.star_outline_rounded, size: large ? 30 : 14, color: kidStarText),
            const SizedBox(width: 4),
            Text('${plus ? '+' : ''}$points',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: large ? 30 : 12, color: kidStarText)),
          ]),
        ),
      );
}

class StreakPill extends StatelessWidget {
  const StreakPill(this.days, {super.key, this.label});
  final int days;
  final String? label;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(color: kidOrange, borderRadius: BorderRadius.circular(12)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.bolt_rounded, size: 15, color: Colors.white),
          const SizedBox(width: 2),
          Text(label ?? '$days', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Colors.white)),
        ]),
      );
}

/// The kids app's chunky button with a 3D edge.
class KidButton extends StatelessWidget {
  const KidButton({super.key, required this.label, required this.onPressed, this.icon, this.color = FamliqColors.accent, this.busy = false});
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Color color;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final on = onPressed != null && !busy;
    final edge = Color.lerp(color, Colors.black, 0.25)!;
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: on ? onPressed : null,
        child: Opacity(
          opacity: on || busy ? 1 : 0.5,
          child: Container(
            height: 58,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(22),
              boxShadow: [BoxShadow(color: edge, offset: const Offset(0, 5))],
            ),
            alignment: Alignment.center,
            child: busy
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                : Row(mainAxisSize: MainAxisSize.min, children: [
                    if (icon != null) ...[Icon(icon, color: Colors.white, size: 20), const SizedBox(width: 8)],
                    Flexible(
                      child: Text(label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700)),
                    ),
                  ]),
          ),
        ),
      ),
    );
  }
}

/// Hugi with a speech bubble.
class HugiSays extends StatelessWidget {
  const HugiSays(this.text, {super.key, this.mood = HugiMood.happy, this.size = 64, this.highlight});
  final String text;
  final HugiMood mood;
  final double size;

  /// A word in [text] to colour (e.g. the number of missions left).
  final String? highlight;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = TextStyle(fontSize: 15, height: 1.35, color: scheme.onSurface, fontWeight: FontWeight.w500);
    final h = highlight;
    final i = h == null ? -1 : text.indexOf(h);
    return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Hugi(size: size, mood: mood),
      const SizedBox(width: 8),
      Expanded(
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(18),
              topRight: Radius.circular(18),
              bottomRight: Radius.circular(18),
              bottomLeft: Radius.circular(4),
            ),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: i < 0
              ? Text(text, style: style)
              : Text.rich(TextSpan(style: style, children: [
                  TextSpan(text: text.substring(0, i)),
                  TextSpan(text: h, style: const TextStyle(color: FamliqColors.accent, fontWeight: FontWeight.w800)),
                  TextSpan(text: text.substring(i + h!.length)),
                ])),
        ),
      ),
    ]);
  }
}

/// A rounded square icon (missions, rewards, tiles).
class KidIcon extends StatelessWidget {
  const KidIcon(this.icon, {super.key, required this.color, this.size = 48, this.filled = false});
  final IconData icon;
  final Color color;
  final double size;
  final bool filled;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: filled ? color : Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(size * 0.32),
          border: filled ? null : Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        ),
        child: Icon(icon, color: filled ? Colors.white : color, size: size * 0.5),
      );
}

/// The round check on a mission: empty, waiting, or done.
class MissionCheck extends StatelessWidget {
  const MissionCheck({super.key, required this.state, this.color = FamliqColors.accent});

  /// 'todo', 'review', 'done', 'redo'
  final String state;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final done = state == 'done';
    final review = state == 'review';
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: done ? FamliqColors.success : (review ? FamliqColors.warning.withValues(alpha: 0.14) : Colors.transparent),
        border: done ? null : Border.all(color: review ? FamliqColors.warning : color, width: 3),
      ),
      child: done
          ? const Icon(Icons.check_rounded, color: Colors.white, size: 20)
          : review
              ? const Icon(Icons.hourglass_bottom_rounded, color: FamliqColors.warning, size: 17)
              : null,
    );
  }
}

String runState(MissionRun? r) => switch (r?.status) {
      null => 'todo',
      RunStatus.review => 'review',
      RunStatus.approved => 'done',
      RunStatus.redo => 'redo',
    };

// ── Badges (KA11, KA12, KP9) — worked out from what the child has done ──

class KidBadge {
  const KidBadge(this.id, this.name, this.icon, this.color, this.how);
  final String id;
  final String name;
  final IconData icon;
  final Color color;
  final String how;
}

const kidBadges = [
  KidBadge('early_bird', 'Early bird', Icons.wb_sunny_outlined, kidOrange, 'Finish a mission before 8 AM'),
  KidBadge('bookworm', 'Bookworm', Icons.menu_book_outlined, FamliqColors.info, 'Finish 3 reading missions'),
  KidBadge('tidy_pro', 'Tidy pro', Icons.home_outlined, FamliqColors.success, 'Finish 5 tidy-up missions'),
  KidBadge('on_fire', 'On fire', Icons.bolt_rounded, kidOrange, '5 days of missions in a row'),
  KidBadge('helper', 'Helper', Icons.star_outline_rounded, FamliqColors.accent, 'Get a “Helpful” cheer'),
  KidBadge('champion', 'Champion', Icons.emoji_events_outlined, FamliqColors.warning, 'Finish a family challenge'),
  KidBadge('kind_heart', 'Kind heart', Icons.favorite_border_rounded, FamliqColors.danger, 'Get a “Kind” cheer'),
  KidBadge('hard_worker', 'Hard worker', Icons.fitness_center_rounded, FamliqColors.teal, 'Get a “Hard worker” cheer'),
  KidBadge('saver', 'Smart saver', Icons.savings_outlined, FamliqColors.success, 'Save up 200 stars'),
  KidBadge('fifty', 'Fifty', Icons.military_tech_outlined, FamliqColors.accent, 'Finish 50 missions'),
];

Set<String> earnedBadges(KidsData d, String childId, DateTime today) {
  final mine = d.runs.where((r) => r.childId == childId && r.status == RunStatus.approved).toList();
  String title(MissionRun r) => (d.mission(r.missionId)?.title ?? '').toLowerCase();
  final out = <String>{};
  if (mine.any((r) => r.doneAt != null && r.doneAt!.toLocal().hour < 8)) out.add('early_bird');
  if (mine.where((r) => title(r).contains('read')).length >= 3) out.add('bookworm');
  if (mine.where((r) => ['tidy', 'room', 'bed', 'clean'].any(title(r).contains)).length >= 5) out.add('tidy_pro');
  if (d.streak(childId, today) >= 5) out.add('on_fire');
  final cheers = d.cheers.where((c) => c.childId == childId).map((c) => c.badge).toSet();
  if (cheers.contains('helpful')) out.add('helper');
  if (cheers.contains('kind')) out.add('kind_heart');
  if (cheers.contains('hard_worker')) out.add('hard_worker');
  for (final c in d.challenges) {
    if (c.people.contains(childId) && d.checkinDays(c.id, childId) >= c.days) out.add('champion');
  }
  if (d.balance(childId) >= 200) out.add('saver');
  if (mine.length >= 50) out.add('fifty');
  return out;
}

/// "Level 4 · Super Helper"
String levelName(int level) => switch (level) {
      1 => 'Starter',
      2 => 'Helper',
      3 => 'Go-getter',
      4 => 'Super Helper',
      5 => 'Star',
      6 => 'Bright Star',
      7 => 'Rising Star',
      8 => 'Team Captain',
      9 => 'Legend',
      _ => level < 1 ? 'Starter' : 'Superstar',
    };
