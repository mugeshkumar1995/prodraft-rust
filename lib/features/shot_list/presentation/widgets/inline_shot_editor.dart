import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/services/image_storage_provider.dart';
import '../../../../shared/utils/snackbar.dart';
import '../../../../shared/widgets/find_replace_text_field.dart';
import '../../../paint_editor/presentation/screens/paint_editor_screen.dart';
import '../../../storyboard/data/models/storyboard_panel.dart';
import '../../../storyboard/presentation/providers/storyboard_provider.dart';
import '../../../storyboard/presentation/widgets/panel_editor_sheet.dart';
import '../../../tags/presentation/providers/tag_providers.dart';
import '../../../tags/presentation/widgets/tag_multi_select_field.dart';
import '../../data/models/option_value.dart';
import '../../data/models/shot.dart';
import '../providers/option_providers.dart';
import '../providers/shot_list_provider.dart';
import 'option_dropdown_helpers.dart';
import 'shot_image_suggestion_picker.dart';
import 'shot_reference_image.dart';

/// Inline add/edit editor for a shot.
///
/// Unlike [ShotFormDialog] this renders directly inside the shot list page
/// (no separate dialog window). Pass [shot] to edit an existing shot, or leave
/// it null to add a new one. Every enum field is exposed as a dropdown.
class InlineShotEditor extends ConsumerStatefulWidget {
  final String projectId;

  /// Existing shot to edit. When null the editor is in "add" mode.
  final Shot? shot;

  /// Scene number to pre-fill in add mode.
  final String initialScene;

  /// Shot number to pre-fill in add mode.
  final int initialShotNumber;

  /// Called after a successful save. [saved] is the persisted shot.
  final void Function(Shot saved)? onSaved;

  /// Called when the user cancels/closes the editor without saving.
  final VoidCallback onCancel;

  const InlineShotEditor({
    Key? key,
    required this.projectId,
    required this.onCancel,
    this.shot,
    this.initialScene = '1',
    this.initialShotNumber = 1,
    this.onSaved,
  }) : super(key: key);

  bool get isEditing => shot != null;

  @override
  ConsumerState<InlineShotEditor> createState() => InlineShotEditorState();
}

class InlineShotEditorState extends ConsumerState<InlineShotEditor> {
  /// Commits the form, matching what the Save button does. Exposed so
  /// callers holding a `GlobalKey<InlineShotEditorState>` (e.g. a Ctrl+S
  /// handler) can trigger a save on the currently open editor.
  Future<void> save() => _save();

  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _sceneController;
  late final TextEditingController _shotNumberController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _durationController;
  late final TextEditingController _dayController;
  late final TextEditingController _notesController;

  late String _shotType;
  late String _cameraAngle;
  late String _cameraMovement;
  late String _status;
  late String? _selectedLocation;
  late List<String> _selectedCast;
  late Map<String, List<String>> _selectedCustomTagValues;
  String? _imagePath;
  bool _saving = false;

  bool get _isEditing => widget.shot != null;

  @override
  void initState() {
    super.initState();
    final shot = widget.shot;
    _sceneController =
        TextEditingController(text: shot?.sceneNumber ?? widget.initialScene);
    _shotNumberController = TextEditingController(
        text: '${shot?.shotNumber ?? widget.initialShotNumber}');
    _descriptionController =
        TextEditingController(text: shot?.description ?? '');
    _selectedLocation =
        (shot?.location.isEmpty ?? true) ? null : shot!.location;
    _selectedCast = [...?shot?.characters];
    _selectedCustomTagValues = {
      for (final entry in (shot?.customTagValues ?? const {}).entries)
        entry.key: [...entry.value],
    };
    _durationController =
        TextEditingController(text: '${shot?.estimatedDuration ?? 30}');
    _dayController =
        TextEditingController(text: shot?.dayNumber?.toString() ?? '');
    _notesController = TextEditingController(text: shot?.notes ?? '');
    _shotType = shot?.shotType ?? 'wideShot';
    _cameraAngle = shot?.cameraAngle ?? 'eyeLevel';
    _cameraMovement = shot?.cameraMovement ?? 'static';
    _status = shot?.status ?? 'planned';
    _imagePath = shot?.referenceImageUrl;
  }

