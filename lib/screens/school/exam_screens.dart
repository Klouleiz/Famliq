import 'package:flutter/material.dart';

import '../../data/calendar.dart';
import '../../data/school.dart';
import '../../state/family_controller.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import 'homework_screens.dart';
import 'school_widgets.dart';

/// SC4 — exams for a child: coming up with prep progress, then past results.
class ExamsScreen extends StatefulWidget {
  const ExamsScreen({super.key, required this.family, this.childId});
  final FamilyController family;
  final String? childId;

  @override
  State<ExamsScreen> createState() => _ExamsScreenState();
}

class _ExamsScreenState extends State<ExamsScreen> {
  late String? _child = widget.childId ?? (widget.family.kids.isEmpty ? null : widget.family.kids.first.id);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.family,
        builder: (context, _) {
          final f = widget.family;
          final today = f.familyToday();
          final exams = _child == null ? const <Exam>[] : f.examsOf(_child!);
          final coming = exams.where((e) => !e.hasResult && !e.examOn.isBefore(today)).toList();
          final past = exams.where((e) => e.hasResult || e.examOn.isBefore(today)).toList()
            ..sort((a, b) => b.examOn.compareTo(a.examOn));
          return Scaffold(
            appBar: SubPageBar(
              title: 'Exams',
              action: RoundIconButton(
                icon: Icons.add_rounded,
                tooltip: 'Add an exam',
                onPressed: () => openExamEditor(context, f, childId: _child),
              ),
            ),
            body: PageBody(children: [
              ChildChips(family: f, selected: _child, onChanged: (id) => setState(() => _child = id)),
              const SizedBox(height: 14),
              if (coming.isEmpty)
                SoftCard(
                  onTap: () => openExamEditor(context, f, childId: _child),
                  padding: const EdgeInsets.all(18),
                  child: const Row(children: [
                    IconBadge(Icons.event_note_outlined, size: 46),
                    SizedBox(width: 14),
                    Expanded(child: Text('No exams coming up. Add one to get a prep plan.', style: TextStyle(fontSize: 15))),
                  ]),
                ),
              for (final e in coming) ...[ExamCard(family: f, exam: e), const SizedBox(height: 12)],
              if (past.isNotEmpty) ...[
                const GroupHeading('Past exams'),
                for (final e in past) ...[ExamCard(family: f, exam: e), const SizedBox(height: 12)],
              ],
            ]),
          );
        },
      );
}

Future<void> openExamEditor(BuildContext context, FamilyController f, {String? childId, Exam? exam}) async {
  final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => ExamEditor(family: f, exam: exam, childId: childId),
  ));
  if (saved == true && context.mounted) showMessage(context, exam == null ? 'Exam added.' : 'Saved.');
}

