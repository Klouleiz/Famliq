import 'package:flutter/material.dart';

import '../../data/school.dart';
import '../../state/family_controller.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../members_screen.dart';
import 'exam_screens.dart';
import 'grades_screens.dart';
import 'homework_screens.dart';
import 'notes_screens.dart';
import 'school_widgets.dart';
import 'timetable_screens.dart';

/// "+" on School: homework, an exam, something from school, or the timetable.
Future<void> startAddSchool(BuildContext context, FamilyController f, {String? childId}) async {
  if (f.kids.isEmpty) {
    showMessage(context, 'Add your children in Family members first.');
    return;
  }
  final choice = await showModalBottomSheet<String>(
    context: context,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Add to School', style: Theme.of(sheet).textTheme.titleLarge),
          const SizedBox(height: 14),
          MenuGroup(children: [
            MenuRow(
              icon: Icons.assignment_outlined,
              color: FamliqColors.warning,
              title: 'Homework',
              subtitle: 'What to do and when it’s due',
              onTap: () => Navigator.of(sheet).pop('homework'),
            ),
            MenuRow(
              icon: Icons.bar_chart_rounded,
              title: 'An exam',
              subtitle: 'Get a prep plan',
              onTap: () => Navigator.of(sheet).pop('exam'),
            ),
            MenuRow(
              icon: Icons.mark_email_unread_outlined,
              color: FamliqColors.danger,
              title: 'Something from school',
              subtitle: 'Permission slip, meeting, report, notice',
              onTap: () => Navigator.of(sheet).pop('note'),
            ),
            MenuRow(
              icon: Icons.calendar_view_week_outlined,
              color: FamliqColors.info,
              title: 'The timetable',
              subtitle: 'Classes for each day',
              onTap: () => Navigator.of(sheet).pop('timetable'),
            ),
          ]),
        ]),
      ),
    ),
  );
  if (!context.mounted || choice == null) return;
  final child = childId ?? f.kids.first.id;
  switch (choice) {
    case 'homework':
      final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => HomeworkEditor(family: f, childId: child),
      ));
      if (saved == true && context.mounted) showMessage(context, 'Homework added.');
    case 'exam':
      await openExamEditor(context, f, childId: child);
    case 'note':
      await openNoteEditor(context, f);
    case 'timetable':
      await Navigator.of(context).push(MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => TimetableEditor(family: f, childId: child),
      ));
  }
}

/// SC1 — School for one child: next exam, homework this week, subjects, and a nudge. SC9 when empty.
class SchoolScreen extends StatefulWidget {
  const SchoolScreen({super.key, required this.family, this.childId});
  final FamilyController family;
  final String? childId;

  @override
  State<SchoolScreen> createState() => _SchoolScreenState();
}

