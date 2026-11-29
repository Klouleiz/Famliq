import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/kids.dart';
import '../../data/models.dart';
import '../../data/school.dart' show clock12;
import '../../state/family_controller.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/people.dart';
import '../school/homework_screens.dart' show fieldLabel, confirmRemove, listCard;
import 'kid_widgets.dart';

String _hhmm(TimeOfDay t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
TimeOfDay _tod(String hhmm) {
  final p = hhmm.split(':');
  return TimeOfDay(hour: int.tryParse(p[0]) ?? 0, minute: int.tryParse(p.length > 1 ? p[1] : '0') ?? 0);
}

/// Kid chips (one or several).
class KidChips extends StatelessWidget {
  const KidChips({super.key, required this.family, required this.selected, required this.onChanged, this.multi = false});
  final FamilyController family;
  final Set<String> selected;
  final ValueChanged<Set<String>>? onChanged;
  final bool multi;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final k in family.kids)
        FilterChip(
          avatar: Icon(Icons.face_rounded, size: 18, color: personColor(family, k.id)),
          label: Text(k.name),
          selected: selected.contains(k.id),
          showCheckmark: false,
          selectedColor: scheme.secondaryContainer,
          side: BorderSide(color: selected.contains(k.id) ? scheme.primary : scheme.outlineVariant),
          onSelected: onChanged == null
              ? null
              : (on) {
                  if (!multi) return onChanged!({k.id});
                  final next = {...selected};
                  on ? next.add(k.id) : next.remove(k.id);
                  onChanged!(next);
                },
        ),
    ]);
  }
}

Widget _chips(BuildContext context, List<String> labels, String? selected, ValueChanged<String> onTap) {
  final scheme = Theme.of(context).colorScheme;
  return Wrap(spacing: 8, runSpacing: 8, children: [
    for (final l in labels)
      ChoiceChip(
        label: Text(l),
        selected: selected == l,
        showCheckmark: false,
        selectedColor: scheme.secondaryContainer,
        side: BorderSide(color: selected == l ? scheme.primary : scheme.outlineVariant),
        onSelected: (_) => onTap(l),
      ),
  ]);
}

// ── KD3 New / edit mission ────────────────────────────────────────────────

class MissionEditor extends StatefulWidget {
  const MissionEditor({super.key, required this.family, this.childId, this.mission});
  final FamilyController family;
  final String? childId;
  final KidMission? mission;

  @override
  State<MissionEditor> createState() => _MissionEditorState();
}

class _MissionEditorState extends State<MissionEditor> {
  late final _title = TextEditingController(text: widget.mission?.title ?? '');
  late Set<String> _for = {widget.mission?.childId ?? widget.childId ?? widget.family.kids.first.id};
  late int _points = widget.mission?.points ?? 10;
  late List<int> _days = widget.mission?.days ?? const [1, 2, 3, 4, 5, 6, 7];
  late DateTime? _dueOn = widget.mission?.dueOn;
  late String? _dueTime = widget.mission?.dueTime;
  late bool _photo = widget.mission?.needsPhoto ?? false;
  bool _busy = false;

