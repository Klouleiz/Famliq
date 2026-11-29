import 'package:flutter/material.dart';

import '../../data/school.dart';
import '../../state/family_controller.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/people.dart';
import 'exam_screens.dart';
import 'homework_screens.dart';
import 'notes_screens.dart';

IconData subjectIcon(SubjectKind k) => switch (k) {
      SubjectKind.math => Icons.bar_chart_rounded,
      SubjectKind.science => Icons.auto_awesome_outlined,
      SubjectKind.english => Icons.menu_book_outlined,
      SubjectKind.arabic => Icons.translate_rounded,
      SubjectKind.art => Icons.palette_outlined,
      SubjectKind.music => Icons.music_note_outlined,
      SubjectKind.sport => Icons.sports_soccer_outlined,
      SubjectKind.social => Icons.public_rounded,
      SubjectKind.religion => Icons.auto_stories_outlined,
      SubjectKind.language => Icons.record_voice_over_outlined,
      SubjectKind.computing => Icons.computer_outlined,
      SubjectKind.other => Icons.school_outlined,
    };

Color subjectColor(SubjectKind k) => switch (k) {
      SubjectKind.math => FamliqColors.accent,
      SubjectKind.science => FamliqColors.success,
      SubjectKind.english => FamliqColors.info,
      SubjectKind.arabic => FamliqColors.warning,
      SubjectKind.art => FamliqColors.danger,
      SubjectKind.music => FamliqColors.danger,
      SubjectKind.sport => FamliqColors.success,
      SubjectKind.social => FamliqColors.teal,
      SubjectKind.religion => FamliqColors.teal,
      SubjectKind.language => FamliqColors.info,
      SubjectKind.computing => FamliqColors.accent,
      SubjectKind.other => FamliqColors.teal,
    };

/// Icon and color for a subject id (or the plain school icon when there's none).
(IconData, Color) subjectLook(FamilyController f, String? subjectId) {
  final s = f.subject(subjectId);
  return s == null ? (Icons.school_outlined, FamliqColors.teal) : (subjectIcon(s.kind), subjectColor(s.kind));
}

Color scoreColor(double? score) => switch (gradeColorKey(score)) {
      'high' => FamliqColors.success,
      'mid' => FamliqColors.accent,
      'low' => FamliqColors.warning,
      _ => FamliqColors.danger,
    };

/// Child picker chips (SC1, SC3, SC4, SC6, SC7, SC10).
class ChildChips extends StatelessWidget {
  const ChildChips({super.key, required this.family, required this.selected, required this.onChanged, this.allowAll = false});
  final FamilyController family;

  /// Null means "All children" (only with [allowAll]).
  final String? selected;
  final ValueChanged<String?>? onChanged;
  final bool allowAll;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget chip(String? id, String label) {
      final on = selected == id;
      return ChoiceChip(
        avatar: id == null
            ? Icon(Icons.groups_2_outlined, size: 18, color: on ? scheme.primary : scheme.onSurfaceVariant)
            : Icon(Icons.face_rounded, size: 18, color: personColor(family, id)),
        label: Text(label),
        selected: on,
        showCheckmark: false,
        selectedColor: scheme.secondaryContainer,
        side: BorderSide(color: on ? scheme.primary : scheme.outlineVariant),
        onSelected: onChanged == null ? null : (_) => onChanged!(id),
      );
    }

    return Wrap(spacing: 8, runSpacing: 8, children: [
      if (allowAll) chip(null, 'All children'),
      for (final k in family.kids) chip(k.id, k.name),
    ]);
  }
}

/// Choosing a subject: the child's subjects, then the usual ones not added yet (added on save).
class SubjectChoice {
  const SubjectChoice({this.id, this.kind, this.name});
  final String? id;
  final SubjectKind? kind;
  final String? name;
  bool get isNone => id == null && kind == null;

  /// The subject id, adding the subject first when it's one of the usual ones.
  Future<String?> resolve(FamilyController f, String childId) async {
    if (id != null) return id;
    if (kind == null) return null;
    return f.ensureSubject(childId, kind: kind!, name: name);
  }
}

