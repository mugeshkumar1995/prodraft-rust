import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/find_replace_text_field.dart';
import '../../data/models/schedule_enums.dart';
import '../../data/models/schedule_strip.dart';
import '../providers/schedule_provider.dart';

/// Opens the add/edit strip dialog. Pass [strip] to edit.
Future<bool?> showStripEditorSheet(
  BuildContext context, {
  required String projectId,
  ScheduleStrip? strip,
  String? dayId,
}) {
  return showDialog<bool>(
    context: context,
    builder: (context) => StripEditorSheet(
      projectId: projectId,
      strip: strip,
      dayId: dayId,
    ),
  );
}

class StripEditorSheet extends ConsumerStatefulWidget {
  final String projectId;
  final ScheduleStrip? strip;
  final String? dayId;

  const StripEditorSheet({
    Key? key,
    required this.projectId,
    this.strip,
    this.dayId,
  }) : super(key: key);

  @override
  ConsumerState<StripEditorSheet> createState() => _StripEditorSheetState();
}

class _StripEditorSheetState extends ConsumerState<StripEditorSheet> {
  late final TextEditingController _sceneController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _minutesController;
  late IntExt _intExt;
  late DayNight _dayNight;
  bool _saving = false;

  bool get _isEditing => widget.strip != null;

  @override
  void initState() {
    super.initState();
    _sceneController =
        TextEditingController(text: widget.strip?.sceneNumber ?? '1');
    _descriptionController =
        TextEditingController(text: widget.strip?.description ?? '');
    _minutesController = TextEditingController(
      text: '${widget.strip?.estimatedMinutes ?? 0}',
    );
    _intExt = widget.strip?.intExt ?? IntExt.interior;
    _dayNight = widget.strip?.dayNight ?? DayNight.day;
  }

  @override
  void dispose() {
    _sceneController.dispose();
    _descriptionController.dispose();
    _minutesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEditing ? 'Edit Strip' : 'Add Strip'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _sceneController,
              decoration: const InputDecoration(labelText: 'Scene'),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<IntExt>(
                    value: _intExt,
                    decoration: const InputDecoration(labelText: 'INT/EXT'),
                    items: IntExt.values
                        .map((v) => DropdownMenuItem(value: v, child: Text(v.label)))
                        .toList(),
                    onChanged: (v) => setState(() => _intExt = v ?? _intExt),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<DayNight>(
                    value: _dayNight,
                    decoration: const InputDecoration(labelText: 'Day/Night'),
                    items: DayNight.values
                        .map((v) => DropdownMenuItem(value: v, child: Text(v.label)))
                        .toList(),
                    onChanged: (v) => setState(() => _dayNight = v ?? _dayNight),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            FindReplaceTextField(
              controller: _descriptionController,
              decoration: const InputDecoration(labelText: 'Description'),
              maxLines: 2,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _minutesController,
              decoration: const InputDecoration(
                labelText: 'Estimated minutes (0 = derive from shots)',
              ),
              keyboardType: TextInputType.number,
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
    final scene = _sceneController.text.trim();
    if (scene.isEmpty) return;

    setState(() => _saving = true);
    final now = DateTime.now();
    final existing = widget.strip;
    final strip = ScheduleStrip(
      id: existing?.id ?? '',
      projectId: widget.projectId,
      dayId: existing?.dayId ?? widget.dayId,
      sceneNumber: scene,
      intExt: _intExt,
      dayNight: _dayNight,
      description: _descriptionController.text.trim(),
      estimatedMinutes: int.tryParse(_minutesController.text.trim()) ?? 0,
      orderIndex: existing?.orderIndex ?? now.microsecondsSinceEpoch,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );

    final repository = ref.read(scheduleRepositoryProvider);
    if (existing == null) {
      await repository.createStrip(strip);
    } else {
      await repository.updateStrip(strip);
    }
    if (mounted) {
      Navigator.pop(context, true);
    }
  }
}