  static const _ideas = ['Make your bed', 'Set the table', 'Read 20 min', 'Tidy your room', 'Brush teeth', 'Water the plants'];

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) return showMessage(context, 'Give the mission a name.');
    if (_for.isEmpty) return showMessage(context, 'Choose who it’s for.');
    final f = widget.family;
    final m = KidMission(
      id: widget.mission?.id ?? '',
      childId: _for.first,
      title: title,
      points: _points,
      days: _days,
      dueOn: _days.isEmpty ? (_dueOn ?? f.familyToday()) : null,
      dueTime: _dueTime,
      needsPhoto: _photo,
      createdBy: widget.mission?.createdBy,
    );
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b), () => f.saveMission(m, forChildren: _for.toList()));
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  Future<void> _delete() async {
    final m = widget.mission!;
    if (!await confirmRemove(context, 'Remove “${m.title}”?', 'Points already earned stay.') || !mounted) return;
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b), () => widget.family.deleteMission(m));
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  Future<void> _repeat() async {
    final picked = await showModalBottomSheet<List<int>>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => _RepeatSheet(days: _days),
    );
    if (picked == null || !mounted) return;
    if (picked.isEmpty) {
      final f = widget.family;
      final day = await showDatePicker(
        context: context,
        initialDate: _dueOn ?? f.familyToday(),
        firstDate: f.familyToday(),
        lastDate: f.familyToday().add(const Duration(days: 365)),
      );
      if (day == null) return;
      setState(() {
        _days = const [];
        _dueOn = DateTime.utc(day.year, day.month, day.day);
      });
    } else {
      setState(() => _days = picked);
    }
  }

  Future<void> _due() async {
    final t = await showTimePicker(context: context, initialTime: _tod(_dueTime ?? '18:00'));
    if (t != null) setState(() => _dueTime = _hhmm(t));
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.family;
    final edit = widget.mission != null;
    return Scaffold(
      appBar: SubPageBar(
        title: edit ? 'Edit mission' : 'New mission',
        close: true,
        action: TextButton(onPressed: _busy ? null : _save, child: const Text('Save')),
      ),
      body: PageBody(children: [
        TextField(
          controller: _title,
          autofocus: !edit,
          maxLength: 80,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Water the plants', counterText: ''),
        ),
        const SizedBox(height: 12),
        if (!edit) _chips(context, _ideas, null, (l) => setState(() => _title.text = l)),
        const SizedBox(height: 18),
        fieldLabel(context, 'For'),
        KidChips(family: f, selected: _for, multi: !edit, onChanged: edit ? null : (v) => setState(() => _for = v)),
        const SizedBox(height: 18),
        fieldLabel(context, 'Points'),
        _chips(context, const ['+5', '+10', '+20', '+50'], '+$_points', (l) => setState(() => _points = int.parse(l.substring(1)))),
        const SizedBox(height: 18),
        MenuGroup(children: [
          MenuRow(
            icon: Icons.repeat_rounded,
            color: FamliqColors.teal,
            title: 'Repeat',
            value: daysLabel(_days, _days.isEmpty ? (_dueOn ?? f.familyToday()) : null),
            onTap: _repeat,
          ),
          MenuRow(
            icon: Icons.schedule_rounded,
            color: FamliqColors.warning,
            title: 'Due by',
            value: _dueTime == null ? 'Any time' : clock12(_dueTime!),
            onTap: _due,
            trailing: _dueTime == null
                ? null
                : IconButton(tooltip: 'No time', icon: const Icon(Icons.close_rounded, size: 18), onPressed: () => setState(() => _dueTime = null)),
          ),
          MenuRow(
            icon: Icons.photo_camera_outlined,
            title: 'Needs a photo',
            subtitle: 'You approve before points land',
            trailing: Switch(value: _photo, onChanged: (v) => setState(() => _photo = v)),
            onTap: () => setState(() => _photo = !_photo),
          ),
        ]),
        if (edit) ...[
          const SizedBox(height: 22),
          TextButton(
            onPressed: _busy ? null : _delete,
            style: TextButton.styleFrom(foregroundColor: FamliqColors.danger),
            child: const Text('Remove mission'),
          ),
        ],
      ]),
    );
  }
}

class _RepeatSheet extends StatefulWidget {
  const _RepeatSheet({required this.days});
  final List<int> days;

  @override
  State<_RepeatSheet> createState() => _RepeatSheetState();
}

class _RepeatSheetState extends State<_RepeatSheet> {
  late final Set<int> _on = widget.days.isEmpty ? {1, 2, 3, 4, 5, 6, 7} : widget.days.toSet();

  @override
  Widget build(BuildContext context) {
    const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Repeat on', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (var d = 1; d <= 7; d++)
              FilterChip(
                label: Text(names[d - 1]),
                selected: _on.contains(d),
                showCheckmark: false,
                selectedColor: scheme.secondaryContainer,
                onSelected: (v) => setState(() => v ? _on.add(d) : _on.remove(d)),
              ),
          ]),
          const SizedBox(height: 10),
          Wrap(spacing: 8, children: [
            ActionChip(label: const Text('Every day'), onPressed: () => setState(() => _on..clear()..addAll([1, 2, 3, 4, 5, 6, 7]))),
            ActionChip(label: const Text('Weekdays'), onPressed: () => setState(() => _on..clear()..addAll([1, 2, 3, 4, 5]))),
            ActionChip(label: const Text('Weekend'), onPressed: () => setState(() => _on..clear()..addAll([6, 7]))),
          ]),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: _on.isEmpty ? null : () => Navigator.of(context).pop((_on.toList()..sort())),
            child: const Text('Done'),
          ),
          TextButton(onPressed: () => Navigator.of(context).pop(const <int>[]), child: const Text('Just once — pick a day')),
        ]),
      ),
    );
  }
}

