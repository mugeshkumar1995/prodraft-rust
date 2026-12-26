import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/date_field.dart';
import '../../../../shared/widgets/find_replace_text_field.dart';
import '../../../../shared/widgets/location_field.dart';
import '../../../../shared/widgets/time_field.dart';
import '../../data/models/schedule_day.dart';
import '../providers/schedule_provider.dart';

/// Opens the add/edit day dialog. Pass [day] to edit an existing day.
Future<bool?> showDayEditorSheet(
  BuildContext context, {
  required String projectId,
  ScheduleDay? day,
  int? nextDayNumber,
}) {
  return showDialog<bool>(
    context: context,
    builder: (context) => DayEditorSheet(
      projectId: projectId,
      day: day,
      nextDayNumber: nextDayNumber,
    ),
  );
}

class DayEditorSheet extends ConsumerStatefulWidget {
  final String projectId;
  final ScheduleDay? day;
  final int? nextDayNumber;

  const DayEditorSheet({
    Key? key,
    required this.projectId,
    this.day,
    this.nextDayNumber,
  }) : super(key: key);

  @override
  ConsumerState<DayEditorSheet> createState() => _DayEditorSheetState();
}

class _DayEditorSheetState extends ConsumerState<DayEditorSheet> {
  late final TextEditingController _callTimeController;
  late final TextEditingController _locationController;
  late final TextEditingController _notesController;
  DateTime? _date;
  bool _saving = false;

  bool get _isEditing => widget.day != null;

  @override
  void initState() {
    super.initState();
    _callTimeController = TextEditingController(text: widget.day?.callTime ?? '');
    _locationController = TextEditingController(text: widget.day?.location ?? '');
    _notesController = TextEditingController(text: widget.day?.notes ?? '');
    _date = widget.day?.date;
  }

  @override
  void dispose() {
    _callTimeController.dispose();
    _locationController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dayNumber = widget.day?.dayNumber ?? widget.nextDayNumber ?? 1;

    return AlertDialog(
      title: Text(_isEditing ? 'Edit Day $dayNumber' : 'Add Shoot Day'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DateField(
              value: _date,
              label: 'Date',
              onChanged: (date) => setState(() => _date = date),
            ),
            const SizedBox(height: 12),
            TimeField(
              controller: _callTimeController,
              label: 'Call time',
            ),
            const SizedBox(height: 12),
            LocationField(
              controller: _locationController,
              label: 'Location',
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

  Future<void> _save() async {
    setState(() => _saving = true);
    final now = DateTime.now();
    final existing = widget.day;
    final day = ScheduleDay(
      id: existing?.id ?? '',
      projectId: widget.projectId,
      dayNumber: existing?.dayNumber ?? widget.nextDayNumber ?? 1,
      date: _date,
      callTime: _callTimeController.text.trim().isEmpty
          ? null
          : _callTimeController.text.trim(),
      location: _locationController.text.trim(),
      notes: _notesController.text.trim(),
      orderIndex: existing?.orderIndex ?? now.microsecondsSinceEpoch,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );

    final repository = ref.read(scheduleRepositoryProvider);
    if (existing == null) {
      await repository.createDay(day);
    } else {
      await repository.updateDay(day);
    }
    if (mounted) {
      Navigator.pop(context, true);
    }
  }
}
