import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../core/services/image_storage_service.dart';
import '../../../../shared/utils/snackbar.dart';
import '../../data/models/shot_enums.dart';

/// Opens a dialog that imports reference images into the project's image
/// library. The user first picks which shot-type category the images belong
/// to (Two Shot, Close-Up, ...), then selects one or more image files.
///
/// Imported images are offered as suggestions whenever a reference image is
/// attached to a shot of that type. Returns the number of images imported,
/// or null if the user cancelled.
Future<int?> showShotImageLibraryImportDialog(
  BuildContext context, {
  required String projectId,
  required ImageStorageService storage,
  String? initialCategory,
}) {
  return showDialog<int>(
    context: context,
    builder: (context) => _LibraryImportDialog(
      projectId: projectId,
      storage: storage,
      initialCategory: initialCategory,
    ),
  );
}

class _LibraryImportDialog extends StatefulWidget {
  final String projectId;
  final ImageStorageService storage;
  final String? initialCategory;

  const _LibraryImportDialog({
    required this.projectId,
    required this.storage,
    this.initialCategory,
  });

  @override
  State<_LibraryImportDialog> createState() => _LibraryImportDialogState();
}

class _LibraryImportDialogState extends State<_LibraryImportDialog> {
  late String _category;
  bool _importing = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialCategory;
    _category = (initial != null &&
            ShotType.values.any((t) => t.name == initial))
        ? initial
        : ShotType.wideShot.name;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.add_photo_alternate_outlined, size: 12),
          SizedBox(width: 8),
          Text('Import reference images'),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Choose which shot type these images are examples of. '
              'They will be suggested whenever you add an image to a '
              'shot of that type.',
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final type in ShotType.values)
                  ChoiceChip(
                    label: Text(type.label),
                    selected: _category == type.name,
                    onSelected: _importing
                        ? null
                        : (_) => setState(() => _category = type.name),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _importing ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          onPressed: _importing ? null : _pickAndImport,
          icon: _importing
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.photo_library_outlined, size: 12),
          label: const Text('Choose images'),
        ),
      ],
    );
  }

  Future<void> _pickAndImport() async {
    final result = await FilePicker.pickFiles(
      type: FileType.image,
      allowMultiple: true,
    );
    final paths = result?.files
            .map((f) => f.path)
            .whereType<String>()
            .toList() ??
        const <String>[];
    if (paths.isEmpty || !mounted) {
      return;
    }
    setState(() => _importing = true);
    var imported = 0;
    try {
      for (final path in paths) {
        await widget.storage
            .importLibraryFile(path, widget.projectId, _category);
        imported++;
      }
      if (mounted) {
        Navigator.pop(context, imported);
      }
    } catch (error) {
      if (mounted) {
        setState(() => _importing = false);
        showErrorSnackBar(context, 'Failed to import images: $error');
      }
    }
  }
}
