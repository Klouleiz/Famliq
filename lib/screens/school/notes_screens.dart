import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/school.dart';
import '../../state/family_controller.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../vault_add.dart';
import '../vault_document_screen.dart';
import 'homework_screens.dart';
import 'school_widgets.dart';

/// SC8 — From school: permission slips, meetings, reports and notices.
class SchoolNotesScreen extends StatefulWidget {
  const SchoolNotesScreen({super.key, required this.family});
  final FamilyController family;

  @override
  State<SchoolNotesScreen> createState() => _SchoolNotesScreenState();
}

class _SchoolNotesScreenState extends State<SchoolNotesScreen> {
  int _filter = 0;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.family,
        builder: (context, _) {
          final f = widget.family;
          final scheme = Theme.of(context).colorScheme;
          final all = [...f.allSchoolNotes]..sort((a, b) {
              if (a.needsAction != b.needsAction) return a.needsAction ? -1 : 1;
              return (b.createdAt ?? DateTime(2000)).compareTo(a.createdAt ?? DateTime(2000));
            });
          final notes = switch (_filter) {
            1 => all.where((n) => n.needsAction).toList(),
            2 => all.where((n) => n.eventOn != null).toList(),
            3 => all.where((n) => n.kind == NoteKind.report).toList(),
            _ => all,
          };
          final onCalendar = all.where((n) => n.eventId != null).take(2).map((n) => n.title).toList();
          const labels = ['All', 'Needs action', 'Events', 'Reports'];
          return Scaffold(
            appBar: SubPageBar(
              title: 'From school',
              action: RoundIconButton(
                icon: Icons.add_rounded,
                tooltip: 'Add from school',
                onPressed: () => openNoteEditor(context, f),
              ),
            ),
            body: PageBody(children: [
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (var i = 0; i < labels.length; i++)
                  ChoiceChip(
                    label: Text(labels[i]),
                    selected: _filter == i,
                    showCheckmark: false,
                    selectedColor: scheme.secondaryContainer,
                    side: BorderSide(color: _filter == i ? scheme.primary : scheme.outlineVariant),
                    onSelected: (_) => setState(() => _filter = i),
                  ),
              ]),
              const SizedBox(height: 14),
              if (notes.isEmpty)
                SoftCard(
                  onTap: () => openNoteEditor(context, f),
                  padding: const EdgeInsets.all(18),
                  child: Text(
                    all.isEmpty
                        ? 'Add permission slips, meetings, report cards and notices the school sends home.'
                        : 'Nothing here.',
                    style: const TextStyle(fontSize: 15),
                  ),
                )
              else
                listCard([for (final n in notes) NoteRow(family: f, note: n)]),
              if (onCalendar.isNotEmpty && _filter == 0) ...[
                const SizedBox(height: 12),
                SchoolInsight(onCalendar.length == 1
                    ? '${onCalendar.first} is on the family calendar.'
                    : '${onCalendar[0]} and ${onCalendar[1]} are on the family calendar.'),
              ],
            ]),
          );
        },
      );
}

class NoteRow extends StatelessWidget {
  const NoteRow({super.key, required this.family, required this.note});
  final FamilyController family;
  final SchoolNote note;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final n = note;
    final who = n.childId == null ? 'All children' : family.nameFor(n.childId!);
    final by = n.actionBy;
    final sub = switch (n.kind) {
      NoteKind.permission => [if (by != null && n.response == null) 'Sign by ${weekdayName(by.weekday)}', who].join(' · '),
      NoteKind.meeting => [if (n.eventOn != null) noteWhen(n), who].join(' · '),
      NoteKind.report => [who, if (n.vaultDocId != null) 'File'].join(' · '),
      NoteKind.notice => [if ((n.details ?? '').isNotEmpty) n.details!.split('\n').first else who].join(),
    };
    final (String? pill, Color pillColor) = switch (n.response) {
      'signed' => ('Signed', FamliqColors.success),
      'going' => ('Going', FamliqColors.success),
      'not_going' => ('Can’t go', FamliqColors.muted),
      _ => n.kind == NoteKind.permission
          ? ('Sign', FamliqColors.danger)
          : n.kind == NoteKind.meeting
              ? ('RSVP', FamliqColors.accent)
              : (null, FamliqColors.muted),
    };
    return InkWell(
      onTap: () => openSchoolNote(context, family, n),
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(children: [
          IconBadge(noteIcon(n.kind), color: noteColor(n.kind), size: 44),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(n.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
            ]),
          ),
          const SizedBox(width: 8),
          if (pill != null) StatusPill(pill, color: pillColor) else Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
        ]),
      ),
    );
  }
}