// ── KD14 New / edit reward ────────────────────────────────────────────────

class RewardEditor extends StatefulWidget {
  const RewardEditor({super.key, required this.family, this.reward});
  final FamilyController family;
  final KidReward? reward;

  @override
  State<RewardEditor> createState() => _RewardEditorState();
}

class _RewardEditorState extends State<RewardEditor> {
  late final _title = TextEditingController(text: widget.reward?.title ?? '');
  late String _icon = widget.reward?.icon ?? 'gift';
  late int _cost = widget.reward?.cost ?? 100;
  late Set<String> _for = (widget.reward?.forIds ?? const <String>[]).toSet();
  late bool _ok = widget.reward?.needsOk ?? true;
  bool _busy = false;

  static const _ideas = ['30 min tablet', 'Pick dinner', 'Stay up 30 min', 'Ice cream trip', 'Movie night'];

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) return showMessage(context, 'Give the reward a name.');
    final r = KidReward(id: widget.reward?.id ?? '', title: title, icon: _icon, cost: _cost, forIds: _for.toList(), needsOk: _ok);
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b), () => widget.family.saveReward(r));
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  Future<void> _delete() async {
    final r = widget.reward!;
    if (!await confirmRemove(context, 'Remove “${r.title}”?', 'Kids won’t see it any more.') || !mounted) return;
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b), () => widget.family.deleteReward(r));
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  Future<void> _custom() async {
    final c = TextEditingController(text: '$_cost');
    final v = await showDialog<int>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Cost in points'),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialog).pop(), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.of(dialog).pop(int.tryParse(c.text)), child: const Text('OK')),
        ],
      ),
    );
    c.dispose();
    if (v != null && v > 0 && v <= 100000) setState(() => _cost = v);
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.family;
    final edit = widget.reward != null;
    final scheme = Theme.of(context).colorScheme;
    const costs = [50, 100, 150, 300];
    return Scaffold(
      appBar: SubPageBar(
        title: edit ? 'Edit reward' : 'New reward',
        close: true,
        action: TextButton(onPressed: _busy ? null : _save, child: const Text('Save')),
      ),
      body: PageBody(children: [
        fieldLabel(context, 'Reward'),
        TextField(
          controller: _title,
          autofocus: !edit,
          maxLength: 60,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Ice cream trip', counterText: ''),
        ),
        if (!edit) ...[const SizedBox(height: 12), _chips(context, _ideas, null, (l) => setState(() => _title.text = l))],
        const SizedBox(height: 18),
        fieldLabel(context, 'Icon'),
        Wrap(spacing: 10, runSpacing: 10, children: [
          for (final i in rewardIcons)
            InkWell(
              customBorder: const CircleBorder(),
              onTap: () => setState(() => _icon = i),
              child: Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: rewardColor(i).withValues(alpha: 0.12),
                  border: Border.all(color: _icon == i ? rewardColor(i) : Colors.transparent, width: 2.5),
                ),
                child: Icon(rewardIcon(i), color: rewardColor(i)),
              ),
            ),
        ]),
        const SizedBox(height: 18),
        fieldLabel(context, 'Costs'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final c in costs)
            ChoiceChip(
              label: Text('$c'),
              selected: _cost == c,
              showCheckmark: false,
              selectedColor: scheme.secondaryContainer,
              onSelected: (_) => setState(() => _cost = c),
            ),
          ChoiceChip(
            label: Text(costs.contains(_cost) ? 'Other' : '$_cost'),
            selected: !costs.contains(_cost),
            showCheckmark: false,
            selectedColor: scheme.secondaryContainer,
            onSelected: (_) => _custom(),
          ),
        ]),
        const SizedBox(height: 18),
        fieldLabel(context, _for.isEmpty ? 'For · every child' : 'For'),
        KidChips(family: f, selected: _for, multi: true, onChanged: (v) => setState(() => _for = v)),
        const SizedBox(height: 18),
        MenuGroup(children: [
          MenuRow(
            icon: Icons.check_rounded,
            color: FamliqColors.success,
            title: 'Needs your OK',
            subtitle: _ok ? 'Kids ask, you approve' : 'Kids can take it straight away',
            trailing: Switch(value: _ok, onChanged: (v) => setState(() => _ok = v)),
            onTap: () => setState(() => _ok = !_ok),
          ),
        ]),
        if (edit) ...[
          const SizedBox(height: 22),
          TextButton(
            onPressed: _busy ? null : _delete,
            style: TextButton.styleFrom(foregroundColor: FamliqColors.danger),
            child: const Text('Remove reward'),
          ),
        ],
      ]),
    );
  }
}