class SubjectChips extends StatelessWidget {
  const SubjectChips({super.key, required this.family, required this.childId, required this.value, required this.onChanged});
  final FamilyController family;
  final String? childId;
  final SubjectChoice value;
  final ValueChanged<SubjectChoice>? onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final mine = childId == null ? const <SchoolSubject>[] : family.subjectsOf(childId!);
    final names = {for (final s in mine) s.name.toLowerCase()};
    final extra = [for (final k in defaultSubjectKinds) if (!names.contains(k.label.toLowerCase())) k];
    Widget chip(String label, SubjectKind kind, bool on, SubjectChoice choice) => ChoiceChip(
          avatar: Icon(subjectIcon(kind), size: 18, color: on ? scheme.primary : subjectColor(kind)),
          label: Text(label),
          selected: on,
          showCheckmark: false,
          selectedColor: scheme.secondaryContainer,
          side: BorderSide(color: on ? scheme.primary : scheme.outlineVariant),
          onSelected: onChanged == null ? null : (_) => onChanged!(on ? const SubjectChoice() : choice),
        );
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final s in mine) chip(s.name, s.kind, value.id == s.id, SubjectChoice(id: s.id)),
      for (final k in extra) chip(k.label, k, value.id == null && value.kind == k && value.name == null, SubjectChoice(kind: k)),
      if (value.id == null && value.name != null)
        chip(value.name!, value.kind ?? SubjectKind.other, true, value),
      ActionChip(
        avatar: Icon(Icons.add_rounded, size: 18, color: scheme.onSurfaceVariant),
        label: const Text('Other'),
        side: BorderSide(color: scheme.outlineVariant),
        onPressed: onChanged == null
            ? null
            : () async {
                final name = await askText(context, title: 'Subject', hint: 'e.g. French, Music, PE');
                if (name != null && name.trim().isNotEmpty) {
                  onChanged!(SubjectChoice(kind: _kindFor(name), name: name.trim()));
                }
              },
      ),
    ]);
  }
}

SubjectKind _kindFor(String name) {
  final n = name.toLowerCase();
  for (final k in SubjectKind.values) {
    if (k != SubjectKind.other && k.label.toLowerCase() == n) return k;
  }
  if (n.contains('music')) return SubjectKind.music;
  if (n.contains('pe') || n.contains('sport') || n.contains('swim')) return SubjectKind.sport;
  if (n.contains('islam') || n.contains('quran') || n.contains('relig')) return SubjectKind.religion;
  if (n.contains('french') || n.contains('spanish') || n.contains('urdu') || n.contains('hindi')) return SubjectKind.language;
  if (n.contains('comput') || n.contains('ict') || n.contains('coding')) return SubjectKind.computing;
  if (n.contains('social') || n.contains('history') || n.contains('geog') || n.contains('moral')) return SubjectKind.social;
  return SubjectKind.other;
}

/// A one-line text prompt.
Future<String?> askText(BuildContext context, {required String title, String? hint, String initial = ''}) async {
  final controller = TextEditingController(text: initial);
  final result = await showDialog<String>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        maxLength: 40,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(hintText: hint, counterText: ''),
        onSubmitted: (v) => Navigator.of(dialog).pop(v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(dialog).pop(), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.of(dialog).pop(controller.text), child: const Text('OK')),
      ],
    ),
  );
  controller.dispose();
  return result;
}

/// SC1 / SC11 — a piece of homework.
class HomeworkRow extends StatelessWidget {
  const HomeworkRow({super.key, required this.family, required this.homework, this.showChild = false});
  final FamilyController family;
  final Homework homework;
  final bool showChild;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final h = homework;
    final (icon, color) = subjectLook(family, h.subjectId);
    final today = family.familyToday();
    final due = homeworkDue(h, today);
    final soon = !h.done && h.dueOn.difference(today).inDays <= 1;
    final sub = [
      if (family.subjectName(h.subjectId).isNotEmpty) family.subjectName(h.subjectId),
      if (showChild) family.nameFor(h.childId),
    ].join(' · ');
    return InkWell(
      onTap: () => openHomework(context, family, h),
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(children: [
          IconBadge(icon, color: color, size: 44),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(h.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: h.done ? scheme.onSurfaceVariant : null,
                  )),
              if (sub.isNotEmpty)
                Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
            ]),
          ),
          const SizedBox(width: 8),
          if (h.done)
            const IconBadge(Icons.check_rounded, color: FamliqColors.success, size: 32)
          else
            StatusPill(due, color: soon ? FamliqColors.danger : FamliqColors.muted),
        ]),
      ),
    );
  }
}