/// "Thu 3 Dec · 9 AM – 1 PM"
String noteWhen(SchoolNote n) {
  final on = n.eventOn;
  if (on == null) return '';
  final start = n.eventStart, end = n.eventEnd;
  final time = start == null ? '' : ' · ${_short(start)}${end == null ? '' : ' – ${_short(end)}'}';
  return '${dayDate(on)}$time';
}

String _short(String hhmm) => clock12(hhmm).replaceAll(':00 ', ' ');

Future<void> openNoteEditor(BuildContext context, FamilyController f, {SchoolNote? note}) async {
  final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => SchoolNoteEditor(family: f, note: note),
  ));
  if (saved == true && context.mounted) showMessage(context, note == null ? 'Added.' : 'Saved.');
}

/// SC12 and friends — one note from school: sign a permission slip, answer a meeting, open a report.
class SchoolNoteScreen extends StatefulWidget {
  const SchoolNoteScreen({super.key, required this.family, required this.noteId});
  final FamilyController family;
  final String noteId;

  @override
  State<SchoolNoteScreen> createState() => _SchoolNoteScreenState();
}

class _SchoolNoteScreenState extends State<SchoolNoteScreen> {
  final _strokes = <List<Offset>>[];
  bool _calendar = true;
  bool _busy = false;
  FamilyController get f => widget.family;

