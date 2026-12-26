import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/services/image_storage_provider.dart';
import '../../../../shared/utils/snackbar.dart';
import '../../../../shared/widgets/find_replace_text_field.dart';
import '../../../paint_editor/data/models/canvas_format.dart';
import '../../../paint_editor/presentation/screens/paint_editor_screen.dart';
import '../../../shot_list/data/models/option_value.dart';
import '../../../shot_list/data/models/shot.dart';
import '../../../shot_list/presentation/providers/option_providers.dart';
import '../../../shot_list/presentation/providers/shot_list_provider.dart';
import '../../../shot_list/presentation/widgets/shot_reference_image.dart';
import '../../data/models/storyboard_panel.dart';
import '../providers/storyboard_provider.dart';

/// Opens the add/edit panel dialog. Pass [panel] to edit.
/// [initialScene] pre-selects the scene when adding.
/// [initialShotId] pre-selects the linked shot when adding (used when
/// creating a panel from the Shot List's "link storyboard image" flow).
Future<bool?> showPanelEditorSheet(
  BuildContext context, {
  required String projectId,
  StoryboardPanel? panel,
  String? initialScene,
  String? initialShotId,
}) {
  return showDialog<bool>(
    context: context,
    builder: (context) => PanelEditorSheet(
      projectId: projectId,
      panel: panel,
      initialScene: initialScene,
      initialShotId: initialShotId,
    ),
  );
}

/// Add/edit form for a storyboard panel: scene, optional shot link,
/// description, and image (gallery / camera / blank canvas / annotate).
class PanelEditorSheet extends ConsumerStatefulWidget {
  final String projectId;
  final StoryboardPanel? panel;
  final String? initialScene;
  final String? initialShotId;

  const PanelEditorSheet({
    Key? key,
    required this.projectId,
    this.panel,
    this.initialScene,
    this.initialShotId,
  }) : super(key: key);

  @override
  ConsumerState<PanelEditorSheet> createState() => _PanelEditorSheetState();
}

class _PanelEditorSheetState extends ConsumerState<PanelEditorSheet> {
  late final TextEditingController _sceneController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _cameraDirectionController;
  late final TextEditingController _voiceoverController;
  String? _shotId;
  String? _imagePath;
  bool _saving = false;

  bool get _isEditing => widget.panel != null;

  @override
  void initState() {
    super.initState();
    _sceneController = TextEditingController(
      text: widget.panel?.sceneNumber ?? widget.initialScene ?? '1',
    );
    _descriptionController =
        TextEditingController(text: widget.panel?.description ?? '');
    _cameraDirectionController =
        TextEditingController(text: widget.panel?.cameraDirection ?? '');
    _voiceoverController =
        TextEditingController(text: widget.panel?.voiceover ?? '');
    _shotId = widget.panel?.shotId ?? widget.initialShotId;
    _imagePath = widget.panel?.imagePath;
  }

