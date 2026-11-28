import 'package:flutter/material.dart';

import '../state/app_settings.dart';
import '../state/family_controller.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/invite_flow.dart';
import 'edit_profile_screen.dart';
import 'help_screen.dart';
import 'members_screen.dart';
import 'privacy_screen.dart';
import 'settings_screen.dart';

/// ST2 — More: you, your family, and everything else.
class MoreTab extends StatelessWidget {
  const MoreTab({super.key, required this.family, required this.theme, required this.onOpenNotifications});
  final FamilyController family;
  final ThemeController theme;
  final VoidCallback onOpenNotifications;

  void _push(BuildContext context, Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: family,
        builder: (context, _) {
          final scheme = Theme.of(context).colorScheme;
          final data = family.data;
          final people = data?.members.length;
          final needs = family.needsMe.length;
          final colorIndex = data?.colorIndex(family.userId) ?? 0;
          return PageBody(
            padding: const EdgeInsets.fromLTRB(22, 8, 22, tabBarClearance),
            children: [
              const PageTitle('More'),
              SoftCard(
                onTap: () => _push(context, EditProfileScreen(family: family)),
                padding: const EdgeInsets.fromLTRB(16, 18, 14, 18),
                child: Row(children: [
                  PersonAvatar(color: FamliqColors.people[colorIndex % FamliqColors.people.length], size: 68),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(family.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.3,
                            color: (family.myName ?? '').trim().isEmpty ? scheme.primary : scheme.onSurface,
                          )),
                      const SizedBox(height: 2),
                      Text('${family.roleLabel} · ${family.family.name}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 16, color: scheme.onSurfaceVariant)),
                    ]),
                  ),
                  Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
                ]),
              ),
              const SizedBox(height: 18),
              MenuGroup(children: [
                MenuRow(
                  icon: Icons.group_outlined,
                  title: 'Family members',
                  subtitle: people == null ? 'Loading…' : '$people ${people == 1 ? 'person' : 'people'}',
                  onTap: () => _push(context, MembersScreen(family: family)),
                ),
                if (family.isOwner)
                  MenuRow(
                    icon: Icons.add_rounded,
                    color: FamliqColors.success,
                    title: 'Invite family',
                    subtitle: 'Partner, relatives, a helper',
                    onTap: () => startInvite(context, family),
                  ),
                MenuRow(
                  icon: Icons.notifications_none_rounded,
                  color: FamliqColors.warning,
                  title: 'Notifications',
                  value: needs > 0 ? '$needs' : null,
                  onTap: onOpenNotifications,
                ),
              ]),
              const SizedBox(height: 18),
              const MenuGroup(children: [
                MenuRow(
                  icon: Icons.home_outlined,
                  color: FamliqColors.success,
                  title: 'Home services',
                  subtitle: 'AC, plumbing, cleaning · partner offers',
                  trailing: SoonPill(),
                ),
              ]),
              const SizedBox(height: 18),
              MenuGroup(children: [
                MenuRow(
                  icon: Icons.settings_outlined,
                  color: FamliqColors.muted,
                  title: 'Settings',
                  onTap: () => _push(context, SettingsScreen(family: family, theme: theme)),
                ),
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
            ],
          );
        },
      );
}