  Future<void> _sign(SchoolNote n) async {
    if (_strokes.every((s) => s.length < 2)) {
      showMessage(context, 'Sign in the box first.');
      return;
    }
    final signer = f.nameFor(f.userId);
    Uint8List? png;
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b), () async {
      png = await renderSignedSlip(
        note: n,
        child: n.childId == null ? 'All children' : f.nameFor(n.childId!),
        when: noteWhen(n),
        strokes: _strokes,
        signer: signer,
        signedOn: f.familyToday(),
      );
      final docId = await f.addSchoolFile(
        title: '${n.title} — signed',
        bytes: png!,
        fileName: 'signed-${n.title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-')}.png',
        mime: 'image/png',
      );
      if (_calendar && n.eventOn != null && n.eventId == null) {
        await f.saveSchoolNote(n, addToCalendar: true);
      }
      await f.respondToNote(n, 'signed', signedDocId: docId);
    });
    if (!ok || !mounted || png == null) return;
    showMessage(context, 'Signed. Saved in Vault › School.');
    await SharePlus.instance.share(ShareParams(
      files: [XFile.fromData(png!, mimeType: 'image/png', name: 'signed-permission.png')],
      fileNameOverrides: const ['signed-permission.png'],
      text: '${n.title} — signed by $signer',
      subject: '${n.title} — signed',
    ));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: f,
        builder: (context, _) {
          final n = f.schoolNote(widget.noteId);
          if (n == null) {
            return const Scaffold(appBar: SubPageBar(title: 'From school'), body: Center(child: Text('This was removed.')));
          }
          final scheme = Theme.of(context).colorScheme;
          final doc = n.vaultDocId == null ? null : f.document(n.vaultDocId!);
          final signed = n.signedDocId == null ? null : f.document(n.signedDocId!);
          final who = n.childId == null ? 'All children' : f.nameFor(n.childId!);
          final by = n.respondedBy == null ? null : f.labelFor(n.respondedBy!);
          return Scaffold(
            appBar: SubPageBar(
              title: n.kind == NoteKind.permission && n.title.toLowerCase().contains('trip') ? 'Trip permission' : noteKindLabel(n.kind),
              action: RoundIconButton(icon: Icons.edit_outlined, tooltip: 'Edit', onPressed: () => openNoteEditor(context, f, note: n)),
            ),
            body: PageBody(children: [
              SoftCard(
                padding: const EdgeInsets.all(18),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    IconBadge(noteIcon(n.kind), color: noteColor(n.kind), size: 48),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(n.title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                        Text([who, if (n.eventOn != null) noteWhen(n)].join(' · '),
                            style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
                      ]),
                    ),
                  ]),
                  if ((n.details ?? '').isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(n.details!, style: TextStyle(fontSize: 15, height: 1.45, color: scheme.onSurfaceVariant)),
                  ],
                ]),
              ),
              if (doc != null) ...[
                const SizedBox(height: 12),
                MenuGroup(children: [
                  MenuRow(
                    icon: Icons.description_outlined,
                    color: FamliqColors.danger,
                    title: doc.title,
                    subtitle: 'Saved in Vault › School',
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => VaultDocumentScreen(family: f, docId: doc.id),
                    )),
                  ),
                ]),
              ],
              const SizedBox(height: 16),
              if (n.kind == NoteKind.permission && n.response == null) ...[
                fieldLabel(context, 'Your signature'),
                SignaturePad(strokes: _strokes, enabled: !_busy, onChanged: () => setState(() {})),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: _busy || _strokes.isEmpty ? null : () => setState(_strokes.clear),
                    child: const Text('Clear'),
                  ),
                ),
                if (n.eventOn != null && n.eventId == null)
                  MenuGroup(children: [
                    MenuRow(
                      icon: Icons.event_available_outlined,
                      color: FamliqColors.info,
                      title: 'Add trip to calendar',
                      trailing: Switch(value: _calendar, onChanged: _busy ? null : (v) => setState(() => _calendar = v)),
                    ),
                  ]),
                const SizedBox(height: 22),
                BusyButton(label: 'Sign and send', busy: _busy, onPressed: () => _sign(n)),
                const SizedBox(height: 6),
                Text('Saves the signed slip in the Vault, then lets you send it to the school.',
                    textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
              ] else if (n.kind == NoteKind.permission) ...[
                MenuGroup(children: [
                  MenuRow(
                    icon: Icons.check_circle_outline_rounded,
                    color: FamliqColors.success,
                    title: 'Signed${by == null ? '' : ' by ${by == 'You' ? 'you' : by}'}',
                    subtitle: n.respondedAt == null ? null : dayMon(n.respondedAt!.toLocal()),
                  ),
                  if (signed != null)
                    MenuRow(
                      icon: Icons.image_outlined,
                      color: FamliqColors.info,
                      title: 'Signed slip',
                      subtitle: 'Open or send it again',
                      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => VaultDocumentScreen(family: f, docId: signed.id),
                      )),
                    ),
                ]),
              ] else if (n.kind == NoteKind.meeting) ...[
                Row(children: [
                  Expanded(
                    child: n.response == 'going'
                        ? FilledButton.icon(onPressed: null, icon: const Icon(Icons.check_rounded), label: const Text('Going'))
                        : OutlinedButton(
                            onPressed: _busy ? null : () => _respond(n, 'going'),
                            child: const Text('Going'),
                          ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: n.response == 'not_going'
                        ? FilledButton.tonal(onPressed: null, child: const Text('Can’t go'))
                        : OutlinedButton(
                            onPressed: _busy ? null : () => _respond(n, 'not_going'),
                            child: const Text('Can’t go'),
                          ),
                  ),
                ]),
                if (n.response != null) ...[
                  const SizedBox(height: 8),
                  Text('Answered${by == null ? '' : ' by ${by == 'You' ? 'you' : by}'}. Let the school know too.',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
                ],
              ],
              if (n.eventId != null) ...[
                const SizedBox(height: 12),
                const SchoolInsight('It’s on the family calendar.'),
              ],
            ]),
          );
        },
      );

  Future<void> _respond(SchoolNote n, String answer) async {
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b), () async {
      if (answer == 'going' && n.eventOn != null && n.eventId == null) {
        await f.saveSchoolNote(n, addToCalendar: true);
      }
      await f.respondToNote(n, answer);
    });
    if (ok && mounted) showMessage(context, answer == 'going' ? 'Added to the family calendar.' : 'Noted.');
  }
}

