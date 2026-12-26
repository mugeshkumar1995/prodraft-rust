import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/find_replace_text_field.dart';
import '../../data/models/call_sheet_scene.dart';
import '../providers/call_sheet_provider.dart';

/// Opens the add/edit scene-row dialog. Pass [scene] to edit an existing row.
Future<bool?> showCallSheetSceneEditorSheet(
  BuildContext context, {
  required String projectId,
  required String callSheetId,
  CallSheetScene? scene,
}) {
  return showDialog<bool>(
    context: context,
    builder: (context) => CallSheetSceneEditorSheet(
      projectId: projectId,
      callSheetId: callSheetId,
      scene: scene,
    ),
  );
}

class CallSheetSceneEditorSheet extends ConsumerStatefulWidget {
  final String projectId;
  final String callSheetId;
  final CallSheetScene? scene;

  const CallSheetSceneEditorSheet({
    Key? key,
    required this.projectId,
    required this.callSheetId,
    this.scene,
  }) : super(key: key);

  @override
  ConsumerState<CallSheetSceneEditorSheet> createState() =>
      _CallSheetSceneEditorSheetState();
}

class _CallSheetSceneEditorSheetState
    extends ConsumerState<CallSheetSceneEditorSheet> {
  late final TextEditingController _sceneNumberController;
  late final TextEditingController _setDescriptionController;
  late final TextEditingController _charactersController;
  late final TextEditingController _dayNightController;
  late final TextEditingController _pagesController;
  late final TextEditingController _locationNotesController;
  bool _saving = false;

  bool get _isEditing => widget.scene != null;

  @override
  void initState() {
    super.initState();
    final scene = widget.scene;
    _sceneNumberController =
        TextEditingController(text: scene?.sceneNumber ?? '');
    _setDescriptionController =
        TextEditingController(text: scene?.setDescription ?? '');
    _charactersController = TextEditingController(text: scene?.characters ?? '');
    _dayNightController = TextEditingController(text: scene?.dayNight ?? '');
    _pagesController = TextEditingController(text: scene?.pages ?? '');
    _locationNotesController =
        TextEditingController(text: scene?.locationNotes ?? '');
  }

  @override
  void dispose() {
    _sceneNumberController.dispose();
    _setDescriptionController.dispose();
    _charactersController.dispose();
    _dayNightController.dispose();
    _pagesController.dispose();
    _locationNotesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEditing ? 'Edit Scene' : 'Add Scene'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _sceneNumberController,
                    decoration: const InputDecoration(labelText: 'Scene #'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _dayNightController,
                    decoration: const InputDecoration(labelText: 'D/N'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _pagesController,
                    decoration: const InputDecoration(labelText: 'Pages'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            FindReplaceTextField(
              controller: _setDescriptionController,
              decoration: const InputDecoration(labelText: 'Set and description'),
              maxLines: 2,
            ),
            const SizedBox(height: 12),
            FindReplaceTextField(
              controller: _charactersController,
              decoration: const InputDecoration(labelText: 'Character #'),
            ),
            const SizedBox(height: 12),
            FindReplaceTextField(
              controller: _locationNotesController,
              decoration: const InputDecoration(labelText: 'Location / notes'),
              maxLines: 2,
            ),
          ],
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

  Future<void> _save() async {
    setState(() => _saving = true);
    final now = DateTime.now();
    final existing = widget.scene;
    final scene = CallSheetScene(
      id: existing?.id ?? '',
      callSheetId: widget.callSheetId,
      projectId: widget.projectId,
      sceneNumber: _sceneNumberController.text.trim(),
      setDescription: _setDescriptionController.text.trim(),
      characters: _charactersController.text.trim(),
      dayNight: _dayNightController.text.trim(),
      pages: _pagesController.text.trim(),
      locationNotes: _locationNotesController.text.trim(),
      orderIndex: existing?.orderIndex ?? now.microsecondsSinceEpoch,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );

    final repository = ref.read(callSheetRepositoryProvider);
    if (existing == null) {
      await repository.createScene(scene);
    } else {
      await repository.updateScene(scene);
    }
    if (mounted) {
      Navigator.pop(context, true);
    }
  }
}