// ── KD19 Encourage ────────────────────────────────────────────────────────

class EncourageScreen extends StatefulWidget {
  const EncourageScreen({super.key, required this.family, this.childId});
  final FamilyController family;
  final String? childId;

  @override
  State<EncourageScreen> createState() => _EncourageScreenState();
}

class _EncourageScreenState extends State<EncourageScreen> {
  late String _child = widget.childId ?? widget.family.kids.first.id;
  String? _badge = 'hard_worker';
  final _note = TextEditingController();
  bool _busy = false;

  static const _quick = ['So proud of you', 'Great effort today', 'Thank you for helping'];

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_badge == null && _note.text.trim().isEmpty) return showMessage(context, 'Pick a badge or write a note.');
    final f = widget.family;
    final pts = _badge == null ? 0 : cheerBadges[_badge]!.$2;
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b),
        () => f.sendCheer(_child, badge: _badge, points: pts, note: _note.text));
    if (ok && mounted) {
      Navigator.of(context).pop(true);
      showMessage(context, 'Sent to ${f.kid(_child)?.name ?? 'your child'}.');
    }
  }

  String? _insight() {
    final f = widget.family;
    final d = f.kidsData;
    final name = f.kid(_child)?.name ?? '';
    final week = d.doneThisWeek(_child, f.familyToday());
    final streak = d.streak(_child, f.familyToday());
    if (streak >= 3) return '$name is on a $streak-day streak — a great moment to say something.';
    if (week > 0) return '$name finished $week ${week == 1 ? 'mission' : 'missions'} this week.';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.family;
    final scheme = Theme.of(context).colorScheme;
    final insight = _insight();
    return Scaffold(
      appBar: SubPageBar(
        title: 'Encourage',
        close: true,
        action: TextButton(onPressed: _busy ? null : _send, child: const Text('Send')),
      ),
      body: PageBody(children: [
        KidChips(family: f, selected: {_child}, onChanged: (v) => setState(() => _child = v.first)),
        const SizedBox(height: 18),
        fieldLabel(context, 'Recognise'),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.45,
          children: [
            for (final e in cheerBadges.entries)
              InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => setState(() => _badge = _badge == e.key ? null : e.key),
                child: Container(
                  decoration: BoxDecoration(
                    color: scheme.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: _badge == e.key ? badgeColor(e.key) : scheme.outlineVariant, width: _badge == e.key ? 2 : 1),
                  ),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(badgeIcon(e.key), color: badgeColor(e.key)),
                    const SizedBox(height: 6),
                    Text(e.value.$1, style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text('+${e.value.$2}', style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant)),
                  ]),
                ),
              ),
          ],
        ),
        const SizedBox(height: 18),
        fieldLabel(context, 'Your note'),
        TextField(
          controller: _note,
          maxLines: 4,
          maxLength: 300,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Proud of how you prepared this week. Keep it up, champ.', counterText: ''),
        ),
        const SizedBox(height: 10),
        _chips(context, _quick, null, (l) => setState(() => _note.text = l)),
        if (insight != null) ...[
          const SizedBox(height: 18),
          SoftCard(
            color: scheme.secondaryContainer,
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              const Icon(Icons.auto_awesome_outlined, color: FamliqColors.accent),
              const SizedBox(width: 10),
              Expanded(child: Text(insight)),
            ]),
          ),
        ],
      ]),
    );
  }
}

// ── KD21 Family challenge (new / edit) ────────────────────────────────────

class ChallengeEditor extends StatefulWidget {
  const ChallengeEditor({super.key, required this.family, this.challenge});
  final FamilyController family;
  final FamilyChallenge? challenge;

  @override
  State<ChallengeEditor> createState() => _ChallengeEditorState();
}

class _ChallengeEditorState extends State<ChallengeEditor> {
  late final _title = TextEditingController(text: widget.challenge?.title ?? '');
  late final _reward = TextEditingController(text: widget.challenge?.reward ?? 'Family movie night');
  late int _days = widget.challenge?.days ?? 5;
  late Set<String> _team = (widget.challenge?.people ?? [for (final p in widget.family.people) p.id]).toSet();
  bool _busy = false;

  static const _ideas = ['Everyone finishes their tasks', 'Read together', 'No phones at dinner', 'Help at home'];