class _SchoolScreenState extends State<SchoolScreen> {
  late String? _child = widget.childId;
  FamilyController get f => widget.family;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: f,
        builder: (context, _) {
          final kids = f.kids;
          if (kids.isEmpty) return _noKids(context);
          final child = kids.any((k) => k.id == _child) ? _child! : kids.first.id;
          if (!f.hasSchool && f.subjectsOf(child).isEmpty) return _empty(context, child);
          final scheme = Theme.of(context).colorScheme;
          final today = f.familyToday();
          final now = f.familyNow();
          final homework = homeworkThisWeek(f.allHomework, child, today);
          final openCount = homework.where((h) => !h.done).length;
          final exams = f.examsOf(child).where((e) => !e.hasResult && !e.examOn.isBefore(today)).toList();
          final next = exams.firstOrNull;
          final subjects = f.subjectsOf(child);
          final notes = f.allSchoolNotes.where((n) => n.needsAction && (n.childId == null || n.childId == child)).length;
          final note = schoolNote(
            childName: f.nameFor(child),
            homework: f.allHomework.where((h) => h.childId == child).toList(),
            exams: f.examsOf(child),
            childItems: f.itemsForChild(child, today, today.add(const Duration(days: 1))),
            subjectName: f.subjectName,
            now: now,
          );
          return Scaffold(
            appBar: SubPageBar(
              title: 'School',
              action: RoundIconButton(
                icon: Icons.calendar_view_week_outlined,
                tooltip: 'Timetable',
                onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => TimetableScreen(family: f, childId: child),
                )),
              ),
            ),
            floatingActionButton: FloatingActionButton(
              tooltip: 'Add',
              shape: const CircleBorder(),
              onPressed: () => startAddSchool(context, f, childId: child),
              child: const Icon(Icons.add_rounded, size: 30),
            ),
            body: RefreshIndicator(
              onRefresh: f.load,
              child: PageBody(padding: const EdgeInsets.fromLTRB(22, 8, 22, 110), children: [
                ChildChips(family: f, selected: child, onChanged: (id) => setState(() => _child = id)),
                const SizedBox(height: 14),
                if (next != null)
                  SoftCard(
                    onTap: () => openExam(context, f, next),
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                    child: Column(children: [
                      Row(children: [
                        IconBadge(subjectLook(f, next.subjectId).$1, color: subjectLook(f, next.subjectId).$2, size: 50),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(
                              switch (examCountdown(next.examOn, today)) {
                                'Today' => 'Exam today',
                                'Tomorrow' => 'Exam tomorrow',
                                final c => 'Exam in $c',
                              },
                              style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant),
                            ),
                            Text(
                              '${f.subjectName(next.subjectId).isEmpty ? next.topic : f.subjectName(next.subjectId)} · '
                              '${const ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'][next.examOn.weekday - 1]}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                            ),
                          ]),
                        ),
                        if (next.prep.isNotEmpty) StatusPill('Prep ${next.prepDone}/${next.prep.length}', color: FamliqColors.accent),
                      ]),
                      if (next.prep.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: next.ready,
                            minHeight: 7,
                            color: FamliqColors.accent,
                            backgroundColor: FamliqColors.accent.withValues(alpha: 0.12),
                          ),
                        ),
                      ],
                    ]),
                  ),
                GroupHeading('Homework',
                    trailing: TextButton(
                      onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => HomeworkListScreen(family: f, childId: child),
                      )),
                      child: Text(openCount == 0 ? 'All' : '$openCount this week'),
                    )),
                if (homework.isEmpty)
                  SoftCard(
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      fullscreenDialog: true,
                      builder: (_) => HomeworkEditor(family: f, childId: child),
                    )),
                    padding: const EdgeInsets.all(18),
                    child: const Text('No homework this week. Tap to add some.', style: TextStyle(fontSize: 15)),
                  )
                else
                  listCard([for (final h in homework) HomeworkRow(family: f, homework: h)]),
                GroupHeading('Subjects',
                    trailing: TextButton(
                      onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => GradesScreen(family: f, childId: child),
                      )),
                      child: const Text('Grades'),
                    )),
                SizedBox(
                  height: 92,
                  child: ListView(scrollDirection: Axis.horizontal, children: [
                    for (final s in subjects)
                      _SubjectBubble(
                        icon: subjectIcon(s.kind),
                        color: subjectColor(s.kind),
                        label: s.name,
                        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                          builder: (_) => SubjectScreen(family: f, subjectId: s.id),
                        )),
                      ),
                    _SubjectBubble(
                      icon: Icons.add_rounded,
                      color: FamliqColors.muted,
                      label: 'Add',
                      onTap: () => showSubjectSheet(context, f, childId: child),
                    ),
                  ]),
                ),
                const SizedBox(height: 8),
                MenuGroup(children: [
                  MenuRow(
                    icon: Icons.event_note_outlined,
                    title: 'Exams',
                    subtitle: exams.isEmpty ? 'None coming up' : '${exams.length} coming up',
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => ExamsScreen(family: f, childId: child),
                    )),
                  ),
                  MenuRow(
                    icon: Icons.mark_email_unread_outlined,
                    color: FamliqColors.danger,
                    title: 'From school',
                    subtitle: notes == 0 ? 'Slips, meetings, reports' : '$notes ${notes == 1 ? 'needs' : 'need'} an answer',
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => SchoolNotesScreen(family: f),
                    )),
                  ),
                  MenuRow(
                    icon: Icons.calendar_view_week_outlined,
                    color: FamliqColors.info,
                    title: 'Timetable',
                    subtitle: f.timetableOf(child) == null ? 'Not added yet' : 'Classes for each day',
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => TimetableScreen(family: f, childId: child),
                    )),
                  ),
                ]),
                if (note != null) ...[const SizedBox(height: 12), SchoolInsight(note)],
              ]),
            ),
          );
        },
      );

  Widget _noKids(BuildContext context) => Scaffold(
        appBar: const SubPageBar(title: 'School'),
        body: PageBody(children: [
          const SizedBox(height: 50),
          const Center(child: IconBadge(Icons.school_outlined, color: FamliqColors.teal, size: 110)),
          const SizedBox(height: 22),
          Text('Add your children first', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text('School keeps homework, exams and notes for each child.',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 16, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          const SizedBox(height: 22),
          FilledButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => MembersScreen(family: f))),
            child: const Text('Add a child'),
          ),
        ]),
      );

  // ── SC9 ──
  Widget _empty(BuildContext context, String child) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: const SubPageBar(title: 'School'),
      body: PageBody(children: [
        const SizedBox(height: 40),
        const Center(child: IconBadge(Icons.school_outlined, color: FamliqColors.teal, size: 110)),
        const SizedBox(height: 22),
        Text('Stay on top of school', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 10),
        Text(
          'Homework, exams and school notes for each child — with prep plans that fit your calendar.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 16, height: 1.45, color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
            fullscreenDialog: true,
            builder: (_) => HomeworkEditor(family: f, childId: child),
          )),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Add homework'),
        ),
        const SizedBox(height: 40),
        MenuGroup(children: [
          MenuRow(
            icon: Icons.calendar_view_week_outlined,
            color: FamliqColors.info,
            title: 'Add the timetable',
            subtitle: 'Type in each day’s classes',
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
              fullscreenDialog: true,
              builder: (_) => TimetableEditor(family: f, childId: child),
            )),
          ),
          MenuRow(
            icon: Icons.bar_chart_rounded,
            title: 'Add an exam',
            subtitle: 'Get a prep plan',
            onTap: () => openExamEditor(context, f, childId: child),
          ),
          MenuRow(
            icon: Icons.mark_email_unread_outlined,
            color: FamliqColors.danger,
            title: 'Something from school',
            subtitle: 'Permission slip, meeting, report',
            onTap: () => openNoteEditor(context, f),
          ),
        ]),
      ]),
    );
  }
}

