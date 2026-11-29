import 'package:flutter/material.dart';

import '../../data/school.dart';
import '../../state/family_controller.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import 'homework_screens.dart';
import 'school_widgets.dart';

/// SC7 — a child's timetable for a day, with the class on now and pick-up.
class TimetableScreen extends StatefulWidget {
  const TimetableScreen({super.key, required this.family, this.childId});
  final FamilyController family;
  final String? childId;

  @override
  State<TimetableScreen> createState() => _TimetableScreenState();
}

class _TimetableScreenState extends State<TimetableScreen> {
  late String? _child = widget.childId ?? (widget.family.kids.isEmpty ? null : widget.family.kids.first.id);
  int? _day;

  void _edit(BuildContext context) => Navigator.of(context).push(MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => TimetableEditor(family: widget.family, childId: _child!),
      ));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.family,
        builder: (context, _) {
          final f = widget.family;
          final scheme = Theme.of(context).colorScheme;
          final now = f.familyNow();
          final child = _child;
          final t = child == null ? null : f.timetableOf(child);
          final days = t?.days ?? const [1, 2, 3, 4, 5];
          final day = _day ?? (days.contains(now.weekday) ? now.weekday : days.firstWhere((d) => d > now.weekday, orElse: () => days.first));
          final classes = t?.on(day) ?? const <TimetableSlot>[];
          final current = day == now.weekday ? t?.current(now) : null;
          final ends = t?.endsAt;
          String? driver;
          if (child != null && ends != null && day == now.weekday) {
            final today = f.familyToday();
            for (final i in f.itemsForChild(child, today, today)) {
              if (i.driverId != null && (i.pickup != null || i.title.toLowerCase().contains('pick'))) {
                driver = f.nameFor(i.driverId!);
                break;
              }
            }
          }
          return Scaffold(
            appBar: SubPageBar(
              title: 'Timetable',
              action: child == null
                  ? null
                  : RoundIconButton(icon: Icons.edit_outlined, tooltip: 'Edit timetable', onPressed: () => _edit(context)),
            ),
            body: PageBody(children: [
              ChildChips(family: f, selected: _child, onChanged: (id) => setState(() => _child = id)),
              const SizedBox(height: 12),
              if (t == null || t.slots.isEmpty)
                SoftCard(
                  onTap: child == null ? null : () => _edit(context),
                  padding: const EdgeInsets.all(18),
                  child: Row(children: [
                    const IconBadge(Icons.calendar_view_week_outlined, color: FamliqColors.info, size: 48),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        child == null ? 'Add a child first.' : 'No timetable for ${f.nameFor(child)} yet. Tap to add it.',
                        style: const TextStyle(fontSize: 15),
                      ),
                    ),
                  ]),
                )
              else ...[
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final d in days)
                    ChoiceChip(
                      label: Text(weekdayName(d)),
                      selected: d == day,
                      showCheckmark: false,
                      selectedColor: scheme.secondaryContainer,
                      side: BorderSide(color: d == day ? scheme.primary : scheme.outlineVariant),
                      onSelected: (_) => setState(() => _day = d),
                    ),
                ]),
                const SizedBox(height: 14),
                if (classes.isEmpty)
                  const SoftCard(padding: EdgeInsets.all(18), child: Text('No classes on this day.', style: TextStyle(fontSize: 15)))
                else
                  listCard([
                    for (final c in classes)
                      _ClassRow(family: f, slot: c, now: identical(c, current)),
                  ]),
                if (ends != null) ...[
                  const SizedBox(height: 12),
                  MenuGroup(children: [
                    MenuRow(
                      icon: Icons.directions_car_outlined,
                      color: FamliqColors.info,
                      title: 'Pick-up at ${clock12(ends)}',
                      subtitle: driver == null
                          ? (t.pickupEventIds.isEmpty ? 'School ends' : 'On the family calendar')
                          : '$driver ${day == now.weekday ? 'today' : ''}'.trim(),
                    ),
                  ]),
                ],
              ],
            ]),
          );
        },
      );
}

class _ClassRow extends StatelessWidget {
  const _ClassRow({required this.family, required this.slot, required this.now});
  final FamilyController family;
  final TimetableSlot slot;
  final bool now;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final s = family.subject(slot.subjectId);
    final (icon, color) = subjectLook(family, slot.subjectId);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(children: [
        IconBadge(icon, color: color, size: 44),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(s?.name ?? 'Class', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            Text([clock12(slot.time).replaceAll(' AM', '').replaceAll(' PM', ''), if ((slot.room ?? '').isNotEmpty) slot.room!].join(' · '),
                style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
          ]),
        ),
        if (now) const StatusPill('Now', color: FamliqColors.success),
      ]),
    );
  }
}