/// SC4 — an exam with its countdown and prep progress.
class ExamCard extends StatelessWidget {
  const ExamCard({super.key, required this.family, required this.exam});
  final FamilyController family;
  final Exam exam;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final e = exam;
    final (icon, color) = subjectLook(family, e.subjectId);
    final today = family.familyToday();
    final days = e.examOn.difference(today).inDays;
    final subject = family.subjectName(e.subjectId);
    return SoftCard(
      onTap: () => openExam(context, family, e),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Column(children: [
        Row(children: [
          IconBadge(icon, color: color, size: 48),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(subject.isEmpty ? e.topic : '$subject — ${e.topic.toLowerCase()}',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              Text(examWhen(e), maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
            ]),
          ),
          const SizedBox(width: 8),
          if (e.hasResult)
            Text(e.resultText!, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: scoreColor(e.score)))
          else
            StatusPill(examCountdown(e.examOn, today), color: days <= 3 ? FamliqColors.danger : FamliqColors.muted),
        ]),
        if (!e.hasResult && e.prep.isNotEmpty) ...[
          const SizedBox(height: 12),
          Row(children: [
            Text('Prep', style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
            const Spacer(),
            Text('${e.prepDone} of ${e.prep.length}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          ]),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: e.ready,
              minHeight: 7,
              color: color,
              backgroundColor: color.withValues(alpha: 0.12),
            ),
          ),
        ],
      ]),
    );
  }
}

/// "Thu 26 Nov · 8:00 AM"
String examWhen(Exam e) =>
    '${weekdayName(e.examOn.weekday)} ${e.examOn.day} ${_mon(e.examOn)}${e.examTime == null ? '' : ' · ${clock12(e.examTime!)}'}';

String _mon(DateTime d) => const ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][d.month - 1];
String dayDate(DateTime d) => '${weekdayName(d.weekday)} ${d.day} ${_mon(d)}';
String dayMon(DateTime d) => '${d.day} ${_mon(d)}';

/// A soft "Famliq says" card.
class SchoolInsight extends StatelessWidget {
  const SchoolInsight(this.text, {super.key, this.action});
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => SoftCard(
        color: FamliqColors.accentSoft.withValues(alpha: Theme.of(context).brightness == Brightness.dark ? 0.12 : 1),
        padding: const EdgeInsets.all(16),
        child: Row(children: [
          const FamliqMark(size: 34),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 15, height: 1.35))),
          if (action != null) ...[const SizedBox(width: 8), action!],
        ]),
      );
}

IconData noteIcon(NoteKind k) => switch (k) {
      NoteKind.permission => Icons.description_outlined,
      NoteKind.meeting => Icons.groups_outlined,
      NoteKind.report => Icons.bar_chart_rounded,
      NoteKind.notice => Icons.sticky_note_2_outlined,
    };

Color noteColor(NoteKind k) => switch (k) {
      NoteKind.permission => FamliqColors.danger,
      NoteKind.meeting => FamliqColors.accent,
      NoteKind.report => FamliqColors.success,
      NoteKind.notice => FamliqColors.warning,
    };

void openHomework(BuildContext context, FamilyController f, Homework h) => Navigator.of(context)
    .push(MaterialPageRoute<void>(builder: (_) => HomeworkScreen(family: f, homeworkId: h.id)));

void openExam(BuildContext context, FamilyController f, Exam e) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ExamScreen(family: f, examId: e.id)));

void openSchoolNote(BuildContext context, FamilyController f, SchoolNote n) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SchoolNoteScreen(family: f, noteId: n.id)));

/// Opens what a School alert points at.
void openSchoolTarget(BuildContext context, FamilyController f, Object target) {
  if (target is Homework) {
    openHomework(context, f, target);
  } else if (target is Exam) {
    openExam(context, f, target);
  } else if (target is SchoolNote) {
    openSchoolNote(context, f, target);
  }
}
