import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/services/image_storage_service.dart';
import '../../../../shared/widgets/find_replace_text_field.dart';
import '../../../shot_list/presentation/widgets/shot_reference_image.dart';
import '../../data/models/continuity_entry.dart';
import '../providers/continuity_provider.dart';

/// Opens the add/edit continuity entry dialog. Pass [entry] to edit an
/// existing one; [initialItemName] pre-fills the item when logging another
/// sighting of an already-tracked item.
Future<bool?> showContinuityEntryEditorSheet(
  BuildContext context, {
  required String projectId,
  ContinuityEntry? entry,
  String? initialItemName,
  String? initialCategory,
}) {
  return showDialog<bool>(
    context: context,
    builder: (context) => ContinuityEntryEditorSheet(
      projectId: projectId,
      entry: entry,
      initialItemName: initialItemName,
      initialCategory: initialCategory,
    ),
  );
}

class ContinuityEntryEditorSheet extends ConsumerStatefulWidget {
  final String projectId;
  final ContinuityEntry? entry;
  final String? initialItemName;
  final String? initialCategory;

  const ContinuityEntryEditorSheet({
    Key? key,
    required this.projectId,
    this.entry,
    this.initialItemName,
    this.initialCategory,
  }) : super(key: key);

  @override
  ConsumerState<ContinuityEntryEditorSheet> createState() =>
      _ContinuityEntryEditorSheetState();
}

class _ContinuityEntryEditorSheetState
    extends ConsumerState<ContinuityEntryEditorSheet> {
  late final TextEditingController _itemNameController;
  late final TextEditingController _categoryController;
  late final TextEditingController _sceneController;
  late final TextEditingController _dayController;
  late final TextEditingController _descriptionController;
  String? _imagePath;
  bool _imageChanged = false;
  bool _saving = false;

  bool get _isEditing => widget.entry != null;

  @override
  void initState() {
    super.initState();
    final entry = widget.entry;
    _itemNameController = TextEditingController(
        text: entry?.itemName ?? widget.initialItemName ?? '');
    _categoryController = TextEditingController(
        text: entry?.category ?? widget.initialCategory ?? '');
    _sceneController = TextEditingController(text: entry?.sceneNumber ?? '');
    _dayController =
        TextEditingController(text: entry?.dayNumber?.toString() ?? '');
    _descriptionController =
        TextEditingController(text: entry?.description ?? '');
    _imagePath = entry?.imagePath;
  }

  @override
  void dispose() {
    _itemNameController.dispose();
    _categoryController.dispose();
    _sceneController.dispose();
    _dayController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEditing ? 'Edit Continuity Entry' : 'Log Continuity Entry'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FindReplaceTextField(
                controller: _itemNameController,
                autofocus: !_isEditing && widget.initialItemName == null,
                decoration: const InputDecoration(
                  labelText: 'Item',
                  hintText: "Detective's revolver, Sarah's red scarf...",
                ),
              ),
              const SizedBox(height: 12),
              FindReplaceTextField(
                controller: _categoryController,
                decoration: const InputDecoration(
                  labelText: 'Category',
                  hintText: 'Props, Wardrobe, Makeup...',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _sceneController,
                      decoration: const InputDecoration(
                        labelText: 'Scene',
                        hintText: 'e.g. 12',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _dayController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Shoot day',
                        hintText: 'e.g. 3',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              FindReplaceTextField(
                controller: _descriptionController,
                decoration: const InputDecoration(
                  labelText: 'State / notes',
                  hintText: 'Condition, placement, damage, wear...',
                ),
                maxLines: 3,
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  if (_imagePath != null) ...[
                    ShotReferenceImage(
                      storedPath: _imagePath!,
                      width: 84,
                      height: 60,
                      borderRadius: BorderRadius.circular(7),
                    ),
                    const SizedBox(width: 10),
                  ],
                  TextButton.icon(
                    onPressed: _pickPhoto,
                    icon: const Icon(Icons.add_a_photo_outlined, size: 12),
                    label:
                        Text(_imagePath == null ? 'Add photo' : 'Replace photo'),
                  ),
                  if (_imagePath != null)
                    TextButton.icon(
                      onPressed: () => setState(() {
                        _imagePath = null;
                        _imageChanged = true;
                      }),
                      icon: const Icon(Icons.close, size: 12),
                      label: const Text('Remove'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Save'),
        ),
      ],
    );
  }

  Future<void> _pickPhoto() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery);
    if (picked == null) return;
    final relative = await ImageStorageService.instance
        .importPicked(picked, widget.projectId);
    setState(() {
      _imagePath = relative;
      _imageChanged = true;
    });
  }

  Future<void> _save() async {
    final itemName = _itemNameController.text.trim();
    if (itemName.isEmpty) return;

    setState(() => _saving = true);
    final now = DateTime.now();
    final existing = widget.entry;
    final dayNumber = int.tryParse(_dayController.text.trim());
    final entry = ContinuityEntry(
      id: existing?.id ?? '',
      projectId: widget.projectId,
      itemName: itemName,
      category: _categoryController.text.trim(),
      sceneNumber: _sceneController.text.trim(),
      dayNumber: dayNumber,
      description: _descriptionController.text.trim(),
      imagePath: _imageChanged ? _imagePath : existing?.imagePath,
      orderIndex: existing?.orderIndex ?? now.microsecondsSinceEpoch,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );

    final repository = ref.read(continuityRepositoryProvider);
    if (existing == null) {
      await repository.createEntry(entry);
    } else {
      await repository.updateEntry(entry);
    }
    if (mounted) {
      Navigator.pop(context, true);
    }
  }
}