/// SC5 — the prep plan for one exam, and its result afterwards.
class ExamScreen extends StatelessWidget {
  const ExamScreen({super.key, required this.family, required this.examId});
  final FamilyController family;
  final String examId;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: family,
        builder: (context, _) {
          final f = family;
          final e = f.exam(examId);
          if (e == null) {
            return const Scaffold(appBar: SubPageBar(title: 'Prep plan'), body: Center(child: Text('This exam was removed.')));
          }
          final scheme = Theme.of(context).colorScheme;
          final today = f.familyToday();
          final now = f.familyNow();
          final (icon, color) = subjectLook(f, e.subjectId);
          final subject = f.subjectName(e.subjectId);
          final over = e.examOn.isBefore(today) || e.hasResult;
          final nextIndex = e.prep.indexWhere((p) => !p.done);
          final busy = _busyNote(f, e, today);
          return Scaffold(
            appBar: SubPageBar(
              title: over ? 'Exam' : 'Prep plan',
              action: RoundIconButton(
                icon: Icons.edit_outlined,
                tooltip: 'Edit',
                onPressed: () => openExamEditor(context, f, exam: e),
              ),
            ),
            body: PageBody(children: [
              Row(children: [
                IconBadge(icon, color: color, size: 58),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${f.nameFor(e.childId)} · ${examWhen(e)}', style: TextStyle(color: scheme.onSurfaceVariant)),
                    Text(subject.isEmpty ? e.topic : '$subject exam',
                        style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontSize: 25)),
                    if (subject.isNotEmpty) Text(e.topic, style: TextStyle(fontSize: 15, color: scheme.onSurfaceVariant)),
                  ]),
                ),
              ]),
              const SizedBox(height: 16),
              if (over)
                SoftCard(
                  onTap: () => showResultSheet(context, f, e),
                  padding: const EdgeInsets.all(18),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Result', style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
                        Text(e.resultText ?? 'Not added yet',
                            style: TextStyle(
                              fontSize: e.hasResult ? 40 : 22,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -1,
                              color: e.hasResult ? scoreColor(e.score) : null,
                            )),
                      ]),
                    ),
                    FilledButton.tonal(
                      onPressed: () => showResultSheet(context, f, e),
                      child: Text(e.hasResult ? 'Change' : 'Add result'),
                    ),
                  ]),
                )
              else if (e.prep.isNotEmpty)
                SoftCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Ready', style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
                    Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text('${(e.ready * 100).round()}%',
                          style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w700, letterSpacing: -1)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text('${e.prepDone} of ${e.prep.length} sessions',
                              textAlign: TextAlign.end,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
                        ),
                      ),
                    ]),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: e.ready,
                        minHeight: 8,
                        color: FamliqColors.accent,
                        backgroundColor: FamliqColors.accent.withValues(alpha: 0.12),
                      ),
                    ),
                  ]),
                ),
              if (e.prep.isEmpty && !over)
                SoftCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const Text('No prep plan yet', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Text('Famliq picks a few free evenings before the exam for short study sessions.',
                        style: TextStyle(fontSize: 15, color: scheme.onSurfaceVariant)),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: () async {
                        final plan = makePrepPlan(
                          examOn: e.examOn,
                          today: today,
                          busyEvening: busyEveningFor(f.itemsForChild(e.childId, today, e.examOn), e.childId),
                        );
                        if (plan.sessions.isEmpty) {
                          showMessage(context, 'There are no free evenings before the exam.');
                          return;
                        }
                        await guarded(context, setBusy: (_) {}, () => f.updatePrep(e, plan.sessions));
                      },
                      icon: const Icon(Icons.auto_fix_high_outlined),
                      label: const Text('Make a prep plan'),
                    ),
                  ]),
                ),
              if (e.prep.isNotEmpty) ...[
                const GroupHeading('Sessions'),
                listCard([
                  for (var i = 0; i < e.prep.length; i++)
                    _SessionRow(
                      session: e.prep[i],
                      next: i == nextIndex && !over,
                      now: now,
                      onTap: () {
                        final prep = [...e.prep];
                        prep[i] = prep[i].copyWith(done: !prep[i].done);
                        guarded(context, setBusy: (_) {}, () => f.updatePrep(e, prep));
                      },
                    ),
                ]),
              ],
              if (busy != null && !over) ...[const SizedBox(height: 12), SchoolInsight(busy)],
              if ((e.notes ?? '').isNotEmpty) ...[
                const SizedBox(height: 12),
                SoftCard(padding: const EdgeInsets.all(18), child: Text(e.notes!, style: const TextStyle(fontSize: 15))),
              ],
            ]),
          );
        },
      );

  /// "Tue and Wed evenings are busy on the calendar — sessions are on the free ones."
  static String? _busyNote(FamilyController f, Exam e, DateTime today) {
    if (e.prep.isEmpty) return null;
    final from = e.prep.first.on.isBefore(today) ? e.prep.first.on : today;
    final busy = busyEveningFor(f.itemsForChild(e.childId, from, e.examOn), e.childId);
    final days = <DateTime>[];
    for (var d = from; d.isBefore(e.examOn); d = d.add(const Duration(days: 1))) {
      if (busy(d) && !e.prep.any((p) => sameDate(p.on, d))) days.add(d);
    }
    if (days.isEmpty) return 'Sessions are on evenings with nothing else on the family calendar.';
    final names = [for (final d in days.take(3)) weekdayName(d.weekday)];
    final list = names.length == 1 ? names.first : '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';
    return '$list ${days.length == 1 ? 'evening is' : 'evenings are'} busy on the calendar — sessions are on the free ones.';
  }
}

class _SessionRow extends StatelessWidget {
  const _SessionRow({required this.session, required this.next, required this.now, required this.onTap});
  final PrepSession session;
  final bool next;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final s = session;
    final today = DateTime.utc(now.year, now.month, now.day);
    final when = sameDate(s.on, today) ? 'Tonight ${clock12(s.at)}' : clock12(s.at);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(children: [
          IconBadge(Icons.schedule_rounded, color: s.done ? FamliqColors.success : FamliqColors.accent, size: 44),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${weekdayName(s.on.weekday)} · ${s.title}',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              Text(s.done ? '${s.minutes} min · done' : '$when · ${s.minutes} min',
                  style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
            ]),
          ),
          const SizedBox(width: 8),
          if (s.done)
            const StatusPill('Done', color: FamliqColors.success)
          else if (next)
            const StatusPill('Next', color: FamliqColors.accent)
          else
            Icon(Icons.radio_button_unchecked_rounded, color: scheme.outline),
        ]),
      ),
    );
  }
}