  @override
  void dispose() {
    _title.dispose();
    _reward.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final f = widget.family;
    final title = _title.text.trim();
    if (title.isEmpty) return showMessage(context, 'Name the challenge.');
    if (_team.isEmpty) return showMessage(context, 'Pick the team.');
    final c = FamilyChallenge(
      id: widget.challenge?.id ?? '',
      title: title,
      days: _days,
      startsOn: widget.challenge?.startsOn ?? f.familyToday(),
      people: _team.toList(),
      reward: _reward.text,
    );
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b), () => f.saveChallenge(c));
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.family;
    return Scaffold(
      appBar: SubPageBar(
        title: 'Family challenge',
        close: true,
        action: TextButton(onPressed: _busy ? null : _save, child: const Text('Save')),
      ),
      body: PageBody(children: [
        TextField(
          controller: _title,
          autofocus: widget.challenge == null,
          maxLength: 80,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Everyone finishes their tasks', counterText: ''),
        ),
        const SizedBox(height: 12),
        _chips(context, _ideas, null, (l) => setState(() => _title.text = l)),
        const SizedBox(height: 18),
        fieldLabel(context, 'How many days'),
        Segmented(labels: const ['3 days', '5 days', '7 days'], index: [3, 5, 7].indexOf(_days).clamp(0, 2), onChanged: (i) => setState(() => _days = [3, 5, 7][i])),
        const SizedBox(height: 18),
        fieldLabel(context, 'Team'),
        PeopleChips(family: f, selected: _team, multi: true, onChanged: (v) => setState(() => _team = v)),
        const SizedBox(height: 18),
        fieldLabel(context, 'Team reward'),
        TextField(
          controller: _reward,
          maxLength: 80,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Family movie night', counterText: ''),
        ),
        const SizedBox(height: 14),
        SoftCard(
          color: Theme.of(context).colorScheme.secondaryContainer,
          padding: const EdgeInsets.all(14),
          child: const Row(children: [
            Icon(Icons.auto_awesome_outlined, color: FamliqColors.accent),
            SizedBox(width: 10),
            Expanded(child: Text('Kids try harder when they see Mum and Dad on the same team.')),
          ]),
        ),
      ]),
    );
  }
}

// ── KD23 Quiet time ───────────────────────────────────────────────────────

class QuietTimeScreen extends StatefulWidget {
  const QuietTimeScreen({super.key, required this.family, required this.childId});
  final FamilyController family;
  final String childId;

  @override
  State<QuietTimeScreen> createState() => _QuietTimeScreenState();
}

class _QuietTimeScreenState extends State<QuietTimeScreen> {
  late String _child = widget.childId;
  late QuietTime _q = _load(_child);
  bool _dirty = false;
  bool _busy = false;

  QuietTime _load(String id) => QuietTime.fromJson(widget.family.kid(id)?.quiet ?? const {});

