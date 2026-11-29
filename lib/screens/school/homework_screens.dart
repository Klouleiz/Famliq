import 'package:flutter/material.dart';

import '../../data/school.dart';
import '../../state/family_controller.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../vault_add.dart';
import '../vault_document_screen.dart';
import 'school_widgets.dart';

/// SC2 — one piece of homework: what to do, the page, steps, done.
class HomeworkScreen extends StatelessWidget {
  const HomeworkScreen({super.key, required this.family, required this.homeworkId});
  final FamilyController family;
  final String homeworkId;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: family,
        builder: (context, _) {
          final f = family;
          final h = f.homework(homeworkId);
          if (h == null) {
            return const Scaffold(appBar: SubPageBar(title: 'Homework'), body: Center(child: Text('This homework was removed.')));
          }
          final scheme = Theme.of(context).colorScheme;
          final today = f.familyToday();
          final (icon, color) = subjectLook(f, h.subjectId);
          final subject = f.subject(h.subjectId);
          final doc = h.vaultDocId == null ? null : f.document(h.vaultDocId!);
          final due = homeworkDue(h, today);
          final soon = !h.done && h.dueOn.difference(today).inDays <= 1;
          return Scaffold(
            appBar: SubPageBar(
              title: '',
              action: RoundIconButton(
                icon: Icons.edit_outlined,
                tooltip: 'Edit',
                onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  fullscreenDialog: true,
                  builder: (_) => HomeworkEditor(family: f, homework: h),
                )),
              ),
            ),
            body: PageBody(children: [
              Row(children: [
                IconBadge(icon, color: color, size: 58),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text([if (subject != null) subject.name, f.nameFor(h.childId)].join(' · '),
                        style: TextStyle(color: scheme.onSurfaceVariant)),
                    Text(h.title, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontSize: 25)),
                  ]),
                ),
              ]),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                StatusPill(
                  h.done ? 'Done' : (due == 'Today' || due == 'Tomorrow' || due == 'Overdue' ? 'Due ${due.toLowerCase()}' : 'Due $due'),
                  color: h.done ? FamliqColors.success : (soon ? FamliqColors.danger : FamliqColors.muted),
                ),
                if (h.minutes != null) StatusPill('About ${h.minutes} min', color: FamliqColors.muted),
              ]),
              if ((h.details ?? '').isNotEmpty) ...[
                const SizedBox(height: 16),
                SoftCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text((subject?.teacher ?? '').isNotEmpty ? 'From ${subject!.teacher}' : 'Notes',
                        style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
                    const SizedBox(height: 4),
                    Text(h.details!, style: const TextStyle(fontSize: 16, height: 1.45)),
                  ]),
                ),
              ],
              if (doc != null) ...[
                const SizedBox(height: 12),
                MenuGroup(children: [
                  MenuRow(
                    icon: Icons.description_outlined,
                    color: FamliqColors.danger,
                    title: doc.originalName ?? doc.title,
                    subtitle: 'Saved in Vault › School',
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => VaultDocumentScreen(family: f, docId: doc.id),
                    )),
                  ),
                ]),
              ],
              if (h.steps.isNotEmpty) ...[
                const SizedBox(height: 12),
                SoftCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(children: [
                    for (var i = 0; i < h.steps.length; i++) ...[
                      if (i > 0) const Divider(indent: 60, endIndent: 18),
                      InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () {
                          final steps = [...h.steps];
                          steps[i] = steps[i].toggled();
                          guarded(context, setBusy: (_) {}, () => f.setHomeworkSteps(h, steps));
                        },
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                          child: Row(children: [
                            Icon(
                              h.steps[i].done ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                              color: h.steps[i].done ? FamliqColors.success : scheme.outline,
                              size: 28,
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Text(h.steps[i].text,
                                  style: TextStyle(
                                    fontSize: 16,
                                    decoration: h.steps[i].done ? TextDecoration.lineThrough : null,
                                    color: h.steps[i].done ? scheme.onSurfaceVariant : null,
                                  )),
                            ),
                          ]),
                        ),
                      ),
                    ],
                  ]),
                ),
              ],
              const SizedBox(height: 26),
              if (h.done)
                OutlinedButton(
                  onPressed: () => guarded(context, setBusy: (_) {}, () => f.setHomeworkDone(h, false)),
                  child: const Text('Mark not done'),
                )
              else
                FilledButton.icon(
                  onPressed: () async {
                    final ok = await guarded(context, setBusy: (_) {}, () => f.setHomeworkDone(h, true));
                    if (ok && context.mounted) showMessage(context, 'Nice — ${h.title} is done.');
                  },
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('Mark done'),
                ),
            ]),
          );
        },
      );
}