/// Add or change an exam's result: a percentage, a grade, or both.
Future<void> showResultSheet(BuildContext context, FamilyController f, Exam e) async {
  final score = TextEditingController(text: e.score == null ? '' : e.resultText!.split('%').first);
  final grade = TextEditingController(text: e.grade ?? '');
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) {
      var busy = false;
      String? error;
      return StatefulBuilder(builder: (sheet, setState) {
        Future<void> save() async {
          final text = score.text.replaceAll('%', '').trim();
          final value = text.isEmpty ? null : double.tryParse(text);
          if (text.isNotEmpty && (value == null || value < 0 || value > 100)) {
            setState(() => error = 'Enter a percentage from 0 to 100');
            return;
          }
          final navigator = Navigator.of(sheet);
          final ok = await guarded(sheet, setBusy: (b) => setState(() => busy = b),
              () => f.setExamResult(e, score: value, grade: grade.text));
          if (ok) navigator.pop(true);
        }

        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(sheet).viewInsets.bottom),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Result', style: Theme.of(sheet).textTheme.titleLarge),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(
                    child: TextField(
                      controller: score,
                      enabled: !busy,
                      autofocus: true,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(labelText: 'Score', suffixText: '%', errorText: error),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: grade,
                      enabled: !busy,
                      maxLength: 3,
                      textCapitalization: TextCapitalization.characters,
                      decoration: const InputDecoration(labelText: 'Grade', hintText: 'A, B+…', counterText: ''),
                    ),
                  ),
                ]),
                const SizedBox(height: 18),
                BusyButton(label: 'Save', busy: busy, onPressed: save),
              ]),
            ),
          ),
        );
      });
    },
  );
  score.dispose();
  grade.dispose();
  if (saved == true && context.mounted) showMessage(context, 'Result saved.');
}

/// SC10 — add or edit an exam, with an automatic prep plan and a calendar entry.
class ExamEditor extends StatefulWidget {
  const ExamEditor({super.key, required this.family, this.exam, this.childId});
  final FamilyController family;
  final Exam? exam;
  final String? childId;

  @override
  State<ExamEditor> createState() => _ExamEditorState();
}

class _ExamEditorState extends State<ExamEditor> {
  FamilyController get f => widget.family;
  Exam? get e => widget.exam;

