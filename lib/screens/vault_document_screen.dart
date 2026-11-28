import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../data/famliq_api.dart';
import '../data/models.dart';
import '../state/family_controller.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/vault_widgets.dart';
import 'vault_details_screen.dart';

/// '784-1234-5678901-1' → '784-••••-•••••••-1' (first three and last character stay visible).
String maskNumber(String number) {
  final chars = number.split('');
  final idx = [for (var i = 0; i < chars.length; i++) if (RegExp(r'[A-Za-z0-9]').hasMatch(chars[i])) i];
  if (idx.length <= 4) return number.replaceAll(RegExp(r'[A-Za-z0-9]'), '•');
  final keep = {...idx.take(3), idx.last};
  return [for (var i = 0; i < chars.length; i++) idx.contains(i) && !keep.contains(i) ? '•' : chars[i]].join();
}

/// VA3 — Document.
class VaultDocumentScreen extends StatefulWidget {
  const VaultDocumentScreen({super.key, required this.family, required this.docId});
  final FamilyController family;
  final String docId;

  @override
  State<VaultDocumentScreen> createState() => _VaultDocumentScreenState();
}

class _VaultDocumentScreenState extends State<VaultDocumentScreen> {
  FamilyController get f => widget.family;
  bool _reveal = false;
  bool _busy = false;
  Future<Uint8List>? _file;
  String? _filePath;

  Future<Uint8List>? _fileFor(VaultDoc d) {
    if (d.storagePath == null) return null;
    if (_filePath != d.storagePath) {
      _filePath = d.storagePath;
      _file = f.fileBytes(d);
    }
    return _file;
  }

  Future<void> _share(VaultDoc d) async {
    final name = d.originalName ?? (d.isPdf ? '${d.title}.pdf' : '${d.title}.jpg');
    await guarded(context, setBusy: (b) => setState(() => _busy = b), () async {
      final bytes = await f.fileBytes(d);
      await SharePlus.instance.share(ShareParams(
        files: [XFile.fromData(bytes, mimeType: d.mimeType, name: name)],
        fileNameOverrides: [name],
        subject: d.title,
      ));
    });
  }