  @override
  void dispose() {
    _sceneController.dispose();
    _descriptionController.dispose();
    _cameraDirectionController.dispose();
    _voiceoverController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scene = _sceneController.text.trim();
    final shotsInScene =
        ref.watch(shotsInSceneProvider((widget.projectId, scene)));

    Shot? linkedShot;
    for (final shot in shotsInScene) {
      if (shot.id == _shotId) {
        linkedShot = shot;
        break;
      }
    }

    return AlertDialog(
      title: Text(_isEditing ? 'Edit Panel' : 'Add Panel'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: ShotReferenceImage(
                  storedPath: _imagePath,
                  width: 240,
                  height: 135,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              const SizedBox(height: 8),
              Center(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _pickImage(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library, size: 12),
                      label: const Text('Gallery'),
                    ),
                    if (!kIsWeb && Platform.isAndroid)
                      OutlinedButton.icon(
                        onPressed: () => _pickImage(ImageSource.camera),
                        icon: const Icon(Icons.photo_camera, size: 12),
                        label: const Text('Camera'),
                      ),
                    OutlinedButton.icon(
                      onPressed: _openPaintEditor,
                      icon: const Icon(Icons.draw, size: 12),
                      label: Text(_imagePath == null ? 'Draw' : 'Annotate'),
                    ),
                    if (_imagePath != null)
                      OutlinedButton.icon(
                        onPressed: () => setState(() => _imagePath = null),
                        icon: Icon(Icons.delete_outline,
                            size: 12, color: Theme.of(context).colorScheme.error),
                        label: Text('Remove',
                            style: TextStyle(
                                color: Theme.of(context).colorScheme.error)),
                        style: OutlinedButton.styleFrom(
                            side: BorderSide(
                                color: Theme.of(context)
                                    .colorScheme
                                    .error
                                    .withOpacity(0.5))),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _sceneController,
                decoration: const InputDecoration(labelText: 'Scene'),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String?>(
                value: shotsInScene.any((shot) => shot.id == _shotId)
                    ? _shotId
                    : null,
                // Without this the selected-item Row sizes to the shot's full
                // description and overflows the dialog instead of ellipsizing.
                isExpanded: true,
                decoration:
                    const InputDecoration(labelText: 'Linked shot (optional)'),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('None'),
                  ),
                  ...shotsInScene.map(
                    (shot) => DropdownMenuItem<String?>(
                      value: shot.id,
                      child: Text(
                        'Shot ${shot.shotNumber} — ${shot.description}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
                onChanged: (value) => setState(() => _shotId = value),
              ),
              const SizedBox(height: 12),
              FindReplaceTextField(
                controller: _descriptionController,
                decoration: const InputDecoration(labelText: 'Description'),
                maxLines: 3,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _cameraDirectionController,
                decoration: const InputDecoration(
                  labelText: 'Camera direction',
                  hintText: 'e.g. Wide shot, slow pan left',
                ),
                maxLines: 2,
              ),
              if (linkedShot != null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => _fillCameraDirectionFromShot(linkedShot!),
                    icon: const Icon(Icons.link, size: 14),
                    label: const Text('Fill from linked shot'),
                  ),
                ),
              const SizedBox(height: 12),
              TextField(
                controller: _voiceoverController,
                decoration: const InputDecoration(
                  labelText: 'Voiceover / dialogue',
                ),
                maxLines: 2,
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

  Future<void> _pickImage(ImageSource source) async {
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 2048,
        maxHeight: 2048,
      );
      if (picked == null) {
        return;
      }
      final relativePath = await ref
          .read(imageStorageProvider)
          .importPicked(picked, widget.projectId);
      if (mounted) {
        setState(() => _imagePath = relativePath);
      }
    } catch (error) {
      if (mounted) {
        showErrorSnackBar(context, 'Failed to pick image: $error');
      }
    }
  }

  /// Composes the linked shot's structured size/angle/movement into the
  /// panel's free-text camera direction, so the two don't drift apart.
  void _fillCameraDirectionFromShot(Shot shot) {
    final parts = [
      ref.read(shotSizeOptionsProvider(widget.projectId)).labelFor(shot.shotType),
      ref
          .read(shotTypeOptionsProvider(widget.projectId))
          .labelFor(shot.cameraAngle),
      ref
          .read(movementOptionsProvider(widget.projectId))
          .labelFor(shot.cameraMovement),
    ].where((part) => part.trim().isNotEmpty).toList();
    if (parts.isEmpty) {
      return;
    }
    setState(() => _cameraDirectionController.text = parts.join(' · '));
  }

  Future<void> _openPaintEditor() async {
    // A blank panel has no image to infer a frame from, so pick the format
    // first — a production shoots one aspect ratio, and drawing scope
    // material on a 16:9 canvas mis-frames every panel.
    var canvasSize = kDefaultCanvasFormat.size;
    if (_imagePath == null) {
      final format = await _pickCanvasFormat();
      if (format == null || !mounted) {
        return;
      }
      canvasSize = format.size;
    }

    final result = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (context) => PaintEditorScreen(
          projectId: widget.projectId,
          imagePath: _imagePath,
          blankCanvasSize: canvasSize,
        ),
      ),
    );
    if (result != null && mounted) {
      setState(() => _imagePath = result);
    }
  }

  Future<CanvasFormat?> _pickCanvasFormat() {
    return showDialog<CanvasFormat>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Frame format'),
        children: [
          for (final format in CanvasFormat.values)
            ListTile(
              leading: SizedBox(
                width: 44,
                height: 32,
                child: Center(
                  child: AspectRatio(
                    aspectRatio: format.size.width / format.size.height,
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: Theme.of(context).colorScheme.outline,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              title: Text(format.label),
              subtitle: Text(format.description),
              onTap: () => Navigator.pop(context, format),
            ),
        ],
      ),
    );
  }

  Future<void> _save() async {
    final scene = _sceneController.text.trim();
    if (scene.isEmpty) {
      showErrorSnackBar(context, 'Scene is required');
      return;
    }
    setState(() => _saving = true);

    final now = DateTime.now();
    final existing = widget.panel;
    final panel = StoryboardPanel(
      id: existing?.id ?? '',
      projectId: widget.projectId,
      sceneNumber: scene,
      shotId: _shotId,
      imagePath: _imagePath,
      description: _descriptionController.text.trim(),
      cameraDirection: _cameraDirectionController.text.trim(),
      voiceover: _voiceoverController.text.trim(),
      orderIndex: existing?.orderIndex ?? now.microsecondsSinceEpoch,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );

    try {
      final repository = ref.read(storyboardRepositoryProvider);
      if (existing == null) {
        await repository.createPanel(panel);
      } else {
        await repository.updatePanel(panel);
      }
      if (mounted) {
        Navigator.pop(context, true);
      }
    } catch (error) {
      if (mounted) {
        setState(() => _saving = false);
        showErrorSnackBar(context, 'Failed to save panel: $error');
      }
    }
  }
}