  late String? _child = e?.childId ?? widget.childId ?? (f.kids.isEmpty ? null : f.kids.first.id);
  late SubjectChoice _subject = SubjectChoice(id: e?.subjectId);
  late final _topic = TextEditingController(text: e?.topic ?? '');
  late final _notes = TextEditingController(text: e?.notes ?? '');
  late DateTime _on = e?.examOn ?? f.familyToday().add(const Duration(days: 7));
  late String? _time = e == null ? '08:00' : e!.examTime;
  late bool _prep = e == null || e!.prep.isNotEmpty;
  late bool _calendar = e == null || e!.eventId != null;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _topic.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final child = _child;
    final topic = _topic.text.trim();
    if (child == null) {
      setState(() => _error = 'Choose who it’s for');
      return;
    }
    if (topic.isEmpty) {
      setState(() => _error = 'What is the exam on?');
      return;
    }
    setState(() => _error = null);
    final navigator = Navigator.of(context);
    final today = f.familyToday();
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b), () async {
      final subjectId = await _subject.resolve(f, child);
      var prep = e?.prep ?? const <PrepSession>[];
      final moved = e == null || !sameDate(e!.examOn, _on) || e!.childId != child;
      if (!_prep) {
        prep = const [];
      } else if (prep.isEmpty || moved) {
        prep = makePrepPlan(
          examOn: _on,
          today: today,
          busyEvening: busyEveningFor(f.itemsForChild(child, today, _on), child),
        ).sessions;
      }
      await f.saveExam(
        Exam(
          id: e?.id ?? '',
          childId: child,
          subjectId: subjectId,
          topic: topic,
          examOn: _on,
          examTime: _time,
          prep: prep,
          score: e?.score,
          grade: e?.grade,
          notes: _notes.text,
          eventId: e?.eventId,
        ),
        isNew: e == null,
        addToCalendar: _calendar,
      );
    });
    if (ok) navigator.pop(true);
  }

  Future<void> _delete() async {
    final exam = e;
    if (exam == null) return;
    final yes = await confirmRemove(context, 'Remove this exam?', 'Its prep plan and result go too, for everyone.');
    if (!yes || !mounted) return;
    final navigator = Navigator.of(context);
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b), () => f.deleteExam(exam));
    if (ok) {
      navigator.pop();
      navigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final today = f.familyToday();
    final childName = _child == null ? 'your child' : f.nameFor(_child!);
    return Scaffold(
      appBar: SubPageBar(
        title: e == null ? 'Add exam' : 'Edit exam',
        close: true,
        action: _busy
            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.2))
            : TextButton(onPressed: _save, child: const Text('Save')),
      ),
      body: PageBody(children: [
        ChildChips(
          family: f,
          selected: _child,
          onChanged: _busy
              ? null
              : (id) => setState(() {
                    if (id != _child) _subject = const SubjectChoice();
                    _child = id;
                  }),
        ),
        const SizedBox(height: 14),
        fieldLabel(context, 'Subject'),
        SubjectChips(family: f, childId: _child, value: _subject, onChanged: _busy ? null : (v) => setState(() => _subject = v)),
        const SizedBox(height: 14),
        fieldLabel(context, 'Topic'),
        TextField(
          controller: _topic,
          enabled: !_busy,
          maxLength: 120,
          autofocus: e == null,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(hintText: 'e.g. Reading comprehension', errorText: _error, counterText: ''),
        ),
        const SizedBox(height: 12),
        MenuGroup(children: [
          MenuRow(
            icon: Icons.calendar_today_outlined,
            color: FamliqColors.info,
            title: 'Date',
            value: dayDate(_on),
            onTap: _busy
                ? null
                : () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: DateTime(_on.year, _on.month, _on.day),
                      firstDate: DateTime(today.year - 1),
                      lastDate: DateTime(today.year + 2),
                    );
                    if (picked != null && mounted) setState(() => _on = DateTime.utc(picked.year, picked.month, picked.day));
                  },
          ),
          MenuRow(
            icon: Icons.schedule_rounded,
            color: FamliqColors.warning,
            title: 'Time',
            value: _time == null ? 'Not sure' : clock12(_time!),
            onTap: _busy
                ? null
                : () async {
                    final p = (_time ?? '08:00').split(':');
                    final t = await showTimePicker(
                        context: context, initialTime: TimeOfDay(hour: int.parse(p[0]), minute: int.parse(p[1])));
                    if (t != null && mounted) {
                      setState(() => _time = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}');
                    }
                  },
          ),
          MenuRow(
            icon: Icons.auto_fix_high_outlined,
            color: FamliqColors.accent,
            title: 'Make a prep plan',
            subtitle: 'Short sessions on free evenings before',
            trailing: Switch(value: _prep, onChanged: _busy ? null : (v) => setState(() => _prep = v)),
          ),
          MenuRow(
            icon: Icons.event_available_outlined,
            color: FamliqColors.success,
            title: 'Add to calendar',
            subtitle: 'On the family calendar for $childName',
            trailing: Switch(value: _calendar, onChanged: _busy ? null : (v) => setState(() => _calendar = v)),
          ),
        ]),
        if (_prep) ...[
          const SizedBox(height: 12),
          SchoolInsight('I’ll fit the sessions around $childName’s calendar.'),
        ],
        const SizedBox(height: 14),
        fieldLabel(context, 'Notes'),
        TextField(
          controller: _notes,
          enabled: !_busy,
          maxLength: 500,
          minLines: 2,
          maxLines: 4,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(hintText: 'Pages to revise, what to bring…', counterText: '',
              hintStyle: TextStyle(color: scheme.onSurfaceVariant)),
        ),
        const SizedBox(height: 22),
        BusyButton(label: e == null ? 'Save' : 'Save changes', busy: _busy, onPressed: _save),
        if (e != null) ...[
          const SizedBox(height: 8),
          TextButton(
            onPressed: _busy ? null : _delete,
            style: TextButton.styleFrom(foregroundColor: FamliqColors.danger),
            child: const Text('Remove exam'),
          ),
        ],
      ]),
    );
  }
}
