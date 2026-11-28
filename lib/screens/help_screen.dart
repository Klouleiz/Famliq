import 'package:flutter/material.dart';

import '../state/family_controller.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// ST10 — Help & feedback.
class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key, required this.family});
  final FamilyController family;

  static const _faq = [
    (
      Icons.group_add_outlined,
      'How do I add my partner or a relative?',
      'The family organizer opens More › Invite family and enters the person’s email. Famliq makes a one-time code. '
          'Send it to them yourself, by WhatsApp or text. They create a Famliq account with that same email, tap '
          'Join with code and enter the code within 48 hours.'
    ),
    (
      Icons.directions_car_outlined,
      'How do school pickups work?',
      'The organizer assigns a pickup to someone in the family, with a day and time in the family’s timezone. '
          'That person sees it on Home and in Notifications, and taps Accept or Decline. Everyone in the family sees the answer.'
    ),
    (
      Icons.shield_outlined,
      'Who can see my family’s information?',
      'Only people who joined your family. Each family is private: other Famliq users can’t see it, and invite codes '
          'only work for the email they were made for.'
    ),
    (
      Icons.key_outlined,
      'I forgot my password',
      'On the sign-in screen, tap Forgot password. We email you a 6-digit code; enter it in the app with your new password.'
    ),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const SubPageBar(title: 'Help & feedback'),
        body: PageBody(children: [
          const GroupHeading('Popular'),
          SoftCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(children: [
              for (var i = 0; i < _faq.length; i++) ...[
                if (i > 0) const Divider(indent: 84, endIndent: 18),
                Theme(
                  data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    tilePadding: const EdgeInsets.fromLTRB(16, 6, 14, 6),
                    childrenPadding: const EdgeInsets.fromLTRB(84, 0, 20, 16),
                    leading: IconBadge(_faq[i].$1, size: 52),
                    title: Text(_faq[i].$2, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
                    children: [
                      Text(_faq[i].$3,
                          style: TextStyle(fontSize: 15, height: 1.4, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                    ],
                  ),
                ),
              ],
            ]),
          ),
          const SizedBox(height: 18),
          MenuGroup(children: [
            MenuRow(
              icon: Icons.chat_bubble_outline_rounded,
              color: FamliqColors.success,
              title: 'Send feedback',
              subtitle: 'Something wrong or confusing? Tell us',
              onTap: () => showFeedbackSheet(context, family),
            ),
            MenuRow(
              icon: Icons.star_outline_rounded,
              color: FamliqColors.warning,
              title: 'Suggest a feature',
              subtitle: 'What should Famliq do next?',
              onTap: () => showFeedbackSheet(context, family, idea: true),
            ),
          ]),
        ]),
      );
}

Future<void> showFeedbackSheet(BuildContext context, FamilyController family, {bool idea = false}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _FeedbackSheet(family: family, idea: idea),
    );

class _FeedbackSheet extends StatefulWidget {
  const _FeedbackSheet({required this.family, required this.idea});
  final FamilyController family;
  final bool idea;

  @override
  State<_FeedbackSheet> createState() => _FeedbackSheetState();
}

class _FeedbackSheetState extends State<_FeedbackSheet> {
  final _text = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final message = _text.text.trim();
    if (message.isEmpty) return;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b),
        () => widget.family.api.sendFeedback(widget.idea ? 'Idea: $message' : message));
    if (ok) {
      navigator.pop();
      messenger.showSnackBar(const SnackBar(content: Text('Thank you — the Famliq team will read it.')));
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(22, 0, 22, 22 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.idea ? 'Suggest a feature' : 'Send feedback', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 6),
          Text('It goes to the Famliq team with your account, so we can follow up.',
              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          const SizedBox(height: 16),
          TextField(
            controller: _text,
            autofocus: true,
            minLines: 4,
            maxLines: 8,
            maxLength: 2000,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(hintText: widget.idea ? 'I wish Famliq could…' : 'What happened?'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          BusyButton(label: 'Send', busy: _busy, onPressed: _text.text.trim().isEmpty ? null : _send),
        ]),
      );
}
