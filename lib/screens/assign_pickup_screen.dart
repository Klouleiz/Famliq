import 'package:flutter/material.dart';

import '../data/famliq_api.dart';
import '../data/format.dart';
import '../data/models.dart';
import '../widgets/common.dart';

/// CA4 — New event, scoped to an assigned school pickup for the pilot.
class AssignPickupScreen extends StatefulWidget {
  const AssignPickupScreen({
    super.key,
    required this.api,
    required this.family,
    required this.members,
    required this.labelFor,
  });
  final FamliqApi api;
  final Family family;
  final List<Member> members;
  final String Function(String userId) labelFor;

  @override
  State<AssignPickupScreen> createState() => _AssignPickupScreenState();
}

class _AssignPickupScreenState extends State<AssignPickupScreen> {
  final _title = TextEditingController(text: 'School pickup');
  late String? _assignee = widget.members.isEmpty ? null : widget.members.first.userId;
  late DateTime _day = _defaultDay();
  TimeOfDay _time = const TimeOfDay(hour: 15, minute: 30);
  bool _busy = false;

  static DateTime _defaultDay() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day).add(Duration(days: now.hour >= 15 ? 1 : 0));
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _pickDay() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 1, now.month, now.day),
    );
    if (picked != null && mounted) setState(() => _day = picked);
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: _time);
    if (picked != null && mounted) setState(() => _time = picked);
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    final assignee = _assignee;
    if (title.isEmpty || title.length > 120) {
      showMessage(context, 'Add a short title (up to 120 characters).');
      return;
    }
    if (assignee == null) {
      showMessage(context, 'Choose who is doing the pickup.');
      return;
    }
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b), () {
      return widget.api.assignPickup(
        familyId: widget.family.id,
        assigneeId: assignee,
        title: title,
        localDue: localWallTime(_day, _time.hour, _time.minute),
      );
    });
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final dueText = friendlyDue('${_day.year}-${two(_day.month)}-${two(_day.day)} ${two(_time.hour)}:${two(_time.minute)}');
    return Scaffold(
      appBar: AppBar(title: const Text('Assign a pickup')),
      body: PageBody(children: [
        TextField(
          controller: _title,
          maxLength: 120,
          decoration: const InputDecoration(labelText: 'What', hintText: 'School pickup — Al Majaz gate'),
        ),
        const SectionLabel('When'),
        Card(
          child: Column(children: [
            ListTile(
              leading: const Icon(Icons.calendar_today_outlined),
              title: const Text('Day'),
              trailing: Text(dueText.split(' · ').first),
              onTap: _busy ? null : _pickDay,
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.schedule_outlined),
              title: const Text('Time'),
              trailing: Text('${two(_time.hour)}:${two(_time.minute)}'),
              onTap: _busy ? null : _pickTime,
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 8, 6, 0),
          child: Text('Times are in the family timezone (${widget.family.timezone}).',
              style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ),
        const SectionLabel('Who'),
        if (widget.members.isEmpty)
          const Text('Invite another adult first, then assign them a pickup.')
        else
          Card(
            child: Column(children: [
              for (final member in widget.members)
                ListTile(
                  // Plain icons instead of Radio widgets: the Radio API changed across recent Flutter releases.
                  leading: Icon(
                    member.userId == _assignee ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                    color: member.userId == _assignee ? Theme.of(context).colorScheme.primary : null,
                  ),
                  title: Text(widget.labelFor(member.userId)),
                  selected: member.userId == _assignee,
                  onTap: _busy ? null : () => setState(() => _assignee = member.userId),
                ),
            ]),
          ),
        const SizedBox(height: 24),
        BusyButton(label: 'Send to ${_assignee == null ? 'assignee' : widget.labelFor(_assignee!)}', busy: _busy, onPressed: _save),
        const SizedBox(height: 10),
        Text('They’ll be asked to accept or decline. You’ll see their answer in the briefing.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ]),
    );
  }
}
