import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/services/image_storage_provider.dart';
import '../../../../core/services/image_storage_service.dart';
import '../../../../shared/utils/snackbar.dart';
import '../../data/models/shot_enums.dart';
import '../../data/shot_image_suggestions.dart';
import 'shot_image_library_import_dialog.dart';

/// Opens a dialog of reference-image suggestions filtered to [shotTypeKey]
/// (the user can switch types inside the dialog). Suggestions come from the
/// project's own imported image library plus curated famous-film stills.
/// Picking a library image copies it; picking a film still downloads it into
/// managed storage. The returned value is the relative path to store in the
/// database, or null if the user cancelled.
///
/// When [showDevicePicker] is true a "Browse device" action is offered as
/// well (used where the picker fully replaces the old gallery button).
Future<String?> showShotImageSuggestionPicker(
  BuildContext context,
  WidgetRef ref, {
  required String projectId,
  required String shotTypeKey,
  bool showDevicePicker = false,
}) {
  final storage = ref.read(imageStorageProvider);
  return showDialog<String>(
    context: context,
    builder: (context) => _SuggestionPickerDialog(
      projectId: projectId,
      initialShotTypeKey: shotTypeKey,
      storage: storage,
      showDevicePicker: showDevicePicker,
    ),
  );
}

class _SuggestionPickerDialog extends StatefulWidget {
  final String projectId;
  final String initialShotTypeKey;
  final ImageStorageService storage;
  final bool showDevicePicker;

  const _SuggestionPickerDialog({
    required this.projectId,
    required this.initialShotTypeKey,
    required this.storage,
    required this.showDevicePicker,
  });

  @override
  State<_SuggestionPickerDialog> createState() =>
      _SuggestionPickerDialogState();
}

class _SuggestionPickerDialogState extends State<_SuggestionPickerDialog> {
  late String _selectedType;
  bool _busy = false;

  /// Project library images keyed by shot-type category (relative paths).
  Map<String, List<String>> _library = const {};

  @override
  void initState() {
    super.initState();
    // Custom shot types have no suggestions; fall back to the first
    // built-in type so the dialog is never empty.
    _selectedType = shotImageSuggestions.containsKey(widget.initialShotTypeKey)
        ? widget.initialShotTypeKey
        : ShotType.wideShot.name;
    _reloadLibrary();
  }

  Future<void> _reloadLibrary() async {
    final library = await widget.storage.listLibraryImages(widget.projectId);
    if (mounted) {
      setState(() => _library = library);
    }
  }