/// Draw a signature with a finger.
class SignaturePad extends StatelessWidget {
  const SignaturePad({super.key, required this.strokes, required this.onChanged, this.enabled = true});
  final List<List<Offset>> strokes;
  final VoidCallback onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      height: 190,
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: scheme.outline.withValues(alpha: 0.6), width: 1.4),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: GestureDetector(
          onPanStart: enabled
              ? (d) {
                  strokes.add([d.localPosition]);
                  onChanged();
                }
              : null,
          onPanUpdate: enabled
              ? (d) {
                  if (strokes.isEmpty) strokes.add([]);
                  strokes.last.add(d.localPosition);
                  onChanged();
                }
              : null,
          child: CustomPaint(
            painter: _SignaturePainter(strokes, scheme.onSurface),
            child: strokes.isEmpty
                ? Center(child: Text('Sign here', style: TextStyle(color: scheme.onSurfaceVariant)))
                : const SizedBox.expand(),
          ),
        ),
      ),
    );
  }
}

class _SignaturePainter extends CustomPainter {
  _SignaturePainter(this.strokes, this.color);
  final List<List<Offset>> strokes;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) => paintStrokes(canvas, strokes, color, 3);

  @override
  bool shouldRepaint(covariant _SignaturePainter old) => true;
}

void paintStrokes(Canvas canvas, List<List<Offset>> strokes, Color color, double width) {
  final paint = Paint()
    ..color = color
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..style = PaintingStyle.stroke;
  for (final s in strokes) {
    if (s.length < 2) continue;
    final path = Path()..moveTo(s.first.dx, s.first.dy);
    for (final p in s.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(path, paint);
  }
}

/// The signed permission slip as a PNG: what was agreed, for whom, the signature, who signed and when.
Future<Uint8List> renderSignedSlip({
  required SchoolNote note,
  required String child,
  required String when,
  required List<List<Offset>> strokes,
  required String signer,
  required DateTime signedOn,
}) async {
  const w = 1200.0, h = 1500.0;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, w, h));
  canvas.drawRect(const Rect.fromLTWH(0, 0, w, h), Paint()..color = Colors.white);
  var y = 90.0;
  void text(String t, double size, {FontWeight weight = FontWeight.w400, Color color = const Color(0xFF1B1B2F), double gap = 24}) {
    final tp = TextPainter(
      text: TextSpan(text: t, style: TextStyle(fontSize: size, fontWeight: weight, color: color, height: 1.35)),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: w - 180);
    tp.paint(canvas, Offset(90, y));
    y += tp.height + gap;
  }

  text('Permission slip', 30, color: const Color(0xFF6B6B80), gap: 10);
  text(note.title, 52, weight: FontWeight.w700);
  text([child, if (when.isNotEmpty) when].join(' · '), 30, color: const Color(0xFF4A4A60), gap: 40);
  if ((note.details ?? '').isNotEmpty) text(note.details!, 32, gap: 50);
  text('I give permission for $child to take part.', 32, weight: FontWeight.w600, gap: 60);

  // Signature, scaled into a box.
  const box = Rect.fromLTWH(90, 0, w - 180, 380);
  final boxTop = y;
  canvas.drawRRect(RRect.fromRectAndRadius(box.shift(Offset(0, boxTop)), const Radius.circular(24)),
      Paint()
        ..color = const Color(0xFFDADAE6)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3);
  final points = [for (final s in strokes) ...s];
  if (points.isNotEmpty) {
    var minX = points.first.dx, maxX = minX, minY = points.first.dy, maxY = minY;
    for (final p in points) {
      if (p.dx < minX) minX = p.dx;
      if (p.dx > maxX) maxX = p.dx;
      if (p.dy < minY) minY = p.dy;
      if (p.dy > maxY) maxY = p.dy;
    }
    final sw = (maxX - minX).clamp(1, double.infinity), sh = (maxY - minY).clamp(1, double.infinity);
    final scale = [(box.width - 120) / sw, (box.height - 120) / sh].reduce((a, b) => a < b ? a : b);
    final dx = box.left + (box.width - sw * scale) / 2, dy = boxTop + (box.height - sh * scale) / 2;
    final scaled = [
      for (final s in strokes) [for (final p in s) Offset(dx + (p.dx - minX) * scale, dy + (p.dy - minY) * scale)],
    ];
    paintStrokes(canvas, scaled, const Color(0xFF1B1B2F), 6);
  }
  y = boxTop + box.height + 40;
  text('Signed by $signer · ${dayMon(signedOn)} ${signedOn.year}', 30, color: const Color(0xFF4A4A60), gap: 10);
  text('Sent with Famliq', 24, color: const Color(0xFF9A9AB0));

  final image = await recorder.endRecording().toImage(w.toInt(), h.toInt());
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  return bytes!.buffer.asUint8List();
}

