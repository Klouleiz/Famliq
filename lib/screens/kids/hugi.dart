import 'dart:math' as math;

import 'package:flutter/material.dart';

enum HugiMood { happy, joy, sleepy, unsure, proud }

/// Hugi — the kids app buddy: a round purple friend with a heart on top.
class Hugi extends StatelessWidget {
  const Hugi({super.key, this.size = 120, this.mood = HugiMood.happy, this.crown = false});
  final double size;
  final HugiMood mood;
  final bool crown;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _HugiPainter(mood, crown)),
      );
}

class _HugiPainter extends CustomPainter {
  _HugiPainter(this.mood, this.crown);
  final HugiMood mood;
  final bool crown;

  static const body = Color(0xFF6D4CE6);
  static const bodyDark = Color(0xFF5636C9);
  static const belly = Color(0xFFA996F5);
  static const cheek = Color(0xFFF58BB0);
  static const heart = Color(0xFFF36C9B);
  static const ink = Color(0xFF1E1636);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 100;
    canvas.save();
    canvas.scale(s);
    final fill = Paint()..isAntiAlias = true;

    // Shadow
    fill.color = const Color(0x22000000);
    canvas.drawOval(const Rect.fromLTWH(24, 90, 52, 7), fill);

    // Ears / little horns
    fill.color = bodyDark;
    final left = Path()
      ..moveTo(20, 40)
      ..quadraticBezierTo(6, 26, 10, 14)
      ..quadraticBezierTo(22, 20, 32, 30)
      ..close();
    final right = Path()
      ..moveTo(80, 40)
      ..quadraticBezierTo(94, 26, 90, 14)
      ..quadraticBezierTo(78, 20, 68, 30)
      ..close();
    canvas.drawPath(left, fill);
    canvas.drawPath(right, fill);

    // Arms
    fill.color = bodyDark;
    if (mood == HugiMood.joy || mood == HugiMood.proud) {
      canvas.drawOval(Rect.fromCenter(center: const Offset(13, 52), width: 14, height: 22), fill);
      canvas.drawOval(Rect.fromCenter(center: const Offset(87, 52), width: 14, height: 22), fill);
    } else {
      canvas.drawOval(Rect.fromCenter(center: const Offset(16, 66), width: 13, height: 18), fill);
      canvas.drawOval(Rect.fromCenter(center: const Offset(84, 66), width: 13, height: 18), fill);
    }

    // Body
    fill.shader = const RadialGradient(
      center: Alignment(-0.3, -0.4),
      radius: 0.9,
      colors: [Color(0xFF8063F0), body],
    ).createShader(const Rect.fromLTWH(14, 22, 72, 72));
    canvas.drawOval(const Rect.fromLTWH(14, 24, 72, 68), fill);
    fill.shader = null;

    // Belly
    fill.color = belly;
    canvas.drawOval(const Rect.fromLTWH(31, 62, 38, 26), fill);

    // Feet
    fill.color = bodyDark;
    canvas.drawOval(const Rect.fromLTWH(28, 86, 16, 8), fill);
    canvas.drawOval(const Rect.fromLTWH(56, 86, 16, 8), fill);

    // Heart on top (or a crown)
    if (crown) {
      fill.color = const Color(0xFFF7B928);
      final c = Path()
        ..moveTo(36, 26)
        ..lineTo(38, 12)
        ..lineTo(44, 19)
        ..lineTo(50, 9)
        ..lineTo(56, 19)
        ..lineTo(62, 12)
        ..lineTo(64, 26)
        ..close();
      canvas.drawPath(c, fill);
    } else {
      fill.color = heart;
      final h = Path()
        ..moveTo(50, 28)
        ..cubicTo(40, 22, 41, 12, 47, 13)
        ..cubicTo(49, 13, 50, 15, 50, 16)
        ..cubicTo(50, 15, 51, 13, 53, 13)
        ..cubicTo(59, 12, 60, 22, 50, 28)
        ..close();
      canvas.drawPath(h, fill);
    }

    // Cheeks
    fill.color = cheek.withValues(alpha: 0.75);
    canvas.drawOval(const Rect.fromLTWH(22, 56, 12, 7), fill);
    canvas.drawOval(const Rect.fromLTWH(66, 56, 12, 7), fill);

    // Eyes
    final stroke = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3
      ..color = ink;
    switch (mood) {
      case HugiMood.joy || HugiMood.proud:
        canvas.drawArc(const Rect.fromLTWH(30, 42, 14, 12), math.pi, math.pi, false, stroke);
        canvas.drawArc(const Rect.fromLTWH(56, 42, 14, 12), math.pi, math.pi, false, stroke);
      case HugiMood.sleepy:
        canvas.drawArc(const Rect.fromLTWH(30, 40, 14, 10), 0.15, math.pi - 0.3, false, stroke);
        canvas.drawArc(const Rect.fromLTWH(56, 40, 14, 10), 0.15, math.pi - 0.3, false, stroke);
      case HugiMood.happy || HugiMood.unsure:
        for (final x in const [37.0, 63.0]) {
          fill.color = Colors.white;
          canvas.drawCircle(Offset(x, 47), 9, fill);
          fill.color = ink;
          final dy = mood == HugiMood.unsure ? 2.0 : 0.0;
          canvas.drawCircle(Offset(x + 1, 48 + dy), 5, fill);
          fill.color = Colors.white;
          canvas.drawCircle(Offset(x + 2.6, 45.8 + dy), 1.8, fill);
        }
    }

    // Mouth
    switch (mood) {
      case HugiMood.joy || HugiMood.proud:
        fill.color = ink;
        final m = Path()
          ..moveTo(40, 60)
          ..quadraticBezierTo(50, 61, 60, 60)
          ..quadraticBezierTo(58, 72, 50, 72)
          ..quadraticBezierTo(42, 72, 40, 60)
          ..close();
        canvas.drawPath(m, fill);
        fill.color = cheek;
        canvas.drawOval(const Rect.fromLTWH(45, 66, 10, 5), fill);
      case HugiMood.sleepy:
        stroke.strokeWidth = 2.4;
        canvas.drawArc(const Rect.fromLTWH(46, 60, 8, 5), 0, math.pi, false, stroke);
      case HugiMood.unsure:
        stroke.strokeWidth = 2.4;
        canvas.drawArc(const Rect.fromLTWH(44, 61, 12, 6), math.pi, math.pi, false, stroke);
      case HugiMood.happy:
        stroke.strokeWidth = 2.6;
        canvas.drawArc(const Rect.fromLTWH(43, 56, 14, 10), 0.2, math.pi - 0.4, false, stroke);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HugiPainter old) => old.mood != mood || old.crown != crown;
}

/// Little confetti pieces behind celebrations (KA5, KA12, KA14).
class Confetti extends StatelessWidget {
  const Confetti({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _ConfettiPainter(), child: child);
}

class _ConfettiPainter extends CustomPainter {
  static const colors = [Color(0xFF6D4CE6), Color(0xFFE11D48), Color(0xFFF7B928), Color(0xFF2563EB), Color(0xFF059669), Color(0xFFEA580C)];

  @override
  void paint(Canvas canvas, Size size) {
    final r = math.Random(7);
    final p = Paint();
    for (var i = 0; i < 26; i++) {
      p.color = colors[i % colors.length];
      final x = r.nextDouble() * size.width, y = r.nextDouble() * size.height * 0.7;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(r.nextDouble() * math.pi);
      canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-4, -2.5, 8, 5), const Radius.circular(2)), p);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => false;
}