  @override
  Widget build(BuildContext context) {
    final suggestions = suggestionsForShotType(_selectedType);
    final libraryImages = _library[_selectedType] ?? const <String>[];
    final typeLabel = ShotType.values
        .firstWhere((t) => t.name == _selectedType,
            orElse: () => ShotType.other)
        .label;
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760, maxHeight: 600),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Icon(Icons.lightbulb_outline, size: 12),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Reference image ideas',
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.normal),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: 'Close',
                    onPressed:
                        _busy ? null : () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final type in ShotType.values)
                      if (shotImageSuggestions.containsKey(type.name))
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(type.label),
                            selected: _selectedType == type.name,
                            onSelected: _busy
                                ? null
                                : (_) => setState(
                                    () => _selectedType = type.name),
                          ),
                        ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _sectionHeader('Your imported images — $typeLabel'),
                      const SizedBox(height: 8),
                      if (libraryImages.isEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(
                            'No imported images for this shot type yet. '
                            'Use "Import images" below to add your own '
                            'examples.',
                            style: TextStyle(
                                fontSize: 12, color: Colors.grey[600]),
                          ),
                        )
                      else
                        _buildGrid(
                          itemCount: libraryImages.length,
                          itemBuilder: (context, index) =>
                              _buildLibraryTile(libraryImages[index]),
                        ),
                      const SizedBox(height: 16),
                      _sectionHeader('Famous film examples — $typeLabel'),
                      const SizedBox(height: 8),
                      _buildGrid(
                        itemCount: suggestions.length,
                        itemBuilder: (context, index) =>
                            _buildSuggestionTile(suggestions[index]),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Film stills are public domain, via Wikimedia '
                      'Commons (internet required).',
                      style: TextStyle(
                          fontSize: 12, color: Colors.grey[600]),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _importImages,
                    icon: const Icon(Icons.add_photo_alternate_outlined,
                        size: 12),
                    label: const Text('Import images'),
                  ),
                  if (widget.showDevicePicker) ...[
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _pickFromDevice,
                      icon: const Icon(Icons.photo_library, size: 12),
                      label: const Text('Browse device'),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionHeader(String title) {
    return Text(
      title,
      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.normal),
    );
  }

  Widget _buildGrid({
    required int itemCount,
    required Widget Function(BuildContext, int) itemBuilder,
  }) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 16 / 12,
      ),
      itemCount: itemCount,
      itemBuilder: itemBuilder,
    );
  }

  Widget _buildLibraryTile(String relativePath) {
    final absolutePath = widget.storage.resolve(relativePath);
    return InkWell(
      onTap: _busy ? null : () => _selectLibraryImage(relativePath),
      borderRadius: BorderRadius.circular(6),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Image.file(
              File(absolutePath),
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => Container(
                color: Colors.grey[200],
                child: const Center(
                  child:
                      Icon(Icons.broken_image_outlined, color: Colors.grey),
                ),
              ),
            ),
          ),
          Positioned(
            top: 4,
            right: 4,
            child: Material(
              color: Colors.black54,
              borderRadius: BorderRadius.circular(4),
              child: InkWell(
                borderRadius: BorderRadius.circular(4),
                onTap: _busy ? null : () => _deleteLibraryImage(relativePath),
                child: const Padding(
                  padding: EdgeInsets.all(3),
                  child: Icon(Icons.close, size: 12, color: Colors.white),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSuggestionTile(ShotImageSuggestion suggestion) {
    return Tooltip(
      message: suggestion.note,
      waitDuration: const Duration(milliseconds: 400),
      child: InkWell(
        onTap: _busy ? null : () => _selectSuggestion(suggestion),
        borderRadius: BorderRadius.circular(6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox.expand(
                  child: Image.network(
                    suggestion.url,
                    fit: BoxFit.cover,
                    loadingBuilder: (context, child, progress) {
                      if (progress == null) return child;
                      return Container(
                        color: Colors.grey[200],
                        child: const Center(
                          child: SizedBox(
                            width: 20,
                            height: 20,
                            child:
                                CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      );
                    },
                    errorBuilder: (context, error, stackTrace) => Container(
                      color: Colors.grey[200],
                      child: const Center(
                        child: Icon(Icons.broken_image_outlined,
                            color: Colors.grey),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              suggestion.label,
              style:
                  const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _selectLibraryImage(String relativePath) async {
    setState(() => _busy = true);
    try {
      final copiedPath = await widget.storage
          .copyFromLibrary(relativePath, widget.projectId);
      if (mounted) Navigator.pop(context, copiedPath);
    } catch (error) {
      if (mounted) {
        setState(() => _busy = false);
        showErrorSnackBar(context, 'Failed to use image: $error');
      }
    }
  }

  Future<void> _deleteLibraryImage(String relativePath) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove from library?'),
        content: const Text(
            'The image will be removed from your suggestions. Shots '
            'already using it keep their own copy.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await widget.storage.delete(relativePath);
    await _reloadLibrary();
  }

  Future<void> _importImages() async {
    final imported = await showShotImageLibraryImportDialog(
      context,
      projectId: widget.projectId,
      storage: widget.storage,
      initialCategory: _selectedType,
    );
    if (imported != null && imported > 0 && mounted) {
      await _reloadLibrary();
    }
  }

  Future<void> _selectSuggestion(ShotImageSuggestion suggestion) async {
    setState(() => _busy = true);
    try {
      final relativePath =
          await widget.storage.importUrl(suggestion.url, widget.projectId);
      if (mounted) Navigator.pop(context, relativePath);
    } catch (error) {
      if (mounted) {
        setState(() => _busy = false);
        showErrorSnackBar(
            context, 'Failed to download image: check your connection');
      }
    }
  }

  Future<void> _pickFromDevice() async {
    setState(() => _busy = true);
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 2048,
        maxHeight: 2048,
      );
      if (picked == null) {
        if (mounted) setState(() => _busy = false);
        return;
      }
      final relativePath =
          await widget.storage.importPicked(picked, widget.projectId);
      if (mounted) Navigator.pop(context, relativePath);
    } catch (error) {
      if (mounted) {
        setState(() => _busy = false);
        showErrorSnackBar(context, 'Failed to pick image: $error');
      }
    }
  }
}
