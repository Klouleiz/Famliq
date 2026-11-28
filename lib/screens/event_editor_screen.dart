import 'package:flutter/material.dart';

import '../data/calendar.dart';
import '../data/models.dart';
import '../state/family_controller.dart';
import '../theme.dart';
import '../widgets/calendar_widgets.dart';
import '../widgets/common.dart';
import '../widgets/people.dart';

/// CA4 — New event / Edit event. Times are the family's wall time.
class EventEditorScreen extends StatefulWidget {
  const EventEditorScreen({
    super.key,
    required this.family,
    this.event,
    this.day,
    this.category,
    this.forIds,
    this.titleSuggestions = const [],
    this.screenTitle,
  });
  final FamilyController family;
  final FamilyEvent? event;
  final DateTime? day;

  /// Presets for a new event (e.g. a health visit).
  final EventCategory? category;
  final Set<String>? forIds;

  /// Quick titles shown as chips under the title field (e.g. 'Dentist').
  final List<String> titleSuggestions;
  final String? screenTitle;

  @override
  State<EventEditorScreen> createState() => _EventEditorScreenState();
}

class _EventEditorScreenState extends State<EventEditorScreen> {
  FamilyController get f => widget.family;
  late final FamilyEvent? _e = widget.event;
  late final _title = TextEditingController(text: _e?.title ?? '');
  late final _location = TextEditingController(text: _e?.location ?? '');
  late final _notes = TextEditingController(text: _e?.notes ?? '');
  late EventCategory _category = _e?.category ?? widget.category ?? EventCategory.family;
  late final Set<String> _for = {...?_e?.forIds, ...?(_e == null ? widget.forIds : null)};
  late DateTime _day = dayOf(_e?.start ?? widget.day ?? f.familyNow());
  late TimeOfDay _start = _initialStart();
  late TimeOfDay _end = _initialEnd();
  late bool _allDay = _e?.allDay ?? false;
  late bool _weekly = _e?.weekly ?? false;
  late String? _driver = _e?.driverId;
  bool _busy = false;
  String? _error;

  TimeOfDay _initialStart() {
    final e = widget.event;
    return e == null ? _defaultStart() : TimeOfDay(hour: e.start.hour, minute: e.start.minute);
  }

  TimeOfDay _initialEnd() {
    final e = widget.event;
    if (e != null) return TimeOfDay(hour: e.end.hour, minute: e.end.minute);
    final end = _start.hour * 60 + _start.minute + 60;
    return end < 24 * 60 ? TimeOfDay(hour: end ~/ 60, minute: end % 60) : const TimeOfDay(hour: 23, minute: 59);
  }

  TimeOfDay _defaultStart() {
    final now = f.familyNow();
    final sameDay = widget.day == null || sameDate(widget.day!, now);
    if (!sameDay || now.hour >= 22) return const TimeOfDay(hour: 10, minute: 0);
    return TimeOfDay(hour: now.hour + 1, minute: 0);
  }

  @override
  void dispose() {
    _title.dispose();
    _location.dispose();
    _notes.dispose();
    super.dispose();
  }

  DateTime _at(TimeOfDay t) => DateTime.utc(_day.year, _day.month, _day.day, t.hour, t.minute);
  DateTime get _startAt => _allDay ? _day : _at(_start);
  DateTime get _endAt => _allDay ? _day.add(const Duration(hours: 23, minutes: 59)) : _at(_end);

  /// Other plans the chosen driver already has while this event happens.
  List<CalItem> get _driverConflicts {
    final d = _driver;
    if (d == null || _allDay) return const [];
    final draft = CalItem(key: 'draft', title: '', category: _category, start: _startAt, end: _endAt, driverId: d);
    return f
        .itemsOn(_day)
        .where((i) => i.driverId == d && i.event?.id != _e?.id && i.overlaps(draft))
        .toList();
  }

