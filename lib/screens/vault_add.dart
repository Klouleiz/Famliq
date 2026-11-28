import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../data/models.dart';
import '../state/family_controller.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'vault_details_screen.dart';

const vaultMaxBytes = 20 * 1024 * 1024;

class PickedFile {
  const PickedFile({required this.bytes, required this.name, required this.mime});
  final Uint8List bytes;
  final String name;
  final String mime;
  bool get isImage => mime.startsWith('image/');
}

/// VA4 — Add to Vault: take a photo, choose one, or upload a PDF; then VA5 to check the details.
Future<void> startAddDocument(BuildContext context, FamilyController family, {VaultFolder? folder}) async {
  final source = await showModalBottomSheet<String>(
    context: context,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Add to Vault', style: Theme.of(sheet).textTheme.titleLarge),
          const SizedBox(height: 14),
          MenuGroup(children: [
            MenuRow(
              icon: Icons.photo_camera_outlined,
              title: 'Take a photo',
              subtitle: 'Lay the document flat in good light',
              onTap: () => Navigator.of(sheet).pop('camera'),
            ),
            MenuRow(
              icon: Icons.image_outlined,
              color: FamliqColors.success,
              title: 'Choose a photo',
              subtitle: 'From your gallery',
              onTap: () => Navigator.of(sheet).pop('gallery'),
            ),
            MenuRow(
              icon: Icons.description_outlined,
              color: FamliqColors.info,
              title: 'Upload a file',
              subtitle: 'PDF or image, up to 20 MB',
              onTap: () => Navigator.of(sheet).pop('file'),
            ),
            const MenuRow(
              icon: Icons.mail_outline_rounded,
              color: FamliqColors.warning,
              title: 'Forward an email',
              subtitle: 'Send attachments to your Vault',
              trailing: SoonPill(),
            ),
          ]),
        ]),
      ),
    ),
  );
  if (source == null || !context.mounted) return;
  PickedFile? picked;
  try {
    picked = await _pick(source);
  } catch (_) {
    if (context.mounted) showMessage(context, 'Couldn’t open ${source == 'file' ? 'your files' : 'the camera or gallery'}.');
    return;
  }
  if (picked == null || !context.mounted) return;
  if (picked.bytes.length > vaultMaxBytes) {
    showMessage(context, 'That file is over 20 MB. Choose a smaller one.');
    return;
  }
  final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => VaultDetailsScreen(family: family, picked: picked, folder: folder),
  ));
  if (saved == true && context.mounted) showMessage(context, 'Saved to the Vault.');
}

/// A photo (camera or gallery) or a PDF, e.g. a receipt. Null when cancelled; a message when it can't be used.
Future<PickedFile?> pickPhotoOrPdf(BuildContext context, {String title = 'Add a receipt'}) async {
  final source = await showModalBottomSheet<String>(
    context: context,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(title, style: Theme.of(sheet).textTheme.titleLarge),
          const SizedBox(height: 14),
          MenuGroup(children: [
            MenuRow(icon: Icons.photo_camera_outlined, title: 'Take a photo',
                onTap: () => Navigator.of(sheet).pop('camera')),
            MenuRow(icon: Icons.image_outlined, color: FamliqColors.success, title: 'Choose a photo',
                onTap: () => Navigator.of(sheet).pop('gallery')),
            MenuRow(icon: Icons.description_outlined, color: FamliqColors.info, title: 'Upload a PDF',
                subtitle: 'Up to 20 MB', onTap: () => Navigator.of(sheet).pop('file')),
          ]),
        ]),
      ),
    ),
  );
  if (source == null || !context.mounted) return null;
  PickedFile? picked;
  try {
    picked = await _pick(source);
  } catch (_) {
    if (context.mounted) showMessage(context, 'Couldn’t open ${source == 'file' ? 'your files' : 'the camera or gallery'}.');
    return null;
  }
  if (picked != null && picked.bytes.length > vaultMaxBytes) {
    if (context.mounted) showMessage(context, 'That file is over 20 MB. Choose a smaller one.');
    return null;
  }
  return picked;
}

Future<PickedFile?> _pick(String source) async {
  if (source == 'file') {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png', 'webp', 'heic', 'heif'],
      withData: true,
    );
    final file = result == null || result.files.isEmpty ? null : result.files.first;
    final bytes = file?.bytes;
    if (file == null || bytes == null) return null;
    final mime = vaultMime(file.name);
    if (mime == null) return null;
    return PickedFile(bytes: bytes, name: file.name, mime: mime);
  }
  final image = await ImagePicker().pickImage(
    source: source == 'camera' ? ImageSource.camera : ImageSource.gallery,
    imageQuality: 85,
    maxWidth: 2600,
    maxHeight: 2600,
  );
  if (image == null) return null;
  final bytes = await image.readAsBytes();
  final mime = image.mimeType ?? vaultMime(image.name) ?? 'image/jpeg';
  return PickedFile(bytes: bytes, name: image.name, mime: mime);
}
