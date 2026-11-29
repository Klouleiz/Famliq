import 'package:flutter/material.dart';

import '../data/famliq_api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'kids/kid_link.dart';
import 'sign_in_screen.dart';

/// ON2 — Welcome.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key, required this.api});
  final FamliqApi api;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    void open(AuthMode mode) => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => SignInScreen(api: api, mode: mode),
        ));
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 28, 22, 28),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  const FamliqMark(size: 36),
                  const SizedBox(width: 8),
                  Text('Famliq', style: text.titleLarge),
                ]),
                const SizedBox(height: 40),
                Text.rich(
                  TextSpan(children: [
                    const TextSpan(text: 'Family life,\n'),
                    TextSpan(text: 'finally in sync.', style: TextStyle(color: scheme.primary)),
                  ]),
                  style: text.displaySmall?.copyWith(fontWeight: FontWeight.w600, letterSpacing: -1.2, height: 1.08),
                ),
                const SizedBox(height: 14),
                Text('Everything your family runs on, in one calm place.',
                    style: text.bodyLarge?.copyWith(color: scheme.onSurfaceVariant)),
                const SizedBox(height: 28),
                const _Feature(icon: Icons.directions_car_outlined, color: FamliqColors.accent,
                    title: 'School pickups', subtitle: 'Assign a run, get a clear yes or no'),
                const SizedBox(height: 10),
                const _Feature(icon: Icons.lock_outline, color: FamliqColors.success,
                    title: 'Private by default', subtitle: 'Only people you invite can see your family'),
                const Spacer(),
                FilledButton(onPressed: () => open(AuthMode.create), child: const Text('Create a family account')),
                const SizedBox(height: 12),
                OutlinedButton(onPressed: () => open(AuthMode.signIn), child: const Text('I already have an account')),
                const SizedBox(height: 4),
                TextButton.icon(
                  onPressed: () => startKidPhone(context, api),
                  icon: const Icon(Icons.child_care_rounded, size: 20),
                  label: const Text('This is my child’s phone'),
                ),
                const SizedBox(height: 6),
                Text('Invited to a family? Create your account with the invited email, then join with your code.',
                    textAlign: TextAlign.center,
                    style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _Feature extends StatelessWidget {
  const _Feature({required this.icon, required this.color, required this.title, required this.subtitle});
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            IconBadge(icon, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: Theme.of(context).textTheme.titleSmall),
                Text(subtitle, style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurfaceVariant)),
              ]),
            ),
          ]),
        ),
      );
}