/// SC3 — add or edit homework.
class HomeworkEditor extends StatefulWidget {
  const HomeworkEditor({super.key, required this.family, this.homework, this.childId});
  final FamilyController family;
  final Homework? homework;
  final String? childId;

  @override
  State<HomeworkEditor> createState() => _HomeworkEditorState();
}

class _HomeworkEditorState extends State<HomeworkEditor> {
  FamilyController get f => widget.family;
  Homework? get h => widget.homework;

  late String? _child = h?.childId ?? widget.childId ?? (f.kids.isEmpty ? null : f.kids.first.id);
  late SubjectChoice _subject = SubjectChoice(id: h?.subjectId);
  late final _title = TextEditingController(text: h?.title ?? '');
  late final _details = TextEditingController(text: h?.details ?? '');
  late final _steps = TextEditingController(text: h == null ? '' : h!.steps.map((s) => s.text).join('\n'));
  late DateTime _due = h?.dueOn ?? f.familyToday().add(const Duration(days: 1));
  late int? _minutes = h?.minutes;
  late HomeworkRemind _remind = h?.remind ?? HomeworkRemind.dayBefore;
  PickedFile? _page;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _details.dispose();
    _steps.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    final child = _child;
    if (child == null) {
      setState(() => _error = 'Choose who it’s for');
      return;
    }
    if (title.isEmpty) {
      setState(() => _error = 'Say what to do');
      return;
    }
    setState(() => _error = null);
    final navigator = Navigator.of(context);
    final old = {for (final s in h?.steps ?? const <HomeworkStep>[]) s.text: s.done};
    final steps = [
      for (final line in _steps.text.split('\n'))
        if (line.trim().isNotEmpty) HomeworkStep(line.trim(), done: old[line.trim()] ?? false),
    ].take(20).toList();
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b), () async {
      final subjectId = await _subject.resolve(f, child);
      var docId = h?.vaultDocId;
      final page = _page;
      if (page != null) {
        docId = await f.addSchoolFile(
          title: '$title — ${f.nameFor(child)}',
          bytes: page.bytes,
          fileName: page.name,
          mime: page.mime,
        );
      }
      await f.saveHomework(
        Homework(
          id: h?.id ?? '',
          childId: child,
          subjectId: subjectId,
          title: title,
          details: _details.text,
          dueOn: _due,
          minutes: _minutes,
          steps: steps,
          remind: _remind,
          vaultDocId: docId,
          doneAt: h?.doneAt,
          doneBy: h?.doneBy,
        ),
        isNew: h == null,
      );
    });
    if (ok) navigator.pop(true);
  }

  Future<void> _delete() async {
    final hw = h;
    if (hw == null) return;
    final yes = await confirmRemove(context, 'Remove “${hw.title}”?', 'It’s removed for everyone in the family.');
    if (!yes || !mounted) return;
    final navigator = Navigator.of(context);
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b), () => f.deleteHomework(hw));
    if (ok) {
      navigator.pop();
      navigator.pop();
    }
  }

  Future<void> _pick<T>(String title, List<(T, String)> options, ValueChanged<T> set) async {
    final picked = await showModalBottomSheet<(T,)>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(title, style: Theme.of(sheet).textTheme.titleLarge),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (v, label) in options) ActionChip(label: Text(label), onPressed: () => Navigator.of(sheet).pop((v,))),
            ]),
          ]),
        ),
      ),
    );
    if (picked != null && mounted) setState(() => set(picked.$1));
  }

  @override
  Widget build(BuildContext context) {
    final today = f.familyToday();
    return Scaffold(
      appBar: SubPageBar(
        title: h == null ? 'Add homework' : 'Edit homework',
        close: true,
        action: _busy
            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.2))
            : TextButton(onPressed: _save, child: const Text('Save')),
      ),
      body: PageBody(children: [
        SoftCard(
          color: FamliqColors.accentSoft.withValues(alpha: Theme.of(context).brightness == Brightness.dark ? 0.12 : 1),
          onTap: _busy
              ? null
              : () async {
                  final picked = await pickPhotoOrPdf(context, title: 'The homework page');
                  if (picked != null && mounted) setState(() => _page = picked);
                },
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            IconBadge(_page == null ? Icons.photo_camera_outlined : Icons.check_rounded,
                color: _page == null ? FamliqColors.accent : FamliqColors.success, size: 48),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_page == null ? 'Snap the homework page' : 'Page added',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                Text(
                  _page == null
                      ? (h?.vaultDocId != null ? 'Already saved · tap to replace' : 'Saved with it in Vault › School')
                      : _page!.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 16),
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
        fieldLabel(context, 'What to do'),
        TextField(
          controller: _title,
          enabled: !_busy,
          maxLength: 120,
          autofocus: h == null,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(hintText: 'e.g. Plant life cycle poster', errorText: _error, counterText: ''),
        ),
        const SizedBox(height: 12),
        MenuGroup(children: [
          MenuRow(
            icon: Icons.calendar_today_outlined,
            color: FamliqColors.info,
            title: 'Due',
            value: dayDate(_due),
            onTap: _busy
                ? null
                : () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: DateTime(_due.year, _due.month, _due.day),
                      firstDate: DateTime(today.year - 1),
                      lastDate: DateTime(today.year + 2),
                    );
                    if (picked != null && mounted) setState(() => _due = DateTime.utc(picked.year, picked.month, picked.day));
                  },
          ),
          MenuRow(
            icon: Icons.timer_outlined,
            color: FamliqColors.teal,
            title: 'About how long',
            value: _minutes == null ? 'Not sure' : '$_minutes min',
            onTap: _busy
                ? null
                : () => _pick<int?>('About how long', [(null, 'Not sure'), for (final m in const [15, 20, 30, 45, 60, 90]) (m, '$m min')],
                    (v) => _minutes = v),
          ),
          MenuRow(
            icon: Icons.notifications_none_rounded,
            color: FamliqColors.accent,
            title: 'Reminder',
            value: homeworkRemindLabel(_remind),
            onTap: _busy
                ? null
                : () => _pick<HomeworkRemind>('Reminder', [for (final r in HomeworkRemind.values) (r, homeworkRemindLabel(r))],
                    (v) => _remind = v),
          ),
        ]),
        const SizedBox(height: 14),
        fieldLabel(context, 'Notes from the teacher'),
        TextField(
          controller: _details,
          enabled: !_busy,
          maxLength: 1000,
          minLines: 2,
          maxLines: 5,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Optional', counterText: ''),
        ),
        const SizedBox(height: 12),
        fieldLabel(context, 'Steps · one per line'),
        TextField(
          controller: _steps,
          enabled: !_busy,
          minLines: 2,
          maxLines: 8,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Questions 1–6\nQuestions 7–12\nParent checks'),
        ),
        const SizedBox(height: 22),
        BusyButton(label: h == null ? 'Save' : 'Save changes', busy: _busy, onPressed: _save),
        if (h != null) ...[
          const SizedBox(height: 8),
          TextButton(
            onPressed: _busy ? null : _delete,
            style: TextButton.styleFrom(foregroundColor: FamliqColors.danger),
            child: const Text('Remove homework'),
          ),
        ],
      ]),
    );
  }
}

