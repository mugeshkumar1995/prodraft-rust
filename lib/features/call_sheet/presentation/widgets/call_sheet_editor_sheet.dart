import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/date_field.dart';
import '../../../../shared/widgets/find_replace_text_field.dart';
import '../../../../shared/widgets/location_field.dart';
import '../../../../shared/widgets/time_field.dart';
import '../../data/models/call_sheet.dart';
import '../providers/call_sheet_provider.dart';

/// Opens the add/edit call sheet dialog. Pass [sheet] to edit an existing one.
Future<bool?> showCallSheetEditorSheet(
  BuildContext context, {
  required String projectId,
  CallSheet? sheet,
  int? nextDayNumber,
}) {
  return showDialog<bool>(
    context: context,
    builder: (context) => CallSheetEditorSheet(
      projectId: projectId,
      sheet: sheet,
      nextDayNumber: nextDayNumber,
    ),
  );
}

class CallSheetEditorSheet extends ConsumerStatefulWidget {
  final String projectId;
  final CallSheet? sheet;
  final int? nextDayNumber;

  const CallSheetEditorSheet({
    Key? key,
    required this.projectId,
    this.sheet,
    this.nextDayNumber,
  }) : super(key: key);

  @override
  ConsumerState<CallSheetEditorSheet> createState() =>
      _CallSheetEditorSheetState();
}

class _CallSheetEditorSheetState extends ConsumerState<CallSheetEditorSheet> {
  late final TextEditingController _callTimeController;
  late final TextEditingController _locationController;
  late final TextEditingController _locationNotesController;
  late final TextEditingController _breakfastController;
  late final TextEditingController _lunchController;
  late final TextEditingController _sunriseController;
  late final TextEditingController _sunsetController;
  late final TextEditingController _weatherController;
  late final TextEditingController _hospitalController;
  late final TextEditingController _notesController;
  DateTime? _date;
  bool _saving = false;

  bool get _isEditing => widget.sheet != null;

  @override
  void initState() {
    super.initState();
    final sheet = widget.sheet;
    _callTimeController =
        TextEditingController(text: sheet?.generalCallTime ?? '');
    _locationController = TextEditingController(text: sheet?.location ?? '');
    _locationNotesController =
        TextEditingController(text: sheet?.locationNotes ?? '');
    _breakfastController = TextEditingController(text: sheet?.breakfast ?? '');
    _lunchController = TextEditingController(text: sheet?.lunch ?? '');
    _sunriseController = TextEditingController(text: sheet?.sunrise ?? '');
    _sunsetController = TextEditingController(text: sheet?.sunset ?? '');
    _weatherController = TextEditingController(text: sheet?.weather ?? '');
    _hospitalController =
        TextEditingController(text: sheet?.nearestHospital ?? '');
    _notesController = TextEditingController(text: sheet?.notes ?? '');
    _date = sheet?.date;
  }

  @override
  void dispose() {
    _callTimeController.dispose();
    _locationController.dispose();
    _locationNotesController.dispose();
    _breakfastController.dispose();
    _lunchController.dispose();
    _sunriseController.dispose();
    _sunsetController.dispose();
    _weatherController.dispose();
    _hospitalController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dayNumber = widget.sheet?.dayNumber ?? widget.nextDayNumber ?? 1;

    return AlertDialog(
      title: Text(_isEditing ? 'Edit Day $dayNumber Call Sheet' : 'Add Call Sheet'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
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
                label: 'General crew call time',
              ),
              const SizedBox(height: 12),
              LocationField(
                controller: _locationController,
                label: 'Location',
              ),
              const SizedBox(height: 12),
              FindReplaceTextField(
                controller: _locationNotesController,
                decoration: const InputDecoration(labelText: 'Location notes / parking'),
                maxLines: 2,
              ),
              const SizedBox(height: 16),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text('Meals & Weather',
                    style: TextStyle(fontWeight: FontWeight.normal, fontSize: 12)),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _breakfastController,
                      decoration: const InputDecoration(labelText: 'Breakfast'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _lunchController,
                      decoration: const InputDecoration(labelText: 'Lunch'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TimeField(
                      controller: _sunriseController,
                      label: 'Sunrise',
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TimeField(
                      controller: _sunsetController,
                      label: 'Sunset',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _weatherController,
                decoration: const InputDecoration(labelText: 'Weather'),
              ),
              const SizedBox(height: 12),
              FindReplaceTextField(
                controller: _hospitalController,
                decoration: const InputDecoration(labelText: 'Nearest hospital'),
                maxLines: 2,
              ),
              const SizedBox(height: 16),
              FindReplaceTextField(
                controller: _notesController,
                decoration: const InputDecoration(labelText: 'Production notes'),
                maxLines: 3,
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

  Future<void> _save() async {
    setState(() => _saving = true);
    final now = DateTime.now();
    final existing = widget.sheet;
    final sheet = CallSheet(
      id: existing?.id ?? '',
      projectId: widget.projectId,
      dayNumber: existing?.dayNumber ?? widget.nextDayNumber ?? 1,
      date: _date,
      generalCallTime: _callTimeController.text.trim().isEmpty
          ? null
          : _callTimeController.text.trim(),
      location: _locationController.text.trim(),
      locationNotes: _locationNotesController.text.trim(),
      breakfast: _breakfastController.text.trim(),
      lunch: _lunchController.text.trim(),
      sunrise: _sunriseController.text.trim(),
      sunset: _sunsetController.text.trim(),
      weather: _weatherController.text.trim(),
      nearestHospital: _hospitalController.text.trim(),
      notes: _notesController.text.trim(),
      orderIndex: existing?.orderIndex ?? now.microsecondsSinceEpoch,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );

    final repository = ref.read(callSheetRepositoryProvider);
    if (existing == null) {
      await repository.createCallSheet(sheet);
    } else {
      await repository.updateCallSheet(sheet);
    }
    if (mounted) {
      Navigator.pop(context, true);
    }
  }
}
