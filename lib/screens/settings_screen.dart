import 'package:flutter/material.dart';

import '../state/app_settings.dart';
import '../state/family_controller.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'help_screen.dart';
import 'privacy_screen.dart';

const famliqVersion = '0.4.0';

/// ST3 — Settings.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.family, required this.theme});
  final FamilyController family;
  final ThemeController theme;

  void _push(BuildContext context, Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  Future<void> _signOut(BuildContext context) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Sign out?'),
        content: Text('You can sign back in with ${family.email}.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialog).pop(false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.of(dialog).pop(true), child: const Text('Sign out')),
        ],
      ),
    );
    if (yes != true || !context.mounted) return;
    Navigator.of(context).popUntil((r) => r.isFirst);
    await family.api.signOut();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const SubPageBar(title: 'Settings'),
        body: ValueListenableBuilder<ThemeMode>(
          valueListenable: theme,
          builder: (context, _, __) => PageBody(children: [
            MenuGroup(children: [
              MenuRow(
                icon: Icons.light_mode_outlined,
                color: FamliqColors.warning,
                title: 'Appearance',
                value: theme.label,
                onTap: () => _push(context, AppearanceScreen(theme: theme)),
              ),
              const MenuRow(
                icon: Icons.language_rounded,
                color: FamliqColors.success,
                title: 'Language',
                value: 'English',
              ),
              const MenuRow(
                icon: Icons.calendar_month_outlined,
                color: FamliqColors.info,
                title: 'Connected calendars',
                subtitle: 'Google · Apple',
                trailing: SoonPill(),
              ),
              const MenuRow(
                icon: Icons.notifications_none_rounded,
                title: 'Push notifications',
                subtitle: 'Alerts on your phone',
                trailing: SoonPill(),
              ),
            ]),
            const SizedBox(height: 18),
            MenuGroup(children: [
              MenuRow(
                icon: Icons.shield_outlined,
                color: FamliqColors.info,
                title: 'Privacy & security',
                onTap: () => _push(context, PrivacyScreen(family: family)),
              ),
              MenuRow(
                icon: Icons.help_outline_rounded,
                color: FamliqColors.teal,
                title: 'Help & feedback',
                onTap: () => _push(context, HelpScreen(family: family)),
              ),
            ]),
            const SizedBox(height: 18),
            MenuGroup(children: [
              MenuRow(
                icon: Icons.logout_rounded,
                color: FamliqColors.danger,
                title: 'Sign out',
                subtitle: family.email,
                onTap: () => _signOut(context),
              ),
            ]),
            const SizedBox(height: 22),
            Text('Famliq $famliqVersion · Pilot',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ]),
        ),
      );
}

/// ST8 — Appearance.
class AppearanceScreen extends StatelessWidget {
  const AppearanceScreen({super.key, required this.theme});
  final ThemeController theme;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const SubPageBar(title: 'Appearance'),
        body: ValueListenableBuilder<ThemeMode>(
          valueListenable: theme,
          builder: (context, mode, _) => PageBody(children: [
            Row(children: [
              for (final (m, label) in const [
                (ThemeMode.light, 'Light'),
                (ThemeMode.dark, 'Dark'),
                (ThemeMode.system, 'System'),
              ]) ...[
                if (m != ThemeMode.light) const SizedBox(width: 10),
                Expanded(child: _ModeTile(mode: m, label: label, selected: mode == m, onTap: () => theme.set(m))),
              ],
            ]),
            const SizedBox(height: 16),
            Text('System follows your phone’s light or dark setting.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ]),
        ),
      );
}

class _ModeTile extends StatelessWidget {
  const _ModeTile({required this.mode, required this.label, required this.selected, required this.onTap});
  final ThemeMode mode;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  Widget _preview(bool dark) => Container(
        decoration: BoxDecoration(
          color: dark ? FamliqColors.canvasDark : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: dark ? FamliqColors.lineDark : FamliqColors.line),
        ),
        padding: const EdgeInsets.all(8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(width: 30, height: 7, decoration: BoxDecoration(color: FamliqColors.accent, borderRadius: BorderRadius.circular(4))),
          const SizedBox(height: 8),
          for (var i = 0; i < 2; i++) ...[
            Container(
              height: 18,
              decoration: BoxDecoration(
                color: dark ? FamliqColors.surfaceDark : FamliqColors.canvas,
                borderRadius: BorderRadius.circular(6),
              ),
            ),
            const SizedBox(height: 6),
          ],
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? scheme.primary : scheme.outlineVariant, width: selected ? 2 : 1),
        ),
        child: Column(children: [
          SizedBox(
            height: 92,
            child: switch (mode) {
              ThemeMode.light => _preview(false),
              ThemeMode.dark => _preview(true),
              ThemeMode.system => Row(children: [
                  Expanded(child: _preview(false)),
                  const SizedBox(width: 4),
                  Expanded(child: _preview(true)),
                ]),
            },
          ),
          const SizedBox(height: 10),
          Text(label, style: TextStyle(fontSize: 15, fontWeight: selected ? FontWeight.w600 : FontWeight.w500)),
        ]),
      ),
    );
  }
}