  @override
  void dispose() {
    _sceneController.dispose();
    _shotNumberController.dispose();
    _descriptionController.dispose();
    _durationController.dispose();
    _dayController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      color: theme.colorScheme.surfaceVariant.withOpacity(0.4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: theme.colorScheme.primary.withOpacity(0.4)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    _isEditing ? Icons.edit : Icons.add_circle_outline,
                    size: 12,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _isEditing ? 'Edit Shot' : 'Add Shot',
                    style: const TextStyle(
                        fontWeight: FontWeight.normal, fontSize: 12),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    child: _saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(_isEditing ? 'Save' : 'Add Shot'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _buildImageSection(),
              const SizedBox(height: 12),
              _buildStoryboardSection(),
              const SizedBox(height: 12),
              // Scene + shot number
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _sceneController,
                      decoration: const InputDecoration(
                        labelText: 'Scene',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) =>
                          (value == null || value.trim().isEmpty)
                              ? 'Required'
                              : null,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _shotNumberController,
                      decoration: const InputDecoration(
                        labelText: 'Shot number',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      keyboardType: TextInputType.number,
                      validator: (value) {
                        final number = int.tryParse(value?.trim() ?? '');
                        if (number == null || number <= 0) {
                          return 'Must be positive';
                        }
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              FindReplaceTextField(
                controller: _descriptionController,
                decoration: const InputDecoration(
                  labelText: 'Description',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                maxLines: 2,
                validator: (value) => (value == null || value.trim().isEmpty)
                    ? 'Required'
                    : null,
              ),
              const SizedBox(height: 12),
              // Every dropdown field also offers "Add new…" to define a
              // custom value (managed in the Lists & Settings tab).
              _buildOptionDropdown(
                label: 'Shot type',
                field: OptionField.shotSize,
                value: _shotType,
                options: ref.watch(shotSizeOptionsProvider(widget.projectId)),
                onChanged: (v) => setState(() => _shotType = v),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _buildOptionDropdown(
                      label: 'Angle',
                      field: OptionField.shotType,
                      value: _cameraAngle,
                      options:
                          ref.watch(shotTypeOptionsProvider(widget.projectId)),
                      onChanged: (v) => setState(() => _cameraAngle = v),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _buildOptionDropdown(
                      label: 'Movement',
                      field: OptionField.movement,
                      value: _cameraMovement,
                      options:
                          ref.watch(movementOptionsProvider(widget.projectId)),
                      onChanged: (v) => setState(() => _cameraMovement = v),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _buildOptionDropdown(
                label: 'Status',
                field: OptionField.status,
                value: _status,
                options: ref.watch(statusOptionsProvider(widget.projectId)),
                onChanged: (v) => setState(() => _status = v),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String?>(
                value: _selectedLocation,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Location',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('None'),
                  ),
                  for (final name in _locationOptionNames())
                    DropdownMenuItem<String?>(
                      value: name,
                      child: Text(name),
                    ),
                ],
                onChanged: (value) => setState(() => _selectedLocation = value),
              ),
              const SizedBox(height: 12),
              TagMultiSelectField(
                label: 'Cast',
                options: ref.watch(castTagValuesProvider(widget.projectId)),
                selectedNames: _selectedCast,
                onChanged: (values) => setState(() => _selectedCast = values),
              ),
              for (final category
                  in ref.watch(customTagCategoriesProvider(widget.projectId))) ...[
                const SizedBox(height: 12),
                TagMultiSelectField(
                  label: category.name,
                  options:
                      ref.watch(tagValuesProvider(category.id)).valueOrNull ??
                          const [],
                  selectedNames:
                      _selectedCustomTagValues[category.id] ?? const [],
                  onChanged: (values) => setState(
                      () => _selectedCustomTagValues[category.id] = values),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _durationController,
                      decoration: const InputDecoration(
                        labelText: 'Duration (seconds)',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      keyboardType: TextInputType.number,
                      validator: (value) {
                        final duration = int.tryParse(value?.trim() ?? '');
                        if (duration == null ||
                            duration < 0 ||
                            duration > 600) {
                          return '0-600 seconds';
                        }
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _dayController,
                      decoration: const InputDecoration(
                        labelText: 'Shoot day (optional)',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      keyboardType: TextInputType.number,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              FindReplaceTextField(
                controller: _notesController,
                decoration: const InputDecoration(
                  labelText: 'Notes',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                maxLines: 2,
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: _saving ? null : widget.onCancel,
                    child: const Text('Cancel'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Location dropdown options: the master list, plus the shot's current
  /// location if it predates being added there (e.g. legacy free-text data),
  /// so the dropdown never crashes on a selected value it doesn't know.
  List<String> _locationOptionNames() {
    final names = ref
        .watch(locationTagValuesProvider(widget.projectId))
        .map((v) => v.name)
        .toSet();
    final selected = _selectedLocation;
    if (selected != null) names.add(selected);
    return names.toList();
  }

  /// Dropdown for an [OptionField]-backed field (Shot Type, Angle,
  /// Movement, Status): shows every current value plus an "Add new…" entry
  /// that prompts for a label and creates a custom [OptionValue].
  Widget _buildOptionDropdown({
    required String label,
    required OptionField field,
    required String value,
    required List<OptionValue> options,
    required ValueChanged<String> onChanged,
  }) {
    final matchesValue = options.any((o) => o.key == value);
    return DropdownButtonFormField<String>(
      value: value,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        border: const OutlineInputBorder(),
      ),
      items: [
        if (!matchesValue)
          DropdownMenuItem<String>(value: value, child: Text(value)),
        for (final o in options)
          DropdownMenuItem<String>(value: o.key, child: Text(o.label)),
        const DropdownMenuItem<String>(
          value: addOptionSentinel,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.add, size: 12),
              SizedBox(width: 4),
              Text('Add new…'),
            ],
          ),
        ),
      ],
      onChanged: (picked) async {
        if (picked == null) return;
        if (picked != addOptionSentinel) {
          onChanged(picked);
          return;
        }
        final created =
            await promptAddOption(context, ref, field, widget.projectId);
        if (created != null) onChanged(created.key);
      },
    );
  }

  Widget _buildImageSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Reference Image',
          style: TextStyle(fontSize: 12, color: Colors.grey),
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ShotReferenceImage(
              storedPath: _imagePath,
              width: 160,
              height: 90,
              borderRadius: BorderRadius.circular(8),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => _pickImage(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library, size: 12),
                    label: const Text('Gallery'),
                  ),
                  // image_picker has no camera support on Windows
                  if (!kIsWeb && Platform.isAndroid)
                    OutlinedButton.icon(
                      onPressed: () => _pickImage(ImageSource.camera),
                      icon: const Icon(Icons.photo_camera, size: 12),
                      label: const Text('Camera'),
                    ),
                  OutlinedButton.icon(
                    onPressed: _pickSuggestedImage,
                    icon: const Icon(Icons.lightbulb_outline, size: 12),
                    label: const Text('Ideas'),
                  ),
                  if (_imagePath != null && _imagePath!.isNotEmpty) ...[
                    OutlinedButton.icon(
                      onPressed: _annotateImage,
                      icon: const Icon(Icons.draw, size: 12),
                      label: const Text('Annotate'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => setState(() => _imagePath = null),
                      icon: Icon(Icons.delete_outline,
                          size: 12, color: Theme.of(context).colorScheme.error),
                      label: Text('Remove',
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.error)),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// Lets the user link this shot to an existing storyboard panel in the
  /// same scene, or create a brand-new panel already linked to it. Only
  /// shown once the shot is saved (has an id) since the link lives on the
  /// panel's shotId, which needs a real shot to point at.
  Widget _buildStoryboardSection() {
    final shot = widget.shot;
    if (shot == null) {
      return const Text(
        'Save this shot to link a storyboard panel.',
        style: TextStyle(fontSize: 12, color: Colors.grey),
      );
    }

    final panelsByShotId =
        ref.watch(panelsByShotIdProvider(widget.projectId));
    final panelsByScene = ref.watch(panelsBySceneProvider(widget.projectId));
    final linkedPanels = panelsByShotId[shot.id] ?? const <StoryboardPanel>[];
    final linkedPanel = linkedPanels.isEmpty ? null : linkedPanels.first;
    final candidatePanels =
        panelsByScene[shot.sceneNumber] ?? const <StoryboardPanel>[];
    final linkedIdInScene = (linkedPanel != null &&
            candidatePanels.any((p) => p.id == linkedPanel.id))
        ? linkedPanel.id
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Storyboard Panel',
          style: TextStyle(fontSize: 12, color: Colors.grey),
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ShotReferenceImage(
              storedPath: linkedPanel?.imagePath,
              width: 120,
              height: 68,
              borderRadius: BorderRadius.circular(8),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (candidatePanels.isNotEmpty)
                    DropdownButtonFormField<String?>(
                      value: linkedIdInScene,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Link existing panel',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('None'),
                        ),
                        for (var i = 0; i < candidatePanels.length; i++)
                          DropdownMenuItem<String?>(
                            value: candidatePanels[i].id,
                            child: Text(
                              candidatePanels[i].description.isEmpty
                                  ? 'Panel ${i + 1}'
                                  : candidatePanels[i].description,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (panelId) =>
                          _linkPanel(panelId, candidatePanels, linkedPanel),
                    ),
                  if (candidatePanels.isNotEmpty) const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _createLinkedPanel,
                    icon: const Icon(Icons.add_photo_alternate, size: 12),
                    label: const Text('New Panel'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// Links [panelId] to this shot, unlinking whatever was previously linked.
  Future<void> _linkPanel(
    String? panelId,
    List<StoryboardPanel> candidates,
    StoryboardPanel? previouslyLinked,
  ) async {
    final repository = ref.read(storyboardRepositoryProvider);
    try {
      if (previouslyLinked != null && previouslyLinked.id != panelId) {
        await repository.updatePanel(
          previouslyLinked.copyWith(clearShotId: true),
        );
      }
      if (panelId != null) {
        final panel = candidates.firstWhere((p) => p.id == panelId);
        await repository.updatePanel(
          panel.copyWith(shotId: widget.shot!.id),
        );
      }
    } catch (error) {
      if (mounted) {
        showErrorSnackBar(context, 'Failed to link panel: $error');
      }
    }
  }

  /// Opens the storyboard panel editor pre-linked to this shot.
  Future<void> _createLinkedPanel() async {
    final shot = widget.shot!;
    final saved = await showPanelEditorSheet(
      context,
      projectId: widget.projectId,
      initialScene: shot.sceneNumber,
      initialShotId: shot.id,
    );
    if (saved == true && mounted) {
      showInfoSnackBar(context, 'Storyboard panel linked');
    }
  }

  Future<void> _annotateImage() async {
    final result = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (context) => PaintEditorScreen(
          projectId: widget.projectId,
          imagePath: _imagePath,
        ),
      ),
    );
    if (result != null && mounted) {
      setState(() => _imagePath = result);
    }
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

  Future<void> _pickSuggestedImage() async {
    final relativePath = await showShotImageSuggestionPicker(
      context,
      ref,
      projectId: widget.projectId,
      shotTypeKey: _shotType,
    );
    if (relativePath != null && mounted) {
      setState(() => _imagePath = relativePath);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    setState(() => _saving = true);

    final now = DateTime.now();
    final existing = widget.shot;
    final shot = Shot(
      id: existing?.id ?? '',
      projectId: widget.projectId,
      sceneNumber: _sceneController.text.trim(),
      shotNumber: int.parse(_shotNumberController.text.trim()),
      shotType: _shotType,
      cameraAngle: _cameraAngle,
      cameraMovement: _cameraMovement,
      description: _descriptionController.text.trim(),
      location: _selectedLocation ?? '',
      characters: _selectedCast,
      equipment: existing?.equipment ?? const [],
      estimatedDuration: int.parse(_durationController.text.trim()),
      status: _status,
      referenceImageUrl: _imagePath,
      notes: _notesController.text.trim().isEmpty
          ? null
          : _notesController.text.trim(),
      dayNumber: int.tryParse(_dayController.text.trim()),
      orderIndex: existing?.orderIndex ?? now.microsecondsSinceEpoch,
      priority: existing?.priority,
      customTagValues: _selectedCustomTagValues,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );

    try {
      final repository = ref.read(shotListRepositoryProvider);
      final Shot saved;
      if (existing == null) {
        saved = await repository.createShot(shot);
      } else {
        await repository.updateShot(shot);
        saved = shot;
      }
      if (mounted) {
        widget.onSaved?.call(saved);
      }
    } catch (error) {
      if (mounted) {
        setState(() => _saving = false);
        showErrorSnackBar(context, 'Failed to save shot: $error');
      }
    }
  }
}
