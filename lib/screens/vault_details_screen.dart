import 'package:flutter/material.dart';

import '../data/models.dart';
import '../state/family_controller.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/vault_widgets.dart';
import 'vault_add.dart';

/// VA5 — Check details: for a new file ([picked]) or to edit an existing document ([doc]).
class VaultDetailsScreen extends StatefulWidget {
  const VaultDetailsScreen({super.key, required this.family, this.picked, this.doc, this.folder});
  final FamilyController family;
  final PickedFile? picked;
  final VaultDoc? doc;
  final VaultFolder? folder;

  @override
  State<VaultDetailsScreen> createState() => _VaultDetailsScreenState();
}

class _VaultDetailsScreenState extends State<VaultDetailsScreen> {
  FamilyController get f => widget.family;
  late final _title = TextEditingController(text: widget.doc?.title ?? '');
  late final _number = TextEditingController(text: widget.doc?.docNumber ?? '');
  late final _notes = TextEditingController(text: widget.doc?.notes ?? '');
  late VaultFolder _folder = widget.doc?.folder ?? widget.folder ?? VaultFolder.ids;
  late String? _belongsTo = widget.doc == null ? f.userId : widget.doc!.belongsTo;
  late DateTime? _expires = widget.doc?.expiresOn;
  late bool _remind = widget.doc?.remind ?? true;
  late bool _private = widget.doc?.private ?? false;
  bool _busy = false;
  String? _error;

  bool get _isNew => widget.doc == null;

  /// Only the person who added a document can change who sees it.
  bool get _canChangeVisibility => _isNew || widget.doc!.createdBy == f.userId;

