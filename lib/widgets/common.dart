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
  const FamliqMark({super.key, this.size = 56});
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _HeartHugPainter()),
      );
}

class _HeartHugPainter extends CustomPainter {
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
    canvas.drawPath(left.shift(Offset(-1.6 * s, 0)), fill(FamliqColors.accent));
    canvas.drawPath(right.shift(Offset(1.6 * s, 0)), fill(const Color(0xFF9B94FB)));
    canvas.drawCircle(Offset(23 * s, 21 * s), 10 * s, fill(FamliqColors.accent));
    canvas.drawCircle(Offset(77 * s, 21 * s), 10 * s, fill(const Color(0xFF9B94FB)));
    canvas.drawCircle(Offset(50 * s, 39 * s), 8.5 * s, fill(const Color(0xFF7B6EF6)));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
