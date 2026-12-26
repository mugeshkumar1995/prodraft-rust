import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../shared/widgets/find_replace_text_field.dart';
import '../../data/models/contact.dart';
import '../providers/contact_provider.dart';

/// Opens the add/edit contact dialog. Pass [contact] to edit an existing
/// one; [initialType] pre-selects Cast/Crew when adding.
Future<bool?> showContactEditorSheet(
  BuildContext context, {
  required String projectId,
  Contact? contact,
  ContactType initialType = ContactType.cast,
}) {
  return showDialog<bool>(
    context: context,
    builder: (context) => ContactEditorSheet(
      projectId: projectId,
      contact: contact,
      initialType: initialType,
    ),
  );
}

class ContactEditorSheet extends ConsumerStatefulWidget {
  final String projectId;
  final Contact? contact;
  final ContactType initialType;

  const ContactEditorSheet({
    Key? key,
    required this.projectId,
    this.contact,
    this.initialType = ContactType.cast,
  }) : super(key: key);

  @override
  ConsumerState<ContactEditorSheet> createState() =>
      _ContactEditorSheetState();
}

class _ContactEditorSheetState extends ConsumerState<ContactEditorSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _roleController;
  late final TextEditingController _phoneController;
  late final TextEditingController _emailController;
  late final TextEditingController _emergencyNameController;
  late final TextEditingController _emergencyPhoneController;
  late final TextEditingController _notesController;
  late ContactType _type;
  late List<DateTime> _unavailableDates;
  bool _saving = false;

  bool get _isEditing => widget.contact != null;

  @override
  void initState() {
    super.initState();
    final contact = widget.contact;
    _nameController = TextEditingController(text: contact?.name ?? '');
    _roleController = TextEditingController(text: contact?.role ?? '');
    _phoneController = TextEditingController(text: contact?.phone ?? '');
    _emailController = TextEditingController(text: contact?.email ?? '');
    _emergencyNameController =
        TextEditingController(text: contact?.emergencyName ?? '');
    _emergencyPhoneController =
        TextEditingController(text: contact?.emergencyPhone ?? '');
    _notesController = TextEditingController(text: contact?.notes ?? '');
    _type = contact?.type ?? widget.initialType;
    _unavailableDates = [...?contact?.unavailableDates];
  }

  @override
  void dispose() {
    _nameController.dispose();
    _roleController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _emergencyNameController.dispose();
    _emergencyPhoneController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEditing ? 'Edit Contact' : 'Add Contact'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SegmentedButton<ContactType>(
                segments: const [
                  ButtonSegment(
                    value: ContactType.cast,
                    label: Text('Cast'),
                    icon: Icon(Icons.theater_comedy_outlined, size: 12),
                  ),
                  ButtonSegment(
                    value: ContactType.crew,
                    label: Text('Crew'),
                    icon: Icon(Icons.engineering_outlined, size: 12),
                  ),
                ],
                selected: {_type},
                onSelectionChanged: (selection) =>
                    setState(() => _type = selection.first),
              ),
              const SizedBox(height: 14),
              FindReplaceTextField(
                controller: _nameController,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              const SizedBox(height: 12),
              FindReplaceTextField(
                controller: _roleController,
                decoration: InputDecoration(
                  labelText:
                      _type == ContactType.cast ? 'Character' : 'Position',
                  hintText: _type == ContactType.cast
                      ? 'e.g. Detective Miller'
                      : 'e.g. Gaffer',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(labelText: 'Phone'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(labelText: 'Email'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _emergencyNameController,
                      decoration: const InputDecoration(
                          labelText: 'Emergency contact'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _emergencyPhoneController,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                          labelText: 'Emergency phone'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              FindReplaceTextField(
                controller: _notesController,
                decoration: const InputDecoration(labelText: 'Notes'),
                maxLines: 2,
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Text(
                    'Unavailable dates',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.normal,
                      color: Theme.of(context).hintColor,
                    ),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: _addUnavailableDate,
                    icon: const Icon(Icons.event_busy_outlined, size: 12),
                    label: const Text('Add date'),
                  ),
                ],
              ),
              if (_unavailableDates.isEmpty)
                Text(
                  'None — this person is treated as available on every '
                  'scheduled day.',
                  style: TextStyle(
                      fontSize: 12, color: Theme.of(context).hintColor),
                )
              else
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final date in _unavailableDates)
                      InputChip(
                        label: Text(DateFormat.yMMMd().format(date)),
                        labelStyle: const TextStyle(fontSize: 12),
                        visualDensity: VisualDensity.compact,
                        onDeleted: () =>
                            setState(() => _unavailableDates.remove(date)),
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

  Future<void> _addUnavailableDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now.add(const Duration(days: 730)),
    );
    if (picked == null) return;
    final day = DateTime(picked.year, picked.month, picked.day);
    if (_unavailableDates.contains(day)) return;
    setState(() {
      _unavailableDates
        ..add(day)
        ..sort();
    });
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;

    setState(() => _saving = true);
    final now = DateTime.now();
    final existing = widget.contact;
    final contact = Contact(
      id: existing?.id ?? '',
      projectId: widget.projectId,
      name: name,
      type: _type,
      role: _roleController.text.trim(),
      phone: _phoneController.text.trim(),
      email: _emailController.text.trim(),
      emergencyName: _emergencyNameController.text.trim(),
      emergencyPhone: _emergencyPhoneController.text.trim(),
      notes: _notesController.text.trim(),
      unavailableDates: _unavailableDates,
      orderIndex: existing?.orderIndex ?? now.microsecondsSinceEpoch,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );

    final repository = ref.read(contactRepositoryProvider);
    if (existing == null) {
      await repository.createContact(contact);
    } else {
      await repository.updateContact(contact);
    }
    if (mounted) {
      Navigator.pop(context, true);
    }
  }
}