  Future<void> _pickDay() async {
    final now = f.familyNow();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(_day.year, _day.month, _day.day),
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 2, 12, 31),
    );
    if (picked != null && mounted) setState(() => _day = DateTime.utc(picked.year, picked.month, picked.day));
  }

  Future<void> _pickTime({required bool start}) async {
    final picked = await showTimePicker(context: context, initialTime: start ? _start : _end);
    if (picked == null || !mounted) return;
    setState(() {
      if (start) {
        final length = _minutes(_end) - _minutes(_start);
        _start = picked;
        final end = _minutes(picked) + (length > 0 ? length : 60);
        _end = end < 24 * 60 ? TimeOfDay(hour: end ~/ 60, minute: end % 60) : const TimeOfDay(hour: 23, minute: 59);
      } else {
        _end = picked;
      }
    });
  }

  int _minutes(TimeOfDay t) => t.hour * 60 + t.minute;

  Future<void> _pickDriver() async {
    final members = f.data?.members ?? const <Member>[];
    final picked = await showModalBottomSheet<String>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Who drives?', style: Theme.of(sheet).textTheme.titleLarge),
            const SizedBox(height: 14),
            MenuGroup(children: [
              for (var i = 0; i < members.length; i++)
                MenuRow(
                  icon: Icons.person_rounded,
                  color: FamliqColors.people[i % FamliqColors.people.length],
                  title: members[i].userId == f.userId ? 'Me' : f.nameFor(members[i].userId),
                  trailing: _driver == members[i].userId
                      ? Icon(Icons.check_circle_rounded, color: Theme.of(sheet).colorScheme.primary)
                      : null,
                  onTap: () => Navigator.of(sheet).pop(members[i].userId),
                ),
              MenuRow(
                icon: Icons.block_rounded,
                color: FamliqColors.muted,
                title: 'Nobody needs to drive',
                trailing: _driver == null ? Icon(Icons.check_circle_rounded, color: Theme.of(sheet).colorScheme.primary) : null,
                onTap: () => Navigator.of(sheet).pop(''),
              ),
            ]),
          ]),
        ),
      ),
    );
    if (picked != null && mounted) setState(() => _driver = picked.isEmpty ? null : picked);
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    String? error;
    if (title.isEmpty) {
      error = 'Give the event a title';
    } else if (!_allDay && !_endAt.isAfter(_startAt)) {
      error = 'The event must end after it starts';
    }
    setState(() => _error = error);
    if (error != null) return;
    final navigator = Navigator.of(context);
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b), () async {
      await f.saveEvent(
        eventId: _e?.id,
        title: title,
        category: _category,
        start: _startAt,
        end: _endAt,
        allDay: _allDay,
        location: _location.text,
        notes: _notes.text,
        driverId: _driver,
        forIds: _for.toList(),
        weekly: _weekly,
      );
    });
    if (ok) navigator.pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final conflicts = _driverConflicts;
    String fmt(TimeOfDay t) => clock(DateTime.utc(2000, 1, 1, t.hour, t.minute));
    return Scaffold(
      appBar: SubPageBar(
        title: _e == null ? (widget.screenTitle ?? 'New event') : 'Edit event',
        close: true,
        action: _busy
            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.2))
            : TextButton(onPressed: _save, child: const Text('Save')),
      ),
      body: PageBody(children: [
        TextField(
          controller: _title,
          autofocus: _e == null,
          enabled: !_busy,
          maxLength: 120,
          textCapitalization: TextCapitalization.sentences,
          style: const TextStyle(fontSize: 17),
          decoration: InputDecoration(hintText: 'Title, e.g. Swimming lesson', errorText: _error, counterText: ''),
        ),
        const SizedBox(height: 10),
        if (widget.titleSuggestions.isNotEmpty && _e == null) ...[
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final t in widget.titleSuggestions)
              ActionChip(label: Text(t), onPressed: _busy ? null : () => setState(() => _title.text = t)),
          ]),
          const SizedBox(height: 14),
        ],
        _label(context, 'For'),
        PeopleChips(
          family: f,
          multi: true,
          selected: _for,
          enabled: !_busy,
          onChanged: (next) => setState(() => _for
            ..clear()
            ..addAll(next)),
        ),
        const SizedBox(height: 14),
        _label(context, 'Type'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final c in EventCategory.values)
            ChoiceChip(
              avatar: Icon(categoryIcon(c), size: 18, color: categoryColor(c)),
              label: Text(c.label),
              selected: _category == c,
              showCheckmark: false,
              selectedColor: scheme.secondaryContainer,
              onSelected: (_) => setState(() => _category = c),
            ),
        ]),
        const SizedBox(height: 18),
        MenuGroup(children: [
          MenuRow(
            icon: Icons.calendar_today_outlined,
            title: '${weekdayLong[_day.weekday - 1]}, ${_day.day} ${monthNames[_day.month - 1].substring(0, 3)}',
            onTap: _busy ? null : _pickDay,
          ),
          if (!_allDay) ...[
            MenuRow(icon: Icons.schedule_rounded, color: FamliqColors.info, title: 'Starts', value: fmt(_start),
                onTap: _busy ? null : () => _pickTime(start: true)),
            MenuRow(icon: Icons.schedule_outlined, color: FamliqColors.info, title: 'Ends', value: fmt(_end),
                onTap: _busy ? null : () => _pickTime(start: false)),
          ],
          MenuRow(
            icon: Icons.wb_sunny_outlined,
            color: FamliqColors.warning,
            title: 'All day',
            trailing: Switch(value: _allDay, onChanged: _busy ? null : (v) => setState(() => _allDay = v)),
          ),
          MenuRow(
            icon: Icons.repeat_rounded,
            color: FamliqColors.teal,
            title: 'Repeat every week',
            subtitle: _weekly ? 'Every ${weekdayLong[_day.weekday - 1]}' : 'Once',
            trailing: Switch(value: _weekly, onChanged: _busy ? null : (v) => setState(() => _weekly = v)),
          ),
          MenuRow(
            icon: Icons.directions_car_outlined,
            title: 'Who drives',
            value: _driver == null ? 'Nobody' : (_driver == f.userId ? 'Me' : f.nameFor(_driver!)),
            onTap: _busy ? null : _pickDriver,
          ),
          const MenuRow(
            icon: Icons.notifications_none_rounded,
            color: FamliqColors.muted,
            title: 'Remind',
            trailing: SoonPill(),
          ),
        ]),
        if (conflicts.isNotEmpty) ...[
          const SizedBox(height: 12),
          SoftCard(
            color: FamliqColors.warning.withValues(alpha: 0.10),
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              const IconBadge(Icons.warning_amber_rounded, color: FamliqColors.warning, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '${_driver == f.userId ? 'You also have' : '${f.nameFor(_driver!)} also has'} '
                  '${conflicts.first.title} at ${clock(conflicts.first.start)}. Choose someone else to drive?',
                  style: const TextStyle(fontSize: 14, height: 1.35),
                ),
              ),
            ]),
          ),
        ],
        const SizedBox(height: 18),
        _label(context, 'Location'),
        TextField(
          controller: _location,
          enabled: !_busy,
          maxLength: 120,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(hintText: 'e.g. Sharjah Club', counterText: '', prefixIcon: Icon(Icons.place_outlined)),
        ),
        const SizedBox(height: 14),
        _label(context, 'Notes'),
        TextField(
          controller: _notes,
          enabled: !_busy,
          maxLength: 1000,
          minLines: 3,
          maxLines: 6,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Anything to bring or remember', counterText: ''),
        ),
        const SizedBox(height: 22),
        BusyButton(label: _e == null ? 'Add to calendar' : 'Save changes', busy: _busy, onPressed: _save),
      ]),
    );
  }

  Widget _label(BuildContext context, String text) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
        child: Text(text, style: TextStyle(fontSize: 15, color: Theme.of(context).colorScheme.onSurfaceVariant)),
      );
}
