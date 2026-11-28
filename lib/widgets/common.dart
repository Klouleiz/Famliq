import 'package:flutter/material.dart';

import '../data/famliq_api.dart';
import '../theme.dart';

void showMessage(BuildContext context, String message) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  messenger?.hideCurrentSnackBar();
  messenger?.showSnackBar(SnackBar(content: Text(message)));
}

/// Runs [action] with a busy flag and turns errors into a snackbar.
/// Returns true when the action completed without an error.
Future<bool> guarded(
  BuildContext context,
  Future<void> Function() action, {
  required void Function(bool busy) setBusy,
}) async {
  setBusy(true);
  try {
    await action();
    return true;
  } catch (error) {
    if (context.mounted) showMessage(context, friendlyError(error));
    return false;
  } finally {
    if (context.mounted) setBusy(false);
  }
}

/// Centered, width-limited page body used by every screen.
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.children, this.padding = const EdgeInsets.fromLTRB(22, 8, 22, 28)});
  final List<Widget> children;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(padding: padding, children: children),
          ),
        ),
      );
}

class ScreenTitle extends StatelessWidget {
  const ScreenTitle(this.title, {super.key, this.subtitle});
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: text.headlineMedium),
        if (subtitle != null) ...[
          const SizedBox(height: 10),
          Text(subtitle!, style: text.bodyLarge?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ],
      ]),
    );
  }
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.label, {super.key, this.trailing});
  final String label;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
        child: Row(children: [
          Expanded(
            child: Text(
              label.toUpperCase(),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.2,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          if (trailing != null) trailing!,
        ]),
      );
}

/// Round icon badge from the handoff (40px circle, tinted background).
class IconBadge extends StatelessWidget {
  const IconBadge(this.icon, {super.key, this.color = FamliqColors.accent, this.size = 40});
  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: color.withValues(alpha: 0.13), shape: BoxShape.circle),
        child: Icon(icon, color: color, size: size * 0.5),
      );
}

class StatusPill extends StatelessWidget {
  const StatusPill(this.label, {super.key, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
        child: Text(label, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
      );
}

class BusyButton extends StatelessWidget {
  const BusyButton({super.key, required this.label, required this.busy, required this.onPressed});
  final String label;
  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
        onPressed: busy ? null : onPressed,
        child: busy
            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4))
            : Text(label),
      );
}

/// Heart Hug mark from the brand guidelines (two parents, one child).
class FamliqMark extends StatelessWidget {
  const FamliqMark({super.key, this.size = 56, this.onAccent = false});
  final double size;

  /// White version for use on the accent colour (centre nav button).
  final bool onAccent;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _HeartHugPainter(onAccent: onAccent)),
      );
}

class _HeartHugPainter extends CustomPainter {
  _HeartHugPainter({this.onAccent = false});
  final bool onAccent;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 84;
    canvas.translate(-8 * s, -8 * s);
    Paint fill(Color color) => Paint()..color = color;
    final left = Path()
      ..moveTo(50 * s, 90 * s)
      ..cubicTo(28 * s, 76 * s, 12 * s, 62 * s, 12 * s, 46 * s)
      ..cubicTo(12 * s, 40 * s, 15 * s, 36 * s, 19 * s, 34 * s)
      ..cubicTo(26 * s, 40 * s, 36 * s, 44 * s, 44 * s, 50 * s)
      ..cubicTo(47 * s, 52 * s, 49 * s, 55 * s, 50 * s, 58 * s)
      ..close();
    final right = Path()
      ..moveTo(50 * s, 90 * s)
      ..cubicTo(72 * s, 76 * s, 88 * s, 62 * s, 88 * s, 46 * s)
      ..cubicTo(88 * s, 40 * s, 85 * s, 36 * s, 81 * s, 34 * s)
      ..cubicTo(74 * s, 40 * s, 64 * s, 44 * s, 56 * s, 50 * s)
      ..cubicTo(53 * s, 52 * s, 51 * s, 55 * s, 50 * s, 58 * s)
      ..close();
    final a = onAccent ? Colors.white : FamliqColors.accent;
    final b = onAccent ? const Color(0xFFD9D4FF) : const Color(0xFF9B94FB);
    final c = onAccent ? const Color(0xFFEDEAFF) : const Color(0xFF7B6EF6);
    canvas.drawPath(left.shift(Offset(-1.6 * s, 0)), fill(a));
    canvas.drawPath(right.shift(Offset(1.6 * s, 0)), fill(b));
    canvas.drawCircle(Offset(23 * s, 21 * s), 10 * s, fill(a));
    canvas.drawCircle(Offset(77 * s, 21 * s), 10 * s, fill(b));
    canvas.drawCircle(Offset(50 * s, 39 * s), 8.5 * s, fill(c));
  }

  @override
  bool shouldRepaint(covariant _HeartHugPainter oldDelegate) => oldDelegate.onAccent != onAccent;
}


/// Bottom space so the last card scrolls clear of the floating tab bar.
const tabBarClearance = 132.0;