  Future<void> _menu(VaultDoc d) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
          child: MenuGroup(children: [
            MenuRow(icon: Icons.edit_outlined, title: 'Edit details', onTap: () => Navigator.of(sheet).pop('edit')),
            MenuRow(
              icon: Icons.delete_outline_rounded,
              color: FamliqColors.danger,
              title: 'Delete document',
              titleColor: FamliqColors.danger,
              onTap: () => Navigator.of(sheet).pop('delete'),
            ),
          ]),
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'edit') {
      await Navigator.of(context).push<bool>(MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => VaultDetailsScreen(family: f, doc: d),
      ));
      return;
    }
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text('Delete “${d.title}”?'),
        content: const Text('The document and its file are removed from the Vault for everyone. This can’t be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialog).pop(false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: FamliqColors.danger, foregroundColor: Colors.white),
            onPressed: () => Navigator.of(dialog).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    final navigator = Navigator.of(context);
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b), () => f.deleteDocument(d));
    if (ok) navigator.pop();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: f,
        builder: (context, _) {
          final d = f.document(widget.docId);
          if (d == null) {
            return const Scaffold(
              appBar: SubPageBar(title: 'Document'),
              body: Center(child: Text('This document is no longer in the Vault.')),
            );
          }
          final scheme = Theme.of(context).colorScheme;
          final left = d.daysLeft(f.familyToday());
          final badge = expiryBadge(left);
          final who = d.private ? 'Only you' : 'Everyone in ${f.family.name}';
          return Scaffold(
            appBar: SubPageBar(
              title: d.title,
              action: f.canEditDoc(d)
                  ? RoundIconButton(icon: Icons.more_horiz_rounded, tooltip: 'More', onPressed: _busy ? null : () => _menu(d))
                  : null,
            ),
            body: PageBody(children: [
              _preview(context, d),
              const SizedBox(height: 16),
              MenuGroup(children: [
                if (d.docNumber != null && d.docNumber!.isNotEmpty)
                  MenuRow(
                    icon: Icons.badge_outlined,
                    color: FamliqColors.muted,
                    title: 'Number',
                    subtitle: _reveal ? d.docNumber! : maskNumber(d.docNumber!),
                    trailing: IconButton(
                      tooltip: _reveal ? 'Hide number' : 'Show number',
                      icon: Icon(_reveal ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                      onPressed: () => setState(() => _reveal = !_reveal),
                    ),
                  ),
                MenuRow(
                  icon: Icons.event_outlined,
                  color: FamliqColors.danger,
                  title: 'Expires',
                  subtitle: d.expiresOn == null
                      ? 'No expiry date'
                      : '${shortDate(d.expiresOn!)}${left != null && left >= 0 ? ' · in $left ${left == 1 ? 'day' : 'days'}' : ' · expired'}',
                  trailing: badge == null ? null : StatusPill(badge.$1, color: badge.$2),
                ),
                if (d.expiresOn != null)
                  MenuRow(
                    icon: Icons.notifications_none_rounded,
                    color: FamliqColors.warning,
                    title: 'Renewal reminder',
                    subtitle: d.remind ? 'In Renewals and on the family calendar' : 'Off',
                  ),
                MenuRow(
                  icon: Icons.person_outline_rounded,
                  title: 'Belongs to',
                  subtitle: d.belongsTo == null ? 'Whole family' : f.labelFor(d.belongsTo!),
                ),
                MenuRow(
                  icon: d.private ? Icons.lock_outline_rounded : Icons.group_outlined,
                  color: FamliqColors.success,
                  title: 'Who can see',
                  subtitle: who,
                ),
                if (d.createdBy != null)
                  MenuRow(
                    icon: Icons.upload_file_outlined,
                    color: FamliqColors.muted,
                    title: 'Added by ${f.labelFor(d.createdBy!) == 'You' ? 'you' : f.labelFor(d.createdBy!)}',
                    subtitle: d.createdAt == null ? null : shortDate(d.createdAt!.toLocal()),
                  ),
              ]),
              if (d.notes != null && d.notes!.isNotEmpty) ...[
                const SizedBox(height: 16),
                SoftCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Notes', style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
                    const SizedBox(height: 6),
                    Text(d.notes!, style: const TextStyle(fontSize: 16, height: 1.45)),
                  ]),
                ),
              ],
              const SizedBox(height: 24),
              Row(children: [
                if (d.storagePath != null) ...[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : () => _share(d),
                      icon: const Icon(Icons.ios_share_rounded, size: 20),
                      label: const Text('Share or save'),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(child: FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Done'))),
              ]),
              const SizedBox(height: 10),
              Text('Sharing sends a copy outside Famliq.',
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
            ]),
          );
        },
      );

  Widget _preview(BuildContext context, VaultDoc d) {
    final scheme = Theme.of(context).colorScheme;
    final file = _fileFor(d);
    Widget body;
    if (file == null) {
      body = _placeholder(context, Icons.insert_drive_file_outlined, 'No file attached');
    } else if (d.isPdf) {
      body = _placeholder(context, Icons.picture_as_pdf_outlined,
          '${d.originalName ?? 'PDF'}${d.sizeBytes == null ? '' : ' · ${(d.sizeBytes! / 1024 / 1024).toStringAsFixed(1)} MB'}');
    } else {
      body = FutureBuilder<Uint8List>(
        future: file,
        builder: (context, snap) {
          if (snap.hasError) return _placeholder(context, Icons.broken_image_outlined, friendlyError(snap.error!));
          if (!snap.hasData) return const SizedBox(height: 180, child: Center(child: CircularProgressIndicator()));
          return GestureDetector(
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => _ImageViewer(title: d.title, bytes: snap.data!),
            )),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image.memory(snap.data!, height: 200, width: double.infinity, fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => _placeholder(context, Icons.broken_image_outlined, 'Can’t show this photo')),
            ),
          );
        },
      );
    }
    return SoftCard(
      color: scheme.secondaryContainer,
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(d.folder.label.toUpperCase(),
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: 0.8, color: scheme.primary)),
          ),
          Icon(d.private ? Icons.lock_outline_rounded : Icons.verified_user_outlined, size: 20, color: scheme.primary),
        ]),
        const SizedBox(height: 12),
        body,
        if (d.isImage) ...[
          const SizedBox(height: 10),
          Text('Tap to see it full size', style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
        ],
      ]),
    );
  }

  Widget _placeholder(BuildContext context, IconData icon, String text) => SizedBox(
        height: 120,
        child: Row(children: [
          IconBadge(icon, color: FamliqColors.danger, size: 64),
          const SizedBox(width: 14),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 15))),
        ]),
      );
}

/// VA12 — full-size photo with pinch to zoom.
class _ImageViewer extends StatelessWidget {
  const _ImageViewer({required this.title, required this.bytes});
  final String title;
  final Uint8List bytes;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: Text(title, style: const TextStyle(color: Colors.white)),
        ),
        body: InteractiveViewer(
          maxScale: 6,
          child: Center(child: Image.memory(bytes, fit: BoxFit.contain)),
        ),
      );
}