/// Add or edit a note from school.
class SchoolNoteEditor extends StatefulWidget {
  const SchoolNoteEditor({super.key, required this.family, this.note});
  final FamilyController family;
  final SchoolNote? note;

  @override
  State<SchoolNoteEditor> createState() => _SchoolNoteEditorState();
}

class _SchoolNoteEditorState extends State<SchoolNoteEditor> {
  FamilyController get f => widget.family;
  SchoolNote? get n => widget.note;

  late NoteKind _kind = n?.kind ?? NoteKind.permission;
  late String? _child = n == null ? (f.kids.length == 1 ? f.kids.first.id : null) : n!.childId;
  late final _title = TextEditingController(text: n?.title ?? '');
  late final _details = TextEditingController(text: n?.details ?? '');
  late DateTime? _on = n?.eventOn;
  late String? _start = n?.eventStart;
  late String? _end = n?.eventEnd;
  late DateTime? _by = n?.actionBy;
  late bool _calendar = n == null || n!.eventId != null;
  PickedFile? _file;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _details.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'Give it a title');
      return;
    }
    final start = _start, end = _end;
    if (start != null && end != null && end.compareTo(start) <= 0) {
      setState(() => _error = 'It must end after it starts');
      return;
    }
    setState(() => _error = null);
    final navigator = Navigator.of(context);
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b), () async {
      var docId = n?.vaultDocId;
      final file = _file;
      if (file != null) {
        docId = await f.addSchoolFile(
          title: title,
          bytes: file.bytes,
          fileName: file.name,
          mime: file.mime,
        );
      }
      await f.saveSchoolNote(
        SchoolNote(
          id: n?.id ?? '',
          childId: _child,
          kind: _kind,
          title: title,
          details: _details.text,
          eventOn: _on,
          eventStart: _on == null ? null : _start,
          eventEnd: _on == null || _start == null ? null : _end,
          actionBy: _kind == NoteKind.permission || _kind == NoteKind.meeting ? _by : null,
          vaultDocId: docId,
          eventId: n?.eventId,
        ),
        isNew: n == null,
        addToCalendar: _calendar && _on != null,
      );
    });
    if (ok) navigator.pop(true);
  }

  Future<void> _delete() async {
    final note = n;
    if (note == null) return;
    final yes = await confirmRemove(context, 'Remove “${note.title}”?', 'It’s removed for everyone. Files stay in the Vault.');
    if (!yes || !mounted) return;
    final navigator = Navigator.of(context);
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b), () => f.deleteSchoolNote(note));
    if (ok) {
      navigator.pop();
      navigator.pop();
    }
  }

  Future<DateTime?> _date(DateTime? initial) async {
    final today = f.familyToday();
    final base = initial ?? today;
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(base.year, base.month, base.day),
      firstDate: DateTime(today.year - 1),
      lastDate: DateTime(today.year + 2),
    );
    return picked == null ? null : DateTime.utc(picked.year, picked.month, picked.day);
  }

  Future<String?> _time(String? initial) async {
    final p = (initial ?? '09:00').split(':');
    final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: int.parse(p[0]), minute: int.parse(p[1])));
    return t == null ? null : '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: SubPageBar(
        title: n == null ? 'From school' : 'Edit',
        close: true,
        action: _busy
            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.2))
            : TextButton(onPressed: _save, child: const Text('Save')),
      ),
      body: PageBody(children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final k in NoteKind.values)
            ChoiceChip(
              avatar: Icon(noteIcon(k), size: 18, color: _kind == k ? scheme.primary : noteColor(k)),
              label: Text(noteKindLabel(k)),
              selected: _kind == k,
              showCheckmark: false,
              selectedColor: scheme.secondaryContainer,
              side: BorderSide(color: _kind == k ? scheme.primary : scheme.outlineVariant),
              onSelected: _busy ? null : (_) => setState(() => _kind = k),
            ),
        ]),
        const SizedBox(height: 14),
        ChildChips(family: f, selected: _child, allowAll: true, onChanged: _busy ? null : (id) => setState(() => _child = id)),
        const SizedBox(height: 14),
        fieldLabel(context, 'Title'),
        TextField(
          controller: _title,
          enabled: !_busy,
          maxLength: 120,
          autofocus: n == null,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            hintText: switch (_kind) {
              NoteKind.permission => 'e.g. Sharjah Aquarium trip',
              NoteKind.meeting => 'e.g. Parent–teacher meeting',
              NoteKind.report => 'e.g. Term 1 report card',
              NoteKind.notice => 'e.g. Uniform day changed',
            },
            errorText: _error,
            counterText: '',
          ),
        ),
        const SizedBox(height: 12),
        fieldLabel(context, 'Details'),
        TextField(
          controller: _details,
          enabled: !_busy,
          maxLength: 2000,
          minLines: 2,
          maxLines: 6,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'What the school said', counterText: ''),
        ),
        const SizedBox(height: 12),
        MenuGroup(children: [
          MenuRow(
            icon: Icons.calendar_today_outlined,
            color: FamliqColors.info,
            title: 'Date',
            value: _on == null ? 'None' : dayDate(_on!),
            onTap: _busy
                ? null
                : () async {
                    final d = await _date(_on);
                    if (d != null && mounted) setState(() => _on = d);
                  },
          ),
          if (_on != null) ...[
            MenuRow(
              icon: Icons.schedule_rounded,
              color: FamliqColors.warning,
              title: 'Starts',
              value: _start == null ? 'All day' : clock12(_start!),
              onTap: _busy
                  ? null
                  : () async {
                      final t = await _time(_start);
                      if (t != null && mounted) setState(() => _start = t);
                    },
            ),
            if (_start != null)
              MenuRow(
                icon: Icons.schedule_outlined,
                color: FamliqColors.warning,
                title: 'Ends',
                value: _end == null ? 'Not set' : clock12(_end!),
                onTap: _busy
                    ? null
                    : () async {
                        final t = await _time(_end ?? _start);
                        if (t != null && mounted) setState(() => _end = t);
                      },
              ),
            MenuRow(
              icon: Icons.event_available_outlined,
              color: FamliqColors.success,
              title: 'Add to calendar',
              trailing: Switch(value: _calendar, onChanged: _busy ? null : (v) => setState(() => _calendar = v)),
            ),
            MenuRow(
              icon: Icons.close_rounded,
              color: FamliqColors.muted,
              title: 'Remove the date',
              onTap: _busy
                  ? null
                  : () => setState(() {
                        _on = null;
                        _start = null;
                        _end = null;
                      }),
            ),
          ],
          if (_kind == NoteKind.permission || _kind == NoteKind.meeting)
            MenuRow(
              icon: Icons.flag_outlined,
              color: FamliqColors.danger,
              title: _kind == NoteKind.permission ? 'Sign by' : 'Reply by',
              value: _by == null ? 'None' : dayDate(_by!),
              onTap: _busy
                  ? null
                  : () async {
                      final d = await _date(_by);
                      if (d != null && mounted) setState(() => _by = d);
                    },
            ),
          MenuRow(
            icon: _file == null ? Icons.attach_file_rounded : Icons.check_circle_outline_rounded,
            color: _file == null ? FamliqColors.muted : FamliqColors.success,
            title: 'Attach a file',
            subtitle: _file?.name ?? (n?.vaultDocId != null ? 'Attached · tap to replace' : 'Photo or PDF · saved in Vault › School'),
            onTap: _busy
                ? null
                : () async {
                    final picked = await pickPhotoOrPdf(context, title: 'Attach from school');
                    if (picked != null && mounted) setState(() => _file = picked);
                  },
          ),
        ]),
        const SizedBox(height: 22),
        BusyButton(label: n == null ? 'Save' : 'Save changes', busy: _busy, onPressed: _save),
        if (n != null) ...[
          const SizedBox(height: 8),
          TextButton(
            onPressed: _busy ? null : _delete,
            style: TextButton.styleFrom(foregroundColor: FamliqColors.danger),
            child: const Text('Remove'),
          ),
        ],
      ]),
    );
  }
}