  @override
  void dispose() {
    _title.dispose();
    _number.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickExpiry() async {
    final today = f.familyToday();
    final initial = _expires ?? today.add(const Duration(days: 365));
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(initial.year, initial.month, initial.day),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
      helpText: 'Expiry date',
    );
    if (picked != null && mounted) setState(() => _expires = DateTime.utc(picked.year, picked.month, picked.day));
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'Give the document a name');
      return;
    }
    setState(() => _error = null);
    final navigator = Navigator.of(context);
    final picked = widget.picked;
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b), () async {
      if (_isNew) {
        if (picked == null) throw StateError('No file');
        await f.addDocument(
          title: title,
          folder: _folder,
          belongsTo: _belongsTo,
          expiresOn: _expires,
          docNumber: _number.text,
          notes: _notes.text,
          private: _private,
          remind: _remind,
          bytes: picked.bytes,
          fileName: picked.name,
          mime: picked.mime,
        );
      } else {
        await f.updateDocument(
          widget.doc!,
          title: title,
          folder: _folder,
          belongsTo: _belongsTo,
          expiresOn: _expires,
          docNumber: _number.text,
          notes: _notes.text,
          private: _private,
          remind: _remind,
        );
      }
    });
    if (ok) navigator.pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final members = f.data?.members ?? const <Member>[];
    final picked = widget.picked;
    return Scaffold(
      appBar: SubPageBar(
        title: _isNew ? 'Check details' : 'Edit details',
        close: true,
        action: _busy
            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.2))
            : TextButton(onPressed: _save, child: const Text('Save')),
      ),
      body: PageBody(children: [
        if (picked != null) ...[
          SoftCard(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: picked.isImage
                    ? Image.memory(picked.bytes, width: 72, height: 72, fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const IconBadge(Icons.image_outlined, size: 72))
                    : const IconBadge(Icons.picture_as_pdf_outlined, color: FamliqColors.danger, size: 72),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(picked.isImage ? 'Photo' : 'PDF',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  Text('${(picked.bytes.length / 1024 / 1024).toStringAsFixed(1)} MB',
                      style: TextStyle(color: scheme.onSurfaceVariant)),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 18),
        ],
        _label(context, 'Name'),
        TextField(
          controller: _title,
          autofocus: _isNew,
          enabled: !_busy,
          maxLength: 120,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(hintText: 'e.g. Passport — Maya', errorText: _error, counterText: ''),
        ),
        const SizedBox(height: 12),
        _label(context, 'Belongs to'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (var i = 0; i < members.length; i++)
            ChoiceChip(
              avatar: Icon(Icons.person_rounded, size: 18, color: FamliqColors.people[i % FamliqColors.people.length]),
              label: Text(members[i].userId == f.userId ? 'Me' : f.nameFor(members[i].userId)),
              selected: _belongsTo == members[i].userId,
              showCheckmark: false,
              selectedColor: scheme.secondaryContainer,
              onSelected: _busy ? null : (_) => setState(() => _belongsTo = members[i].userId),
            ),
          ChoiceChip(
            avatar: const Icon(Icons.home_outlined, size: 18),
            label: const Text('Whole family'),
            selected: _belongsTo == null,
            showCheckmark: false,
            selectedColor: scheme.secondaryContainer,
            onSelected: _busy ? null : (_) => setState(() => _belongsTo = null),
          ),
        ]),
        const SizedBox(height: 16),
        _label(context, 'Folder'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final folder in VaultFolder.values)
            ChoiceChip(
              avatar: Icon(folderIcon(folder), size: 18, color: folderColor(folder)),
              label: Text(folder.label),
              selected: _folder == folder,
              showCheckmark: false,
              selectedColor: scheme.secondaryContainer,
              onSelected: _busy ? null : (_) => setState(() => _folder = folder),
            ),
        ]),
        const SizedBox(height: 18),
        MenuGroup(children: [
          MenuRow(
            icon: Icons.event_outlined,
            color: FamliqColors.danger,
            title: 'Expires',
            value: _expires == null ? 'No expiry' : shortDate(_expires!),
            onTap: _busy ? null : _pickExpiry,
          ),
          if (_expires != null)
            MenuRow(
              icon: Icons.notifications_none_rounded,
              color: FamliqColors.warning,
              title: 'Remind before expiry',
              subtitle: 'In Renewals and on the family calendar',
              trailing: Switch(value: _remind, onChanged: _busy ? null : (v) => setState(() => _remind = v)),
            ),
          if (_expires != null)
            MenuRow(
              icon: Icons.event_busy_outlined,
              color: FamliqColors.muted,
              title: 'Remove expiry date',
              onTap: _busy ? null : () => setState(() => _expires = null),
            ),
          MenuRow(
            icon: Icons.lock_outline_rounded,
            color: FamliqColors.muted,
            title: 'Only me can see',
            subtitle: _canChangeVisibility
                ? 'Hidden from everyone else, organizer included'
                : 'Only the person who added it can change this',
            trailing: Switch(
              value: _private,
              onChanged: _busy || !_canChangeVisibility ? null : (v) => setState(() => _private = v),
            ),
          ),
        ]),
        const SizedBox(height: 18),
        _label(context, 'Document number (optional)'),
        TextField(
          controller: _number,
          enabled: !_busy,
          maxLength: 64,
          decoration: const InputDecoration(
            hintText: 'e.g. passport or ID number',
            helperText: 'Shown hidden; tap the eye to reveal it.',
            counterText: '',
          ),
        ),
        const SizedBox(height: 14),
        _label(context, 'Notes'),
        TextField(
          controller: _notes,
          enabled: !_busy,
          maxLength: 1000,
          minLines: 2,
          maxLines: 5,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'e.g. renew at the ICP centre', counterText: ''),
        ),
        const SizedBox(height: 22),
        BusyButton(label: _isNew ? 'Save to Vault' : 'Save changes', busy: _busy, onPressed: _save),
      ]),
    );
  }

  Widget _label(BuildContext context, String text) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
        child: Text(text, style: TextStyle(fontSize: 15, color: Theme.of(context).colorScheme.onSurfaceVariant)),
      );
}
