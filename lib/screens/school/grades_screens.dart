import 'package:flutter/material.dart';

import '../../data/school.dart';
import '../../state/family_controller.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import 'exam_screens.dart';
import 'homework_screens.dart';
import 'school_widgets.dart';

/// SC6 — subjects and grades for a child.
class GradesScreen extends StatefulWidget {
  const GradesScreen({super.key, required this.family, this.childId});
  final FamilyController family;
  final String? childId;

  @override
  State<GradesScreen> createState() => _GradesScreenState();
}

class _GradesScreenState extends State<GradesScreen> {
  late String? _child = widget.childId ?? (widget.family.kids.isEmpty ? null : widget.family.kids.first.id);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.family,
        builder: (context, _) {
          final f = widget.family;
          final scheme = Theme.of(context).colorScheme;
          final today = f.familyToday();
          final child = _child;
          final subjects = child == null ? const <SchoolSubject>[] : f.subjectsOf(child);
          final exams = child == null ? const <Exam>[] : f.examsOf(child);
          final avg = child == null ? null : termAverage(f.allExams, child, today);
          final note = gradesNote(exams, subjects);
          final change = avg?.change;
          final average = avg?.average;
          return Scaffold(
            appBar: SubPageBar(
              title: 'Subjects & grades',
              action: child == null
                  ? null
                  : RoundIconButton(
                      icon: Icons.add_rounded,
                      tooltip: 'Add a subject',
                      onPressed: () => showSubjectSheet(context, f, childId: child),
                    ),
            ),
            body: PageBody(children: [
              ChildChips(family: f, selected: _child, onChanged: (id) => setState(() => _child = id)),
              const SizedBox(height: 14),
              SoftCard(
                padding: const EdgeInsets.all(18),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Term ${avg?.term ?? schoolTerm(today).term} average',
                          style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
                      Text(average == null ? '—' : '${average.round()}%',
                          style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w700, letterSpacing: -1)),
                      if (average == null)
                        Text('Add exam results to see it.', style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
                    ]),
                  ),
                  if (change != null)
                    StatusPill('${change >= 0 ? '+' : ''}${change.round()}% vs last term',
                        color: change >= 0 ? FamliqColors.success : FamliqColors.warning),
                ]),
              ),
              const SizedBox(height: 12),
              if (subjects.isEmpty)
                SoftCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const Text('No subjects yet. They’re added as you add homework and exams — or add the usual ones now.',
                        style: TextStyle(fontSize: 15)),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: child == null
                          ? null
                          : () => guarded(context, setBusy: (_) {}, () async {
                                for (final k in defaultSubjectKinds) {
                                  await f.ensureSubject(child, kind: k);
                                }
                                await f.load();
                              }),
                      child: const Text('Add Math, Science, English, Arabic and Art'),
                    ),
                  ]),
                )
              else
                listCard([
                  for (final s in subjects)
                    _SubjectGradeRow(family: f, subject: s, last: resultsFor(exams, s.id).firstOrNull),
                ]),
              if (note != null) ...[const SizedBox(height: 12), SchoolInsight(note)],
            ]),
          );
        },
      );
}

class _SubjectGradeRow extends StatelessWidget {
  const _SubjectGradeRow({required this.family, required this.subject, required this.last});
  final FamilyController family;
  final SchoolSubject subject;
  final Exam? last;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final l = last;
    return InkWell(
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => SubjectScreen(family: family, subjectId: subject.id),
      )),
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(children: [
          IconBadge(subjectIcon(subject.kind), color: subjectColor(subject.kind), size: 46),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(subject.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              Text(l == null ? 'No results yet' : 'Last test · ${dayMon(l.examOn)}',
                  style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
            ]),
          ),
          if (l != null)
            Text(
              l.score != null ? '${l.score!.round()}%' : l.grade!,
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: scoreColor(l.score)),
            ),
        ]),
      ),
    );
  }
}