/// SC13 — build the timetable: school days, periods, a subject (and room) per class, when school ends.
class TimetableEditor extends StatefulWidget {
  const TimetableEditor({super.key, required this.family, required this.childId});
  final FamilyController family;
  final String childId;

  @override
  State<TimetableEditor> createState() => _TimetableEditorState();
}

class _TimetableEditorState extends State<TimetableEditor> {
  FamilyController get f => widget.family;
  late final Timetable? _old = f.timetableOf(widget.childId);
  late List<int> _days = [...(_old?.days ?? const [1, 2, 3, 4, 5])];
  late List<String> _times = (_old?.times.isEmpty ?? true) ? ['07:30', '08:20', '09:10', '10:30'] : [..._old!.times];
  late final Map<String, TimetableSlot> _cells = {
    for (final s in _old?.slots ?? const <TimetableSlot>[]) '${s.day}@${s.time}': s,
  };
  late String? _ends = _old?.endsAt ?? '13:45';
  late bool _pickups = _old?.pickupEventIds.isNotEmpty ?? true;
  bool _busy = false;

  String _hhmm(TimeOfDay t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  TimeOfDay _tod(String s) => TimeOfDay(hour: int.parse(s.split(':')[0]), minute: int.parse(s.split(':')[1]));

  Future<void> _save() async {
    final navigator = Navigator.of(context);
    final slots = [
      for (final e in _cells.entries)
        if (_days.contains(e.value.day) && _times.contains(e.value.time) && e.value.subjectId != null) e.value,
    ];
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b), () => f.saveTimetable(
          Timetable(
            childId: widget.childId,
            days: [..._days]..sort(),
            slots: slots,
            endsAt: _ends,
            pickupEventIds: _old?.pickupEventIds ?? const [],
          ),
          pickups: _pickups,
        ));
    if (ok) {
      navigator.pop();
      if (mounted) showMessage(context, 'Timetable saved.');
    }
  }

  Future<void> _editCell(int day, String time) async {
    final key = '$day@$time';
    final current = _cells[key];
    final room = TextEditingController(text: current?.room ?? '');
    final mine = f.subjectsOf(widget.childId);
    final names = {for (final s in mine) s.name.toLowerCase()};
    final extra = [for (final k in defaultSubjectKinds) if (!names.contains(k.label.toLowerCase())) k];
    final picked = await showModalBottomSheet<(String?, SubjectKind?, bool)>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(sheet).viewInsets.bottom),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('${weekdayName(day)} · ${clock12(time)}', style: Theme.of(sheet).textTheme.titleLarge),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final s in mine)
                  ChoiceChip(
                    avatar: Icon(subjectIcon(s.kind), size: 18, color: subjectColor(s.kind)),
                    label: Text(s.name),
                    selected: current?.subjectId == s.id,
                    showCheckmark: false,
                    onSelected: (_) => Navigator.of(sheet).pop((s.id, null, false)),
                  ),
                for (final k in extra)
                  ChoiceChip(
                    avatar: Icon(subjectIcon(k), size: 18, color: subjectColor(k)),
                    label: Text(k.label),
                    selected: false,
                    showCheckmark: false,
                    onSelected: (_) => Navigator.of(sheet).pop((null, k, false)),
                  ),
              ]),
              const SizedBox(height: 12),
              TextField(
                controller: room,
                maxLength: 20,
                decoration: const InputDecoration(labelText: 'Room (optional)', hintText: 'e.g. Room 4B', counterText: ''),
              ),
              if (current != null)
                TextButton(onPressed: () => Navigator.of(sheet).pop((null, null, true)), child: const Text('Clear this class')),
            ]),
          ),
        ),
      ),
    );
    final roomText = room.text.trim();
    room.dispose();
    if (picked == null || !mounted) return;
    final (id, kind, clear) = picked;
    if (clear) {
      setState(() => _cells.remove(key));
      return;
    }
    String? subjectId = id;
    if (subjectId == null && kind != null) {
      final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b), () async {
        subjectId = await f.ensureSubject(widget.childId, kind: kind);
        await f.load();
      });
      if (!ok) return;
    }
    if (!mounted) return;
    setState(() => _cells[key] = TimetableSlot(day: day, time: time, subjectId: subjectId, room: roomText.isEmpty ? null : roomText));
  }

  Future<void> _editTime(int index) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
          child: MenuGroup(children: [
            MenuRow(icon: Icons.schedule_rounded, title: 'Change the time', onTap: () => Navigator.of(sheet).pop('time')),
            MenuRow(
              icon: Icons.delete_outline_rounded,
              color: FamliqColors.danger,
              title: 'Remove this period',
              titleColor: FamliqColors.danger,
              onTap: () => Navigator.of(sheet).pop('remove'),
            ),
          ]),
        ),
      ),
    );
    if (!mounted || choice == null) return;
    final old = _times[index];
    if (choice == 'remove') {
      setState(() {
        _times.removeAt(index);
        _cells.removeWhere((k, _) => k.endsWith('@$old'));
      });
      return;
    }
    final t = await showTimePicker(context: context, initialTime: _tod(old));
    if (t == null || !mounted) return;
    final next = _hhmm(t);
    if (_times.contains(next)) return;
    setState(() {
      _times[index] = next;
      _times.sort();
      final moved = {
        for (final e in _cells.entries.where((e) => e.key.endsWith('@$old')))
          '${e.value.day}@$next': TimetableSlot(day: e.value.day, time: next, subjectId: e.value.subjectId, room: e.value.room),
      };
      _cells.removeWhere((k, _) => k.endsWith('@$old'));
      _cells.addAll(moved);
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final days = [..._days]..sort();
    final name = f.nameFor(widget.childId);
    return Scaffold(
      appBar: SubPageBar(
        title: 'Timetable',
        close: true,
        action: _busy
            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.2))
            : TextButton(onPressed: _save, child: const Text('Save')),
      ),
      body: PageBody(children: [
        SchoolInsight('Tap any class in $name’s week to set the subject. Tap a time to change or remove it.'),
        const SizedBox(height: 14),
        fieldLabel(context, 'School days'),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final d in const [1, 2, 3, 4, 5, 6, 7])
            FilterChip(
              label: Text(weekdayName(d)),
              selected: _days.contains(d),
              showCheckmark: false,
              selectedColor: scheme.secondaryContainer,
              onSelected: _busy
                  ? null
                  : (on) => setState(() {
                        if (on) {
                          _days.add(d);
                        } else if (_days.length > 1) {
                          _days.remove(d);
                        }
                      }),
            ),
        ]),
        const SizedBox(height: 14),
        SoftCard(
          padding: const EdgeInsets.fromLTRB(10, 14, 10, 10),
          child: Column(children: [
            Row(children: [
              const SizedBox(width: 50),
              for (final d in days)
                Expanded(
                  child: Text(weekdayName(d),
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
                ),
            ]),
            const SizedBox(height: 6),
            for (var i = 0; i < _times.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(children: [
                  SizedBox(
                    width: 50,
                    child: InkWell(
                      onTap: _busy ? null : () => _editTime(i),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(_times[i], style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
                      ),
                    ),
                  ),
                  for (final d in days)
                    Expanded(child: _Cell(family: f, slot: _cells['$d@${_times[i]}'], onTap: _busy ? null : () => _editCell(d, _times[i]))),
                ]),
              ),
            TextButton.icon(
              onPressed: _busy
                  ? null
                  : () async {
                      final last = _times.isEmpty ? '07:30' : _times.last;
                      final p = _tod(last);
                      final t = await showTimePicker(
                          context: context, initialTime: TimeOfDay(hour: (p.hour + 1) % 24, minute: p.minute));
                      if (t != null && mounted && !_times.contains(_hhmm(t))) {
                        setState(() => _times = [..._times, _hhmm(t)]..sort());
                      }
                    },
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add a period'),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        MenuGroup(children: [
          MenuRow(
            icon: Icons.directions_car_outlined,
            color: FamliqColors.info,
            title: 'School ends',
            value: _ends == null ? 'Not set' : clock12(_ends!),
            onTap: _busy
                ? null
                : () async {
                    final t = await showTimePicker(context: context, initialTime: _tod(_ends ?? '13:45'));
                    if (t != null && mounted) setState(() => _ends = _hhmm(t));
                  },
          ),
          MenuRow(
            icon: Icons.event_repeat_outlined,
            color: FamliqColors.accent,
            title: 'Add pick-ups to calendar',
            subtitle: 'Every school day at the end time',
            trailing: Switch(value: _pickups && _ends != null, onChanged: _busy || _ends == null ? null : (v) => setState(() => _pickups = v)),
          ),
        ]),
        const SizedBox(height: 22),
        BusyButton(label: 'Save timetable', busy: _busy, onPressed: _save),
      ]),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({required this.family, required this.slot, required this.onTap});
  final FamilyController family;
  final TimetableSlot? slot;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final s = family.subject(slot?.subjectId);
    final color = s == null ? scheme.outlineVariant : subjectColor(s.kind);
    final name = s?.name ?? '';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Material(
        color: s == null ? scheme.surfaceContainerHighest.withValues(alpha: 0.4) : color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            height: 42,
            child: Center(
              child: s == null
                  ? Icon(Icons.add_rounded, size: 16, color: scheme.outline)
                  : Text(name.length <= 4 ? name : name.substring(0, 4),
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color)),
            ),
          ),
        ),
      ),
    );
  }
}