class _SubjectBubble extends StatelessWidget {
  const _SubjectBubble({required this.icon, required this.color, required this.label, required this.onTap});
  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: SizedBox(
          width: 74,
          child: Column(children: [
            IconBadge(icon, color: color, size: 54),
            const SizedBox(height: 6),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
          ]),
        ),
      );
}

/// Home — School at a glance: what needs doing next.
class SchoolHomeCard extends StatelessWidget {
  const SchoolHomeCard({super.key, required this.family, required this.onTap});
  final FamilyController family;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final alerts = family.schoolAlerts();
    final today = family.familyToday();
    final exams = family.allExams.where((e) => !e.hasResult && !e.examOn.isBefore(today)).toList()
      ..sort((a, b) => a.examOn.compareTo(b.examOn));
    final open = family.allHomework.where((h) => !h.done && !h.dueOn.isAfter(today.add(const Duration(days: 7)))).length;
    final subtitle = alerts.isNotEmpty
        ? alerts.first.title
        : exams.isNotEmpty
            ? '${family.nameFor(exams.first.childId)}: ${family.subjectName(exams.first.subjectId).isEmpty ? exams.first.topic : '${family.subjectName(exams.first.subjectId)} exam'} in ${examCountdown(exams.first.examOn, today).toLowerCase()}'
            : open == 0
                ? 'Nothing due this week'
                : '$open homework this week';
    return SoftCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Row(children: [
        IconBadge(Icons.school_outlined, color: alerts.any((a) => a.urgent) ? FamliqColors.danger : FamliqColors.teal, size: 48),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('School', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14, color: alerts.any((a) => a.urgent) ? FamliqColors.danger : scheme.onSurfaceVariant)),
          ]),
        ),
        if (alerts.isNotEmpty)
          StatusPill('${alerts.length}', color: FamliqColors.danger)
        else
          Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
      ]),
    );
  }
}
