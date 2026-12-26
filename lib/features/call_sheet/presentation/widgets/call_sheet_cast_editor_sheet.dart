import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/find_replace_text_field.dart';
import '../../../../shared/widgets/time_field.dart';
import '../../../contacts/data/models/contact.dart';
import '../../../contacts/presentation/providers/contact_provider.dart';
import '../../data/models/call_sheet_cast_member.dart';
import '../providers/call_sheet_provider.dart';

/// Opens the add/edit cast-row dialog. Pass [member] to edit an existing row.
Future<bool?> showCallSheetCastEditorSheet(
  BuildContext context, {
  required String projectId,
  required String callSheetId,
  CallSheetCastMember? member,
}) {
  return showDialog<bool>(
    context: context,
    builder: (context) => CallSheetCastEditorSheet(
      projectId: projectId,
      callSheetId: callSheetId,
      member: member,
    ),
  );
}

class CallSheetCastEditorSheet extends ConsumerStatefulWidget {
  final String projectId;
  final String callSheetId;
  final CallSheetCastMember? member;

  const CallSheetCastEditorSheet({
    Key? key,
    required this.projectId,
    required this.callSheetId,
    this.member,
  }) : super(key: key);

  @override
  ConsumerState<CallSheetCastEditorSheet> createState() =>
      _CallSheetCastEditorSheetState();
}

class _CallSheetCastEditorSheetState
    extends ConsumerState<CallSheetCastEditorSheet> {
  late final TextEditingController _castNameController;
  late final TextEditingController _characterController;
  late final TextEditingController _callTimeController;
  late final TextEditingController _instructionsController;
  bool _saving = false;

  bool get _isEditing => widget.member != null;

  @override
  void initState() {
    super.initState();
    final member = widget.member;
    _castNameController = TextEditingController(text: member?.castName ?? '');
    _characterController = TextEditingController(text: member?.character ?? '');
    _callTimeController = TextEditingController(text: member?.callTime ?? '');
    _instructionsController =
        TextEditingController(text: member?.specialInstructions ?? '');
  }

  @override
  void dispose() {
    _castNameController.dispose();
    _characterController.dispose();
    _callTimeController.dispose();
    _instructionsController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEditing ? 'Edit Cast Member' : 'Add Cast Member'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildContactPicker(),
            FindReplaceTextField(
              controller: _castNameController,
              decoration: const InputDecoration(labelText: 'Cast'),
            ),
            const SizedBox(height: 12),
            FindReplaceTextField(
              controller: _characterController,
              decoration: const InputDecoration(labelText: 'Character'),
            ),
            const SizedBox(height: 12),
            TimeField(
              controller: _callTimeController,
              label: 'Call time',
            ),
            const SizedBox(height: 12),
            FindReplaceTextField(
              controller: _instructionsController,
              decoration: const InputDecoration(labelText: 'Special instructions'),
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

  /// Dropdown of cast contacts that pre-fills the name/character fields;
  /// hidden when the project has no cast contacts yet.
  Widget _buildContactPicker() {
    final cast = ref.watch(castContactsProvider(widget.projectId));
    if (cast.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DropdownButtonFormField<Contact>(
        decoration: const InputDecoration(
          labelText: 'Fill from Contacts',
          prefixIcon: Icon(Icons.contacts_outlined, size: 12),
        ),
        items: [
          for (final contact in cast)
            DropdownMenuItem(
              value: contact,
              child: Text(
                contact.role.isEmpty
                    ? contact.name
                    : '${contact.name} — ${contact.role}',
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: (contact) {
          if (contact == null) return;
          setState(() {
            _castNameController.text = contact.name;
            if (contact.role.isNotEmpty) {
              _characterController.text = contact.role;
            }
          });
        },
      ),
    );
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final now = DateTime.now();
    final existing = widget.member;
    final member = CallSheetCastMember(
      id: existing?.id ?? '',
      callSheetId: widget.callSheetId,
      projectId: widget.projectId,
      castName: _castNameController.text.trim(),
      character: _characterController.text.trim(),
      callTime: _callTimeController.text.trim(),
      specialInstructions: _instructionsController.text.trim(),
      orderIndex: existing?.orderIndex ?? now.microsecondsSinceEpoch,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );

    final repository = ref.read(callSheetRepositoryProvider);
    if (existing == null) {
      await repository.createCastMember(member);
    } else {
      await repository.updateCastMember(member);
    }
    if (mounted) {
      Navigator.pop(context, true);
    }
  }
}
