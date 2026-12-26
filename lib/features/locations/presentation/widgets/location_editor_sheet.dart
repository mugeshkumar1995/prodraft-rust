import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/date_field.dart';
import '../../../../shared/widgets/find_replace_text_field.dart';
import '../../../../shared/widgets/location_field.dart';
import '../../../tags/presentation/providers/tag_providers.dart';
import '../../data/models/location.dart';
import '../providers/location_provider.dart';

/// Opens the add/edit location dialog. Pass [location] to edit an existing
/// one.
Future<bool?> showLocationEditorSheet(
  BuildContext context, {
  required String projectId,
  Location? location,
}) {
  return showDialog<bool>(
    context: context,
    builder: (context) => LocationEditorSheet(
      projectId: projectId,
      location: location,
    ),
  );
}

class LocationEditorSheet extends ConsumerStatefulWidget {
  final String projectId;
  final Location? location;

  const LocationEditorSheet({
    Key? key,
    required this.projectId,
    this.location,
  }) : super(key: key);

  @override
  ConsumerState<LocationEditorSheet> createState() =>
      _LocationEditorSheetState();
}

class _LocationEditorSheetState extends ConsumerState<LocationEditorSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _addressController;
  late final TextEditingController _notesController;
  late PermitStatus _permitStatus;
  DateTime? _permitExpiresAt;
  bool _saving = false;

  bool get _isEditing => widget.location != null;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.location?.name ?? '');
    _addressController =
        TextEditingController(text: widget.location?.address ?? '');
    _notesController =
        TextEditingController(text: widget.location?.notes ?? '');
    _permitStatus = widget.location?.permitStatus ?? PermitStatus.none;
    _permitExpiresAt = widget.location?.permitExpiresAt;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _addressController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEditing ? 'Edit Location' : 'Add Location'),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FindReplaceTextField(
              controller: _nameController,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Name',
                hintText: 'Warehouse, Diner, Rooftop...',
              ),
            ),
            const SizedBox(height: 12),
            LocationField(
              controller: _addressController,
              label: 'Address',
              queryBuilder: () => _nameController.text,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<PermitStatus>(
              value: _permitStatus,
              decoration: const InputDecoration(labelText: 'Permit status'),
              items: const [
                DropdownMenuItem(
                    value: PermitStatus.none, child: Text('No permit needed')),
                DropdownMenuItem(
                    value: PermitStatus.pending, child: Text('Pending')),
                DropdownMenuItem(
                    value: PermitStatus.approved, child: Text('Approved')),
              ],
              onChanged: (status) {
                if (status != null) {
                  setState(() => _permitStatus = status);
                }
              },
            ),
            if (_permitStatus != PermitStatus.none) ...[
              const SizedBox(height: 12),
              DateField(
                value: _permitExpiresAt,
                label: 'Permit expires',
                onChanged: (date) => setState(() => _permitExpiresAt = date),
              ),
            ],
            const SizedBox(height: 12),
            FindReplaceTextField(
              controller: _notesController,
              decoration: const InputDecoration(
                labelText: 'Notes',
                hintText: 'Parking, power, sound issues, contact person...',
              ),
              maxLines: 3,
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
    final name = _nameController.text.trim();
    if (name.isEmpty) return;

    setState(() => _saving = true);
    final now = DateTime.now();
    final existing = widget.location;
    final location = Location(
      id: existing?.id ?? '',
      projectId: widget.projectId,
      name: name,
      address: _addressController.text.trim(),
      permitStatus: _permitStatus,
      permitExpiresAt:
          _permitStatus == PermitStatus.none ? null : _permitExpiresAt,
      notes: _notesController.text.trim(),
      orderIndex: existing?.orderIndex ?? now.microsecondsSinceEpoch,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );

    final repository = ref.read(locationRepositoryProvider);
    if (existing == null) {
      await repository.createLocation(location);
      await _syncToLocationTagList(name);
    } else {
      await repository.updateLocation(location);
    }
    if (mounted) {
      Navigator.pop(context, true);
    }
  }

  /// Adds the new location's name to the shot Location master list (if not
  /// already there) so it becomes selectable on shots and the schedule.
  Future<void> _syncToLocationTagList(String name) async {
    final category = ref.read(locationCategoryProvider(widget.projectId));
    if (category == null) return;
    final values = ref.read(locationTagValuesProvider(widget.projectId));
    final exists = values.any(
      (value) => value.name.toLowerCase() == name.toLowerCase(),
    );
    if (exists) return;
    await ref
        .read(tagRepositoryProvider)
        .createValue(category.id, widget.projectId, name);
  }
}
