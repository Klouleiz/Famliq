import 'package:flutter/material.dart';

import '../data/calendar.dart';
import '../data/models.dart';
import '../state/family_controller.dart';
import '../theme.dart';
import '../widgets/calendar_widgets.dart';
import '../widgets/common.dart';
import 'event_detail_screen.dart';
import 'event_editor_screen.dart';
import 'vault_document_screen.dart';

enum CalView { day, week, month }

/// CA1 Week & day · CA2 Month · CA5 Overlap fix · CA6 Filter · CA7 Empty.
class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key, required this.family, this.initialView = CalView.week, this.initialDay});
  final FamilyController family;
  final CalView initialView;
  final DateTime? initialDay;

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  late CalView _view = widget.initialView;
  late DateTime _day = dayOf(widget.initialDay ?? widget.family.familyNow());
  final Set<String> _hiddenPeople = {};
  final Set<EventCategory> _hiddenTypes = {};
  final Set<String> _keptClashes = {};

  FamilyController get f => widget.family;
  DateTime get _today => dayOf(f.familyNow());

  bool _visible(CalItem i) {
    if (_hiddenTypes.contains(i.isPickup ? EventCategory.school : i.category)) return false;
    if (_hiddenPeople.isEmpty) return true;
    final people = {if (i.driverId != null) i.driverId!, ...i.forIds};
    return people.isEmpty || people.any((p) => !_hiddenPeople.contains(p));
  }

  List<CalItem> _itemsOn(DateTime day) => f.itemsOn(day).where(_visible).toList();

  String _clashKey(Clash c) => '${c.first.key}|${c.second.key}';

  void _shift(int direction) => setState(() {
        switch (_view) {
          case CalView.day:
            _day = _day.add(Duration(days: direction));
          case CalView.week:
            _day = _day.add(Duration(days: 7 * direction));
          case CalView.month:
            final target = DateTime.utc(_day.year, _day.month + direction, 1);
            final lastDay = DateTime.utc(target.year, target.month + 1, 0).day;
            _day = DateTime.utc(target.year, target.month, _day.day > lastDay ? lastDay : _day.day);
        }
      });

  Future<void> _open(CalItem item) async {
    final doc = item.document;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) =>
          doc != null ? VaultDocumentScreen(family: f, docId: doc.id) : EventDetailScreen(family: f, item: item),
    ));
  }

  Future<void> _add() async {
    final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => EventEditorScreen(family: f, day: _day),
    ));
    if (saved == true && mounted) showMessage(context, 'Added to the family calendar.');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: SubPageBar(
          title: 'Calendar',
          action: RoundIconButton(
            icon: Icons.tune_rounded,
            tooltip: 'Filter',
            badge: _hiddenPeople.length + _hiddenTypes.length,
            onPressed: _filterSheet,
          ),
        ),
        floatingActionButton: FloatingActionButton(
          onPressed: _add,
          tooltip: 'New event',
          backgroundColor: FamliqColors.accent,
          foregroundColor: Colors.white,
          shape: const CircleBorder(),
          child: const Icon(Icons.add_rounded, size: 30),
        ),
        body: ListenableBuilder(
          listenable: f,
          builder: (context, _) {
            final data = f.data;
            if (data == null) return const Center(child: CircularProgressIndicator());
            if (data.events.isEmpty && data.pickups.every((p) => p.status == PickupStatus.declined)) {
              return _empty(context);
            }
            return RefreshIndicator(
              onRefresh: f.load,
              child: PageBody(padding: const EdgeInsets.fromLTRB(22, 4, 22, 110), children: [
                _header(context),
                const SizedBox(height: 14),
                _segments(context),
                const SizedBox(height: 14),
                switch (_view) {
                  CalView.day => _dayBar(context),
                  CalView.week => _weekStrip(context),
                  CalView.month => _monthGrid(context),
                },
                ..._dayList(context),
              ]),
            );
          },
        ),
      );

  Widget _header(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final title = _view == CalView.month ? '${monthNames[_day.month - 1]} ${_day.year}' : monthNames[_day.month - 1];
    final today = _today;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(title, maxLines: 1, style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontSize: 30)),
          ),
        ),
        const SizedBox(width: 8),
        RoundIconButton(icon: Icons.chevron_left_rounded, tooltip: 'Previous', onPressed: () => _shift(-1)),
        const SizedBox(width: 8),
        RoundIconButton(icon: Icons.chevron_right_rounded, tooltip: 'Next', onPressed: () => _shift(1)),
      ]),
      const SizedBox(height: 2),
      if (sameDate(_day, today))
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text.rich(TextSpan(children: [
            TextSpan(text: 'Today', style: TextStyle(color: scheme.primary, fontWeight: FontWeight.w600)),
            TextSpan(text: ' · ${longDay(today)}', style: TextStyle(color: scheme.onSurfaceVariant)),
          ])),
        )
      else
        TextButton.icon(
          style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 36)),
          onPressed: () => setState(() => _day = today),
          icon: const Icon(Icons.undo_rounded, size: 18),
          label: Text('Back to today · ${weekdayShort[today.weekday - 1]} ${today.day}'),
        ),
    ]);
  }

  Widget _segments(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SoftCard(
      padding: const EdgeInsets.all(5),
      child: Row(children: [
        for (final (v, label) in const [(CalView.day, 'Day'), (CalView.week, 'Week'), (CalView.month, 'Month')])
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _view = v),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(vertical: 11),
                decoration: BoxDecoration(
                  color: _view == v ? FamliqColors.accent : Colors.transparent,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Text(label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: _view == v ? Colors.white : scheme.onSurfaceVariant,
                    )),
              ),
            ),
          ),
      ]),
    );
  }

  Widget _dayBar(BuildContext context) => SoftCard(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        child: Row(children: [
          Icon(Icons.today_outlined, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(child: Text(longDay(_day), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600))),
        ]),
      );

  Widget _weekStrip(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final today = _today;
    return SoftCard(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      child: Row(children: [
        for (final d in weekDays(_day))
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _day = d),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: sameDate(d, _day) ? FamliqColors.accent : Colors.transparent,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(children: [
                  Text(weekdayShort[d.weekday - 1],
                      style: TextStyle(fontSize: 13, color: sameDate(d, _day) ? Colors.white70 : scheme.onSurfaceVariant)),
                  const SizedBox(height: 6),
                  Text('${d.day}',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: sameDate(d, today) || sameDate(d, _day) ? FontWeight.w700 : FontWeight.w500,
                        color: sameDate(d, _day)
                            ? Colors.white
                            : (sameDate(d, today) ? scheme.primary : scheme.onSurface),
                      )),
                  const SizedBox(height: 6),
                  DayDots(items: _itemsOn(d), onAccent: sameDate(d, _day)),
                ]),
              ),
            ),
          ),
      ]),
    );
  }

  Widget _monthGrid(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final today = _today;
    final days = monthGrid(_day);
    return SoftCard(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
      child: Column(children: [
        Row(children: [
          for (final w in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
            Expanded(child: Text(w, textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant))),
        ]),
        const SizedBox(height: 6),
        for (var row = 0; row < days.length ~/ 7; row++)
          Row(children: [
            for (final d in days.sublist(row * 7, row * 7 + 7))
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _day = d),
                  child: Container(
                    margin: const EdgeInsets.all(2),
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    decoration: BoxDecoration(
                      color: sameDate(d, _day) ? FamliqColors.accent : Colors.transparent,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(children: [
                      Text('${d.day}',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: sameDate(d, today) || sameDate(d, _day) ? FontWeight.w700 : FontWeight.w500,
                            color: sameDate(d, _day)
                                ? Colors.white
                                : d.month != _day.month
                                    ? scheme.onSurfaceVariant.withValues(alpha: 0.45)
                                    : (sameDate(d, today) ? scheme.primary : scheme.onSurface),
                          )),
                      const SizedBox(height: 4),
                      DayDots(items: d.month == _day.month ? _itemsOn(d) : const [], onAccent: sameDate(d, _day)),
                    ]),
                  ),
                ),
              ),
          ]),
      ]),
    );
  }

  List<Widget> _dayList(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final items = _itemsOn(_day);
    final clashes = driverClashes(items).where((c) => !_keptClashes.contains(_clashKey(c))).toList();
    final clashing = {for (final c in clashes) ...[c.first.key, c.second.key]};
    return [
      for (final c in clashes.take(2)) ...[
        const SizedBox(height: 14),
        SoftCard(
          color: scheme.secondaryContainer,
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
          child: Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(color: FamliqColors.accent, shape: BoxShape.circle),
              child: const Center(child: FamliqMark(size: 24, onAccent: true)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Two plans overlap at ${clock(c.second.start)} and '
                '${f.labelFor(c.driverId) == 'You' ? 'you can’t' : '${f.labelFor(c.driverId)} can’t'} drive both.',
                style: const TextStyle(fontSize: 15, height: 1.3),
              ),
            ),
            TextButton(onPressed: () => _fixSheet(c, items), child: const Text('Fix')),
          ]),
        ),
      ],
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 22, 4, 12),
        child: Row(children: [
          Expanded(
            child: Text(
              _view == CalView.day ? 'Plans' : '${weekdayLong[_day.weekday - 1]} ${_day.day}',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(fontSize: 22),
            ),
          ),
          Text(items.isEmpty ? '' : '${items.length} ${items.length == 1 ? 'plan' : 'plans'}',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: scheme.primary)),
        ]),
      ),
      if (items.isEmpty)
        SoftCard(
          onTap: _add,
          padding: const EdgeInsets.all(18),
          child: Row(children: [
            const IconBadge(Icons.wb_sunny_outlined, color: FamliqColors.warning, size: 44),
            const SizedBox(width: 12),
            const Expanded(child: Text('Nothing planned. Tap to add something.', style: TextStyle(fontSize: 15))),
          ]),
        )
      else
        for (final i in items) CalItemRow(family: f, item: i, clash: clashing.contains(i.key), onTap: () => _open(i)),
    ];
  }

  Widget _empty(BuildContext context) => PageBody(children: [
        const SizedBox(height: 90),
        const Center(child: IconBadge(Icons.calendar_month_outlined, color: FamliqColors.info, size: 96)),
        const SizedBox(height: 28),
        Text('Your family calendar', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 12),
        Text('Add school runs, practices and visits. Everyone sees who’s where — and who drives.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16, height: 1.4, color: Theme.of(context).colorScheme.onSurfaceVariant)),
        const SizedBox(height: 26),
        FilledButton.icon(onPressed: _add, icon: const Icon(Icons.add_rounded), label: const Text('Add first event')),
        const SizedBox(height: 40),
        const MenuGroup(children: [
          MenuRow(
            icon: Icons.link_rounded,
            title: 'Import from Google or Apple',
            subtitle: 'Bring your existing events',
            trailing: SoonPill(),
          ),
        ]),
      ]);

  // CA6 — filter people and types.
  Future<void> _filterSheet() async {
    final month = monthGrid(_day);
    final monthItems = f.itemsBetween(month.first, month.last.add(const Duration(days: 1)));
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => StatefulBuilder(builder: (sheet, setSheet) {
        void update(VoidCallback change) {
          setSheet(change);
          setState(() {});
        }

        final data = f.data;
        final shown = monthItems.where(_visible).length;
        final scheme = Theme.of(sheet).colorScheme;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(child: Text('Show on calendar', style: Theme.of(sheet).textTheme.titleLarge)),
                TextButton(
                  onPressed: () => update(() {
                    _hiddenPeople.clear();
                    _hiddenTypes.clear();
                  }),
                  child: const Text('Reset'),
                ),
              ]),
              const SizedBox(height: 6),
              Text('People', style: TextStyle(color: scheme.onSurfaceVariant)),
              const SizedBox(height: 8),
              SoftCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(children: [
                  for (var i = 0; i < (data?.members.length ?? 0); i++) ...[
                    if (i > 0) const Divider(indent: 76, endIndent: 18),
                    Builder(builder: (_) {
                      final m = data!.members[i];
                      final count = monthItems
                          .where((it) => it.driverId == m.userId || it.forIds.contains(m.userId))
                          .length;
                      final name = m.userId == f.userId ? 'Me (${f.nameFor(m.userId)})' : f.nameFor(m.userId);
                      return SwitchListTile(
                        contentPadding: const EdgeInsets.fromLTRB(14, 2, 10, 2),
                        secondary: PersonAvatar(color: FamliqColors.people[i % FamliqColors.people.length], size: 44),
                        title: Text(name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
                        subtitle: Text('$count ${count == 1 ? 'plan' : 'plans'} this month'),
                        value: !_hiddenPeople.contains(m.userId),
                        onChanged: (on) => update(() => on ? _hiddenPeople.remove(m.userId) : _hiddenPeople.add(m.userId)),
                      );
                    }),
                  ],
                ]),
              ),
              const SizedBox(height: 16),
              Text('Types', style: TextStyle(color: scheme.onSurfaceVariant)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final c in EventCategory.values)
                  FilterChip(
                    label: Text(c.label),
                    selected: !_hiddenTypes.contains(c),
                    showCheckmark: false,
                    selectedColor: scheme.secondaryContainer,
                    onSelected: (on) => update(() => on ? _hiddenTypes.remove(c) : _hiddenTypes.add(c)),
                  ),
              ]),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () => Navigator.of(sheet).pop(),
                child: Text('Show $shown ${shown == 1 ? 'plan' : 'plans'}'),
              ),
            ]),
          ),
        );
      }),
    );
  }

  // CA5 — fix two plans for the same driver at the same time.
  Future<void> _fixSheet(Clash clash, List<CalItem> dayItems) async {
    final options = <(String title, String subtitle, FamilyEvent? event, String? driver)>[];
    for (final item in [clash.first, clash.second]) {
      final e = item.event;
      if (e == null || !f.canEdit(e)) continue;
      for (final id in freeDrivers(item, dayItems, f.memberIds)) {
        final who = f.labelFor(id);
        options.add((
          who == 'You' ? 'You drive ${item.title}' : '$who drives ${item.title}',
          '${who == 'You' ? 'You’re' : '$who is'} free at ${clock(item.start)}${e.weekly ? ' · every week' : ''}',
          e,
          id,
        ));
      }
    }
    options.add(('Keep both as they are', 'I’ll sort it out myself', null, null));
    var choice = 0;
    final who = f.labelFor(clash.driverId);
    final apply = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => StatefulBuilder(builder: (sheet, setSheet) {
        final scheme = Theme.of(sheet).colorScheme;
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                const IconBadge(Icons.warning_amber_rounded, color: FamliqColors.danger, size: 52),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Two plans at ${clock(clash.second.start)}', style: Theme.of(sheet).textTheme.titleLarge),
                    Text(who == 'You' ? 'You can’t drive to both' : '$who can’t drive to both',
                        style: TextStyle(color: scheme.onSurfaceVariant)),
                  ]),
                ),
              ]),
              const SizedBox(height: 16),
              SoftCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(children: [
                  for (var i = 0; i < 2; i++) ...[
                    if (i > 0) const Divider(indent: 72, endIndent: 18),
                    _clashTile([clash.first, clash.second][i]),
                  ],
                ]),
              ),
              const SizedBox(height: 16),
              Text('Famliq suggests', style: TextStyle(color: scheme.onSurfaceVariant)),
              const SizedBox(height: 8),
              for (var i = 0; i < options.length; i++) ...[
                _optionCard(sheet, options[i], selected: choice == i, onTap: () => setSheet(() => choice = i)),
                const SizedBox(height: 8),
              ],
              if (options.length == 1)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    'Only the organizer or the person who added an event can change its driver. Pickups are reassigned from Home.',
                    style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
                  ),
                ),
              const SizedBox(height: 8),
              FilledButton(onPressed: () => Navigator.of(sheet).pop(true), child: const Text('Apply')),
            ]),
          ),
        );
      }),
    );
    if (apply != true || !mounted) return;
    final picked = options[choice];
    if (picked.$3 == null) {
      setState(() => _keptClashes.add(_clashKey(clash)));
      return;
    }
    final ok = await guarded(context, setBusy: (_) {}, () => f.setDriver(picked.$3!, picked.$4));
    if (ok && mounted) showMessage(context, 'Done — ${picked.$1.replaceFirst('You drive', 'you drive')}.');
  }

  Widget _clashTile(CalItem item) => ListTile(
        leading: IconBadge(itemIcon(item), color: itemColor(item), size: 44),
        title: Text(item.title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text([
          '${clock(item.start)} – ${clock(item.end)}',
          if (item.location != null) item.location!,
        ].join(' · ')),
      );

  Widget _optionCard(BuildContext context, (String, String, FamilyEvent?, String?) o,
      {required bool selected, required VoidCallback onTap}) {
    final scheme = Theme.of(context).colorScheme;
    return SoftCard(
      onTap: onTap,
      color: selected ? scheme.secondaryContainer : null,
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      child: Row(children: [
        IconBadge(o.$3 == null ? Icons.check_rounded : Icons.directions_car_outlined,
            color: o.$3 == null ? FamliqColors.success : FamliqColors.accent, size: 40),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(o.$1, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            Text(o.$2, style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
          ]),
        ),
        Icon(selected ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
            color: selected ? scheme.primary : scheme.onSurfaceVariant),
      ]),
    );
  }
}