/// White rounded card with the handoff's hairline border and soft shadow.
class SoftCard extends StatelessWidget {
  const SoftCard({super.key, required this.child, this.padding = EdgeInsets.zero, this.onTap, this.color});
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final radius = BorderRadius.circular(24);
    return Container(
      decoration: BoxDecoration(
        color: color ?? scheme.surface,
        borderRadius: radius,
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: dark ? 1 : 0.7)),
        boxShadow: dark
            ? null
            : const [BoxShadow(color: Color(0x0F1E1B4B), blurRadius: 18, offset: Offset(0, 6))],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// ST2-style group of rows inside one card, with dividers inset past the icons.
class MenuGroup extends StatelessWidget {
  const MenuGroup({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) rows.add(const Divider(indent: 84, endIndent: 18));
      rows.add(children[i]);
    }
    return SoftCard(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: rows));
  }
}

class MenuRow extends StatelessWidget {
  const MenuRow({
    super.key,
    required this.icon,
    required this.title,
    this.color = FamliqColors.accent,
    this.subtitle,
    this.value,
    this.trailing,
    this.onTap,
    this.titleColor,
  });
  final IconData icon;
  final Color color;
  final String title;
  final String? subtitle;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? titleColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
        child: Row(children: [
          IconBadge(icon, color: color, size: 52),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w500, color: titleColor ?? scheme.onSurface)),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
              ],
            ]),
          ),
          if (value != null) ...[
            const SizedBox(width: 8),
            Flexible(
              child: Text(value!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: TextStyle(fontSize: 16, color: scheme.onSurfaceVariant)),
            ),
          ],
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
          if (trailing == null && onTap != null) ...[
            const SizedBox(width: 6),
            Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
          ],
        ]),
      ),
    );
  }
}

/// 44px round white button used for back, add and settings in the handoff.
class RoundIconButton extends StatelessWidget {
  const RoundIconButton({super.key, required this.icon, required this.onPressed, required this.tooltip, this.badge});
  final IconData icon;
  final VoidCallback? onPressed;
  final String tooltip;
  final int? badge;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Tooltip(
      message: tooltip,
      child: Stack(clipBehavior: Clip.none, children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: scheme.surface,
            shape: BoxShape.circle,
            border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.7)),
            boxShadow: dark ? null : const [BoxShadow(color: Color(0x141E1B4B), blurRadius: 12, offset: Offset(0, 4))],
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onPressed,
              child: Icon(icon, size: 22, color: scheme.onSurface),
            ),
          ),
        ),
        if (badge != null && badge! > 0)
          Positioned(
            right: -2,
            top: -2,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(color: FamliqColors.danger, borderRadius: BorderRadius.circular(10)),
              child: Text('${badge!}', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
            ),
          ),
      ]),
    );
  }
}

/// Large tab title ("More", "Family") with an optional round action on the right.
class PageTitle extends StatelessWidget {
  const PageTitle(this.title, {super.key, this.action});
  final String title;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 18, 0, 20),
        child: Row(children: [
          Expanded(child: Text(title, style: Theme.of(context).textTheme.headlineLarge)),
          if (action != null) action!,
        ]),
      );
}

/// Sub-page header: round back (or close) button, centred title, optional action on the right.
class SubPageBar extends StatelessWidget implements PreferredSizeWidget {
  const SubPageBar({super.key, required this.title, this.action, this.close = false});
  final String title;
  final Widget? action;

  /// Shows an × instead of a back chevron (full-screen forms).
  final bool close;

  @override
  Size get preferredSize => const Size.fromHeight(76);

  @override
  Widget build(BuildContext context) => SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
          child: Stack(alignment: Alignment.center, children: [
            Align(
              alignment: Alignment.centerLeft,
              child: RoundIconButton(
                icon: close ? Icons.close_rounded : Icons.chevron_left_rounded,
                tooltip: close ? 'Close' : 'Back',
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 76),
              child: Text(title,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: 18)),
            ),
            if (action != null) Align(alignment: Alignment.centerRight, child: action),
          ]),
        ),
      );
}

/// Round person avatar tinted by the member's position in the family.
class PersonAvatar extends StatelessWidget {
  const PersonAvatar({super.key, required this.color, this.size = 52});
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: color.withValues(alpha: 0.14), shape: BoxShape.circle),
        child: Icon(Icons.person_rounded, color: color, size: size * 0.58),
      );
}

class SoonPill extends StatelessWidget {
  const SoonPill({super.key});

  @override
  Widget build(BuildContext context) => const StatusPill('Soon', color: FamliqColors.muted);
}

/// Heading inside a page ("Together", "Invites", "Today").
class GroupHeading extends StatelessWidget {
  const GroupHeading(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 26, 4, 12),
        child: Row(children: [
          Expanded(
            child: Text(text,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontSize: 22, letterSpacing: -0.4)),
          ),
          if (trailing != null) trailing!,
        ]),
      );
}

/// Pill segmented control (Active / Finished, Upcoming / Past …).
class Segmented extends StatelessWidget {
  const Segmented({super.key, required this.labels, required this.index, required this.onChanged});
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SoftCard(
      padding: const EdgeInsets.all(5),
      child: Row(children: [
        for (var i = 0; i < labels.length; i++)
          Expanded(
            child: GestureDetector(
              onTap: () => onChanged(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(vertical: 11),
                decoration: BoxDecoration(
                  color: index == i ? FamliqColors.accent : Colors.transparent,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Text(labels[i],
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: index == i ? Colors.white : scheme.onSurfaceVariant,
                    )),
              ),
            ),
          ),
      ]),
    );
  }
}
