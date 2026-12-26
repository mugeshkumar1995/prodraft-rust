import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/find_replace_text_field.dart';
import '../../../schedule/data/models/schedule_day.dart';
import '../../../schedule/presentation/providers/schedule_provider.dart';
import '../../data/models/equipment_item.dart';
import '../providers/equipment_provider.dart';

/// Opens the add/edit equipment item dialog. Pass [item] to edit an
/// existing one; [initialDayId] pre-selects the day when adding.
Future<bool?> showEquipmentItemEditorSheet(
  BuildContext context, {
  required String projectId,
  EquipmentItem? item,
  String? initialDayId,
}) {
  return showDialog<bool>(
    context: context,
    builder: (context) => EquipmentItemEditorSheet(
      projectId: projectId,
      item: item,
      initialDayId: initialDayId,
    ),
  );
}

class EquipmentItemEditorSheet extends ConsumerStatefulWidget {
  final String projectId;
  final EquipmentItem? item;
  final String? initialDayId;

  const EquipmentItemEditorSheet({
    Key? key,
    required this.projectId,
    this.item,
    this.initialDayId,
  }) : super(key: key);

  @override
  ConsumerState<EquipmentItemEditorSheet> createState() =>
      _EquipmentItemEditorSheetState();
}

class _EquipmentItemEditorSheetState
    extends ConsumerState<EquipmentItemEditorSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _notesController;
  String? _dayId;
  bool _saving = false;

  bool get _isEditing => widget.item != null;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.item?.name ?? '');
    _notesController = TextEditingController(text: widget.item?.notes ?? '');
    _dayId = widget.item?.dayId ?? widget.initialDayId;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final days =
        ref.watch(scheduleDaysProvider(widget.projectId)).valueOrNull ?? [];
    // If the item points at a deleted day, fall back to General so the
    // dropdown doesn't assert on a missing value.
    final dayIds = days.map((d) => d.id).toSet();
    final selectedDayId = dayIds.contains(_dayId) ? _dayId : null;

    return AlertDialog(
      title: Text(_isEditing ? 'Edit Item' : 'Add Item'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FindReplaceTextField(
              controller: _nameController,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Item',
                hintText: 'Camera body, tripod, LED panel...',
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              value: selectedDayId,
              decoration: const InputDecoration(labelText: 'Shoot day'),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('General (no specific day)'),
                ),
                for (final day in days)
                  DropdownMenuItem<String?>(
                    value: day.id,
                    child: Text(_dayLabel(day)),
                  ),
              ],
              onChanged: (dayId) => setState(() => _dayId = dayId),
            ),
            const SizedBox(height: 12),
            FindReplaceTextField(
              controller: _notesController,
              decoration: const InputDecoration(labelText: 'Notes'),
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

  String _dayLabel(ScheduleDay day) {
    if (day.location.isNotEmpty) {
      return 'Day ${day.dayNumber} — ${day.location}';
    }
    return 'Day ${day.dayNumber}';
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;

    setState(() => _saving = true);
    final now = DateTime.now();
    final existing = widget.item;
    final item = EquipmentItem(
      id: existing?.id ?? '',
      projectId: widget.projectId,
      dayId: _dayId,
      name: name,
      checked: existing?.checked ?? false,
      notes: _notesController.text.trim(),
      orderIndex: existing?.orderIndex ?? now.microsecondsSinceEpoch,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );

    final repository = ref.read(equipmentRepositoryProvider);
    if (existing == null) {
      await repository.createItem(item);
    } else {
      await repository.updateItem(item);
    }
    if (mounted) {
      Navigator.pop(context, true);
    }
  }
}