  Future<void> _save() async {
    final c = widget.family.kid(_child);
    if (c == null) return;
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b),
        () => widget.family.saveKidSettings(c, mode: c.mode, proOn: c.proOn, quiet: _q));
    if (ok && mounted) {
      setState(() => _dirty = false);
      showMessage(context, 'Quiet time saved for ${c.name}.');
    }
  }

  void _set(QuietTime q) => setState(() {
        _q = q;
        _dirty = true;
      });

  Future<(String, String)?> _range((String, String) now) async {
    final from = await showTimePicker(context: context, initialTime: _tod(now.$1), helpText: 'Quiet from');
    if (from == null || !mounted) return null;
    final to = await showTimePicker(context: context, initialTime: _tod(now.$2), helpText: 'Until');
    if (to == null) return null;
    return (_hhmm(from), _hhmm(to));
  }

  Future<int?> _pick(String title, List<int> options, int now, String unit) => showModalBottomSheet<int>(
        context: context,
        showDragHandle: true,
        builder: (sheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: Theme.of(sheet).textTheme.titleLarge),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final o in options)
                  ChoiceChip(
                    label: Text(o == 0 ? 'Off' : '$o $unit'),
                    selected: o == now,
                    showCheckmark: false,
                    onSelected: (_) => Navigator.of(sheet).pop(o),
                  ),
              ]),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final f = widget.family;
    String range((String, String) r) => '${clock12(r.$1)} – ${clock12(r.$2)}';
    return Scaffold(
      appBar: SubPageBar(
        title: 'Quiet time',
        action: TextButton(onPressed: _busy || !_dirty ? null : _save, child: const Text('Save')),
      ),
      body: PageBody(children: [
        KidChips(
          family: f,
          selected: {_child},
          onChanged: (v) => setState(() {
            _child = v.first;
            _q = _load(_child);
            _dirty = false;
          }),
        ),
        const GroupHeading('Bedtime'),
        MenuGroup(children: [
          MenuRow(
            icon: Icons.dark_mode_outlined,
            title: 'Bedtime lock',
            subtitle: 'The kids app sleeps with Hugi',
            trailing: Switch(value: _q.lock, onChanged: (v) => _set(_q.copyWith(lock: v))),
            onTap: () => _set(_q.copyWith(lock: !_q.lock)),
          ),
          MenuRow(
            icon: Icons.school_outlined,
            color: FamliqColors.teal,
            title: 'School nights',
            value: range(_q.school),
            onTap: () async {
              final r = await _range(_q.school);
              if (r != null) _set(_q.copyWith(school: r));
            },
          ),
          MenuRow(
            icon: Icons.wb_sunny_outlined,
            color: FamliqColors.warning,
            title: 'Weekends',
            value: range(_q.weekend),
            onTap: () async {
              final r = await _range(_q.weekend);
              if (r != null) _set(_q.copyWith(weekend: r));
            },
          ),
        ]),
        const GroupHeading('Daily balance'),
        MenuGroup(children: [
          MenuRow(
            icon: Icons.timer_outlined,
            color: FamliqColors.info,
            title: 'Daily limit',
            subtitle: 'In the kids app',
            value: _q.limit == 0 ? 'Off' : '${_q.limit} min',
            onTap: () async {
              final v = await _pick('Daily limit', const [0, 30, 45, 60, 90, 120], _q.limit, 'min');
              if (v != null) _set(_q.copyWith(limit: v));
            },
          ),
          MenuRow(
            icon: Icons.self_improvement_rounded,
            color: FamliqColors.success,
            title: 'Break reminder',
            subtitle: 'Hugi nudges a rest',
            value: _q.breakMin == 0 ? 'Off' : '${_q.breakMin} min',
            onTap: () async {
              final v = await _pick('Break reminder', const [0, 15, 20, 30], _q.breakMin, 'min');
              if (v != null) _set(_q.copyWith(breakMin: v));
            },
          ),
        ]),
        const GroupHeading('Always allowed'),
        const MenuGroup(children: [
          MenuRow(icon: Icons.call_outlined, color: FamliqColors.success, title: 'Calling family', trailing: Icon(Icons.check_rounded, color: FamliqColors.success)),
          MenuRow(icon: Icons.alarm_rounded, color: FamliqColors.warning, title: 'Alarms', trailing: Icon(Icons.check_rounded, color: FamliqColors.success)),
          MenuRow(icon: Icons.health_and_safety_outlined, color: FamliqColors.danger, title: 'Emergency', trailing: Icon(Icons.check_rounded, color: FamliqColors.success)),
        ]),
        const SizedBox(height: 14),
        SoftCard(
          color: Theme.of(context).colorScheme.secondaryContainer,
          padding: const EdgeInsets.all(14),
          child: const Row(children: [
            Icon(Icons.auto_awesome_outlined, color: FamliqColors.accent),
            SizedBox(width: 10),
            Expanded(child: Text('Famliq is made to help, not to keep kids on screens. Most families pick 30–45 minutes.')),
          ]),
        ),
      ]),
    );
  }
}

// ── KD24 Move to Pro ──────────────────────────────────────────────────────

class MoveToProScreen extends StatefulWidget {
  const MoveToProScreen({super.key, required this.family, required this.childId});
  final FamilyController family;
  final String childId;

  @override
  State<MoveToProScreen> createState() => _MoveToProScreenState();
}

class _MoveToProScreenState extends State<MoveToProScreen> {
  int _when = 0; // 0 birthday, 1 now, 2 later
  DateTime? _later;
  bool _keep = true;
  bool _busy = false;

  DateTime? _birthday(FamilyChild c) {
    final b = c.bornOn;
    if (b == null) return null;
    final today = widget.family.familyToday();
    var next = DateTime.utc(today.year, b.month, b.day);
    if (next.isBefore(today)) next = DateTime.utc(today.year + 1, b.month, b.day);
    return next;
  }

  static String _date(DateTime d) =>
      '${d.day} ${const ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][d.month - 1]}';

