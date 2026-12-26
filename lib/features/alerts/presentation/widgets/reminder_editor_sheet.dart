import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/date_field.dart';
import '../../../../shared/widgets/find_replace_text_field.dart';
import '../../data/models/reminder.dart';
import '../providers/alerts_provider.dart';

/// Opens the add/edit reminder dialog. Pass [reminder] to edit an existing
/// one.
Future<bool?> showReminderEditorSheet(
  BuildContext context, {
  required String projectId,
  Reminder? reminder,
}) {
  return showDialog<bool>(
    context: context,
    builder: (context) => ReminderEditorSheet(
      projectId: projectId,
      reminder: reminder,
    ),
  );
}

class ReminderEditorSheet extends ConsumerStatefulWidget {
  final String projectId;
  final Reminder? reminder;

  const ReminderEditorSheet({
    Key? key,
    required this.projectId,
    this.reminder,
  }) : super(key: key);

  @override
  ConsumerState<ReminderEditorSheet> createState() =>
      _ReminderEditorSheetState();
}

class _ReminderEditorSheetState extends ConsumerState<ReminderEditorSheet> {
  late final TextEditingController _titleController;
  late final TextEditingController _notesController;
  DateTime? _dueDate;
  bool _saving = false;

  bool get _isEditing => widget.reminder != null;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.reminder?.title ?? '');
    _notesController = TextEditingController(text: widget.reminder?.notes ?? '');
    _dueDate = widget.reminder?.dueDate;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEditing ? 'Edit Reminder' : 'Add Reminder'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FindReplaceTextField(
              controller: _titleController,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Reminder',
                hintText: 'Return rented lenses, confirm permit...',
              ),
            ),
            const SizedBox(height: 12),
            DateField(
              value: _dueDate,
              label: 'Due date',
              onChanged: (date) => setState(() => _dueDate = date),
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
    final title = _titleController.text.trim();
    if (title.isEmpty) return;

    setState(() => _saving = true);
    final now = DateTime.now();
    final existing = widget.reminder;
    final reminder = Reminder(
      id: existing?.id ?? '',
      projectId: widget.projectId,
      title: title,
      dueDate: _dueDate,
      notes: _notesController.text.trim(),
      done: existing?.done ?? false,
      orderIndex: existing?.orderIndex ?? now.microsecondsSinceEpoch,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );

    final repository = ref.read(reminderRepositoryProvider);
    if (existing == null) {
      await repository.createReminder(reminder);
    } else {
      await repository.updateReminder(reminder);
    }
    if (mounted) {
      Navigator.pop(context, true);
    }
  }
}