/// SC11 — one subject: last test, what's coming, past results.
class SubjectScreen extends StatelessWidget {
  const SubjectScreen({super.key, required this.family, required this.subjectId});
  final FamilyController family;
  final String subjectId;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: family,
        builder: (context, _) {
          final f = family;
          final s = f.subject(subjectId);
          if (s == null) {
            return const Scaffold(appBar: SubPageBar(title: 'Subject'), body: Center(child: Text('This subject was removed.')));
          }
          final scheme = Theme.of(context).colorScheme;
          final today = f.familyToday();
          final results = resultsFor(f.allExams, s.id);
          final soon = f.allExams.where((e) => e.subjectId == s.id && !e.hasResult && !e.examOn.isBefore(today)).toList()
            ..sort((a, b) => a.examOn.compareTo(b.examOn));
          final open = f.allHomework.where((h) => h.subjectId == s.id && !h.done).toList()
            ..sort((a, b) => a.dueOn.compareTo(b.dueOn));
          final last = results.firstOrNull;
          Widget stat(IconData icon, Color color, String value, String label, {String? unit}) => Expanded(
                child: SoftCard(
                  padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    IconBadge(icon, color: color, size: 40),
                    const SizedBox(height: 12),
                    Text.rich(TextSpan(children: [
                      TextSpan(text: value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                      if (unit != null) TextSpan(text: ' $unit', style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
                    ])),
                    Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
                  ]),
                ),
              );
          return Scaffold(
            appBar: SubPageBar(
              title: '',
              action: RoundIconButton(
                icon: Icons.edit_outlined,
                tooltip: 'Edit subject',
                onPressed: () => showSubjectSheet(context, f, childId: s.childId, subject: s),
              ),
            ),
            body: PageBody(children: [
              Row(children: [
                IconBadge(subjectIcon(s.kind), color: subjectColor(s.kind), size: 64),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(s.name, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontSize: 30)),
                    Text([f.nameFor(s.childId), if ((s.teacher ?? '').isNotEmpty) s.teacher!].join(' · '),
                        style: TextStyle(fontSize: 15, color: scheme.onSurfaceVariant)),
                  ]),
                ),
              ]),
              const SizedBox(height: 16),
              Row(children: [
                stat(subjectIcon(s.kind), subjectColor(s.kind),
                    last == null ? '—' : (last.score != null ? '${last.score!.round()}' : last.grade!),
                    'Last test', unit: last?.score != null ? '%' : null),
                const SizedBox(width: 10),
                stat(Icons.school_outlined, FamliqColors.teal, '${soon.length}', soon.length == 1 ? 'Exam soon' : 'Exams soon'),
                const SizedBox(width: 10),
                stat(Icons.assignment_outlined, FamliqColors.warning, '${open.length}', 'Homework'),
              ]),
              const GroupHeading('Coming up'),
              if (soon.isEmpty && open.isEmpty)
                const SoftCard(padding: EdgeInsets.all(18), child: Text('Nothing coming up.', style: TextStyle(fontSize: 15)))
              else
                listCard([
                  for (final e in soon)
                    _ComingRow(
                      icon: subjectIcon(s.kind),
                      color: subjectColor(s.kind),
                      title: 'Exam — ${e.topic.toLowerCase()}',
                      subtitle: examWhen(e),
                      pill: examCountdown(e.examOn, today),
                      urgent: e.examOn.difference(today).inDays <= 3,
                      onTap: () => openExam(context, f, e),
                    ),
                  for (final h in open) HomeworkRow(family: f, homework: h),
                ]),
              GroupHeading('Past results',
                  trailing: TextButton(
                    onPressed: () => openExamEditor(context, f, childId: s.childId),
                    child: const Text('Add exam'),
                  )),
              if (results.isEmpty)
                const SoftCard(
                    padding: EdgeInsets.all(18),
                    child: Text('Results show here once you add them to an exam.', style: TextStyle(fontSize: 15)))
              else
                listCard([
                  for (final e in results)
                    _ComingRow(
                      icon: Icons.check_rounded,
                      color: FamliqColors.success,
                      title: e.topic,
                      subtitle: '${dayMon(e.examOn)} · ${e.resultText}',
                      onTap: () => openExam(context, f, e),
                    ),
                ]),
            ]),
          );
        },
      );
}

class _ComingRow extends StatelessWidget {
  const _ComingRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.pill,
    this.urgent = false,
  });
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final String? pill;
  final bool urgent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(children: [
          IconBadge(icon, color: color, size: 44),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
            ]),
          ),
          if (pill != null) StatusPill(pill!, color: urgent ? FamliqColors.danger : FamliqColors.muted)
          else Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
        ]),
      ),
    );
  }
}

/// Add or edit a subject: name, kind (icon), teacher.
Future<void> showSubjectSheet(BuildContext context, FamilyController f, {required String childId, SchoolSubject? subject}) async {
  final name = TextEditingController(text: subject?.name ?? '');
  final teacher = TextEditingController(text: subject?.teacher ?? '');
  var kind = subject?.kind ?? SubjectKind.other;
  final result = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) {
      var busy = false;
      String? error;
      return StatefulBuilder(builder: (sheet, setState) {
        final scheme = Theme.of(sheet).colorScheme;
        Future<void> save() async {
          if (name.text.trim().isEmpty) {
            setState(() => error = 'Enter the subject');
            return;
          }
          final navigator = Navigator.of(sheet);
          final ok = await guarded(sheet, setBusy: (b) => setState(() => busy = b), () => f.saveSubject(
                SchoolSubject(id: subject?.id ?? '', childId: childId, name: name.text, kind: kind, teacher: teacher.text),
                isNew: subject == null,
              ));
          if (ok) navigator.pop('saved');
        }

        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(sheet).viewInsets.bottom),
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(subject == null ? 'Add a subject' : 'Edit subject', style: Theme.of(sheet).textTheme.titleLarge),
                const SizedBox(height: 14),
                TextField(
                  controller: name,
                  enabled: !busy,
                  maxLength: 40,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(labelText: 'Subject', errorText: error, counterText: ''),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: teacher,
                  enabled: !busy,
                  maxLength: 60,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Teacher (optional)', hintText: 'e.g. Ms. Lina', counterText: ''),
                ),
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final k in SubjectKind.values)
                    ChoiceChip(
                      avatar: Icon(subjectIcon(k), size: 18, color: kind == k ? scheme.primary : subjectColor(k)),
                      label: Text(k.label),
                      selected: kind == k,
                      showCheckmark: false,
                      onSelected: busy ? null : (_) => setState(() => kind = k),
                    ),
                ]),
                const SizedBox(height: 18),
                BusyButton(label: 'Save', busy: busy, onPressed: save),
                if (subject != null)
                  TextButton(
                    onPressed: busy ? null : () => Navigator.of(sheet).pop('delete'),
                    style: TextButton.styleFrom(foregroundColor: FamliqColors.danger),
                    child: const Text('Remove subject'),
                  ),
              ]),
            ),
          ),
        );
      });
    },
  );
  name.dispose();
  teacher.dispose();
  if (result == 'delete' && subject != null && context.mounted) {
    final yes = await confirmRemove(context, 'Remove ${subject.name}?',
        'Its homework and exams stay, without a subject. This can’t be undone.');
    if (!yes || !context.mounted) return;
    final navigator = Navigator.of(context);
    final ok = await guarded(context, setBusy: (_) {}, () => f.deleteSubject(subject));
    if (ok) navigator.maybePop();
  }
}