  Future<void> _go(FamilyChild c, {bool back = false}) async {
    final f = widget.family;
    final birthday = _birthday(c);
    final when = _when == 0 && birthday == null ? 1 : _when;
    final DateTime? on = back ? null : (when == 0 ? birthday : (when == 2 ? _later : null));
    if (!back && when == 2 && on == null) return showMessage(context, 'Pick a day.');
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b), () => f.saveKidSettings(
          c,
          mode: back ? 'play' : (when == 1 ? 'pro' : 'play'),
          proOn: on,
          quiet: QuietTime.fromJson(c.quiet),
          resetPoints: !back && when == 1 && !_keep,
        ));
    if (ok && mounted) {
      Navigator.of(context).pop(true);
      showMessage(context, back ? '${c.name} is back on Play.' : (on == null ? '${c.name} is on Pro now.' : '${c.name} moves to Pro on ${_date(on)}.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.family;
    final c = f.kid(widget.childId);
    if (c == null) return const Scaffold(body: Center(child: Text('Child not found')));
    final scheme = Theme.of(context).colorScheme;
    final pro = c.isProOn(f.familyToday());
    final birthday = _birthday(c);
    final age = c.ageOn(f.familyToday());
    final stars = f.kidsData.balance(c.id);
    Widget pair(String a, String b) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(children: [
            Expanded(child: Text(a, style: TextStyle(color: scheme.onSurfaceVariant))),
            const Icon(Icons.arrow_forward_rounded, size: 16),
            const SizedBox(width: 8),
            Expanded(child: Text(b, style: const TextStyle(fontWeight: FontWeight.w600))),
          ]),
        );
    final label = _when == 0 && birthday != null
        ? 'Schedule for ${_date(birthday)}'
        : _when == 2
            ? (_later == null ? 'Pick a day' : 'Schedule for ${_date(_later!)}')
            : 'Move to Pro now';
    return Scaffold(
      appBar: const SubPageBar(title: 'Move to Pro'),
      body: PageBody(children: [
        Row(children: [
          PersonDot(family: f, id: c.id, size: 52),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              if (birthday != null && age != null)
                Text('Turns ${age + 1} on ${_date(birthday)}', style: TextStyle(color: scheme.onSurfaceVariant)),
            ]),
          ),
          StatusPill(pro ? 'Pro' : (c.proOn != null ? 'Pro on ${_date(c.proOn!)}' : 'Play'), color: FamliqColors.accent),
        ]),
        const SizedBox(height: 16),
        SoftCard(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            Row(children: [
              Expanded(child: Text('PLAY', style: TextStyle(fontSize: 12, letterSpacing: 1, color: scheme.onSurfaceVariant))),
              const SizedBox(width: 24),
              const Expanded(child: Text('PRO', style: TextStyle(fontSize: 12, letterSpacing: 1, color: FamliqColors.accent))),
            ]),
            pair('Stars', 'Points and XP'),
            pair('Missions', 'Tasks and schedule'),
            pair('Hugi buddy', 'Famliq helper'),
            pair('Rewards', 'Goals and rewards'),
            pair('—', 'School and exams'),
          ]),
        ),
        if (pro) ...[
          const SizedBox(height: 18),
          Text('${c.name} is using Pro. You can switch back to Play any time.', style: TextStyle(color: scheme.onSurfaceVariant)),
          const SizedBox(height: 18),
          OutlinedButton(onPressed: _busy ? null : () => _go(c, back: true), child: const Text('Switch back to Play')),
        ] else ...[
          const SizedBox(height: 18),
          fieldLabel(context, 'When'),
          Segmented(
            labels: [if (birthday != null) 'Birthday' else 'Birthday?', 'Now', 'Later'],
            index: _when,
            onChanged: (i) async {
              if (i == 0 && birthday == null) return showMessage(context, 'Add ${c.name}’s birthday in Family members first.');
              setState(() => _when = i);
              if (i == 2) {
                final d = await showDatePicker(
                  context: context,
                  initialDate: f.familyToday().add(const Duration(days: 7)),
                  firstDate: f.familyToday(),
                  lastDate: f.familyToday().add(const Duration(days: 730)),
                );
                if (d != null) setState(() => _later = DateTime.utc(d.year, d.month, d.day));
              }
            },
          ),
          const SizedBox(height: 16),
          if (_when == 1) MenuGroup(children: [
            MenuRow(
              icon: Icons.star_outline_rounded,
              color: FamliqColors.warning,
              title: 'Keep their $stars stars',
              subtitle: _keep ? 'They become $stars points' : 'Start Pro from zero',
              trailing: Switch(value: _keep, onChanged: (v) => setState(() => _keep = v)),
              onTap: () => setState(() => _keep = !_keep),
            ),
          ]),
          const SizedBox(height: 10),
          Text('Hugi gives them the key to Pro with a little welcome. You can switch them back to Play any time.',
              style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
          const SizedBox(height: 22),
          BusyButton(label: label, busy: _busy, onPressed: () => _go(c)),
        ],
      ]),
    );
  }
}