/// All homework for a child (open first, then done).
class HomeworkListScreen extends StatelessWidget {
  const HomeworkListScreen({super.key, required this.family, required this.childId});
  final FamilyController family;
  final String childId;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: family,
        builder: (context, _) {
          final all = family.allHomework.where((h) => h.childId == childId).toList()
            ..sort((a, b) {
              if (a.done != b.done) return a.done ? 1 : -1;
              return a.done ? b.dueOn.compareTo(a.dueOn) : a.dueOn.compareTo(b.dueOn);
            });
          final open = all.where((h) => !h.done).toList(), done = all.where((h) => h.done).take(30).toList();
          return Scaffold(
            appBar: SubPageBar(
              title: '${family.nameFor(childId)}’s homework',
              action: RoundIconButton(
                icon: Icons.add_rounded,
                tooltip: 'Add homework',
                onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  fullscreenDialog: true,
                  builder: (_) => HomeworkEditor(family: family, childId: childId),
                )),
              ),
            ),
            body: PageBody(children: [
              if (open.isEmpty) const SoftCard(padding: EdgeInsets.all(18), child: Text('Nothing to do right now.', style: TextStyle(fontSize: 15))),
              if (open.isNotEmpty) listCard([for (final h in open) HomeworkRow(family: family, homework: h)]),
              if (done.isNotEmpty) ...[
                const GroupHeading('Done'),
                listCard([for (final h in done) HomeworkRow(family: family, homework: h)]),
              ],
            ]),
          );
        },
      );
}

Widget listCard(List<Widget> rows, {double indent = 74}) => SoftCard(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) Divider(indent: indent, endIndent: 18),
          rows[i],
        ],
      ]),
    );

Widget fieldLabel(BuildContext context, String text) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Text(text, style: TextStyle(fontSize: 15, color: Theme.of(context).colorScheme.onSurfaceVariant)),
    );

Future<bool> confirmRemove(BuildContext context, String title, String body) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialog).pop(false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: FamliqColors.danger, foregroundColor: Colors.white),
            onPressed: () => Navigator.of(dialog).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    ) ==
    true;