// ── FA6 Kid's phone: link a child's own device with a one-time code ───────

class KidPhoneScreen extends StatefulWidget {
  const KidPhoneScreen({super.key, required this.family, required this.childId});
  final FamilyController family;
  final String childId;

  @override
  State<KidPhoneScreen> createState() => _KidPhoneScreenState();
}

class _KidPhoneScreenState extends State<KidPhoneScreen> {
  String? _code;
  bool _busy = false;

  Future<void> _make() async {
    String? code;
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b), () async {
      code = await widget.family.kidDeviceCode(widget.childId);
    });
    if (ok && mounted) setState(() => _code = code);
  }

  Future<void> _remove(KidDevice d) async {
    final name = widget.family.kid(widget.childId)?.name ?? 'your child';
    if (!await confirmRemove(context, 'Remove this phone?', 'It stops showing $name’s missions straight away.') || !mounted) return;
    await guarded(context, setBusy: (b) => setState(() => _busy = b), () => widget.family.removeKidDevice(d));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.family,
        builder: (context, _) {
          final f = widget.family;
          final c = f.kid(widget.childId);
          final scheme = Theme.of(context).colorScheme;
          final devices = f.kidsData.devices.where((d) => d.childId == widget.childId).toList();
          final code = _code;
          return Scaffold(
            appBar: SubPageBar(title: '${c?.name ?? 'Kid'}’s phone'),
            body: PageBody(children: [
              Text('Give ${c?.name ?? 'your child'} the kids app on their own phone or tablet — missions, stars and rewards. '
                  'No payments, no Vault, nothing else from the family.',
                  style: TextStyle(fontSize: 15, height: 1.4, color: scheme.onSurfaceVariant)),
              const SizedBox(height: 18),
              if (code != null) ...[
                SoftCard(
                  padding: const EdgeInsets.all(20),
                  child: Column(children: [
                    Text('Code for ${c?.name ?? 'your child'}', style: TextStyle(color: scheme.onSurfaceVariant)),
                    const SizedBox(height: 8),
                    SelectableText('${code.substring(0, 4)}-${code.substring(4)}',
                        style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: 4)),
                    const SizedBox(height: 4),
                    Text('Works once, for 15 minutes', style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
                    const SizedBox(height: 10),
                    TextButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: code));
                        if (context.mounted) showMessage(context, 'Code copied.');
                      },
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      label: const Text('Copy'),
                    ),
                  ]),
                ),
                const SizedBox(height: 14),
              ],
              listCard([
                for (final (i, step) in [
                  'Install Famliq on your child’s phone',
                  'Tap “This is my child’s phone” on the first screen',
                  'Type the code — the phone links to ${c?.name ?? 'your child'}',
                ].indexed)
                  ListTile(
                    leading: CircleAvatar(radius: 14, backgroundColor: scheme.secondaryContainer, child: Text('${i + 1}')),
                    title: Text(step),
                  ),
              ], indent: 64),
              const SizedBox(height: 18),
              BusyButton(label: code == null ? 'Get a code' : 'Get a new code', busy: _busy, onPressed: _make),
              if (devices.isNotEmpty) ...[
                const GroupHeading('Linked phones'),
                listCard([
                  for (final d in devices)
                    ListTile(
                      leading: const Icon(Icons.phone_android_rounded, color: FamliqColors.accent),
                      title: Text(d.label ?? 'Kid’s phone'),
                      subtitle: Text(d.lastSeen == null ? 'Linked' : 'Last used ${_ago(d.lastSeen!)}'),
                      trailing: TextButton(
                        onPressed: _busy ? null : () => _remove(d),
                        style: TextButton.styleFrom(foregroundColor: FamliqColors.danger),
                        child: const Text('Remove'),
                      ),
                    ),
                ], indent: 64),
              ],
            ]),
          );
        },
      );

  static String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 2) return 'just now';
    if (d.inHours < 1) return '${d.inMinutes} min ago';
    if (d.inDays < 1) return '${d.inHours} h ago';
    return '${d.inDays} days ago';
  }
}
