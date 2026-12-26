import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/find_replace_text_field.dart';
import '../../../../shared/widgets/time_field.dart';
import '../../../contacts/data/models/contact.dart';
import '../../../contacts/presentation/providers/contact_provider.dart';
import '../../data/models/call_sheet_crew_member.dart';
import '../providers/call_sheet_provider.dart';

/// Opens the add/edit crew-row dialog. Pass [member] to edit an existing row.
Future<bool?> showCallSheetCrewEditorSheet(
  BuildContext context, {
  required String projectId,
  required String callSheetId,
  CallSheetCrewMember? member,
}) {
  return showDialog<bool>(
    context: context,
    builder: (context) => CallSheetCrewEditorSheet(
      projectId: projectId,
      callSheetId: callSheetId,
      member: member,
    ),
  );
}

class CallSheetCrewEditorSheet extends ConsumerStatefulWidget {
  final String projectId;
  final String callSheetId;
  final CallSheetCrewMember? member;

  const CallSheetCrewEditorSheet({
    Key? key,
    required this.projectId,
    required this.callSheetId,
    this.member,
  }) : super(key: key);

  @override
  ConsumerState<CallSheetCrewEditorSheet> createState() =>
      _CallSheetCrewEditorSheetState();
}

class _CallSheetCrewEditorSheetState
    extends ConsumerState<CallSheetCrewEditorSheet> {
  late final TextEditingController _positionController;
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _emailController;
  late final TextEditingController _callTimeController;
  bool _saving = false;

  bool get _isEditing => widget.member != null;

  @override
  void initState() {
    super.initState();
    final member = widget.member;
    _positionController = TextEditingController(text: member?.position ?? '');
    _nameController = TextEditingController(text: member?.name ?? '');
    _phoneController = TextEditingController(text: member?.phone ?? '');
    _emailController = TextEditingController(text: member?.email ?? '');
    _callTimeController = TextEditingController(text: member?.callTime ?? '');
  }

  @override
  void dispose() {
    _positionController.dispose();
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _callTimeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEditing ? 'Edit Crew Member' : 'Add Crew Member'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildContactPicker(),
            FindReplaceTextField(
              controller: _positionController,
              decoration: const InputDecoration(labelText: 'Position'),
            ),
            const SizedBox(height: 12),
            FindReplaceTextField(
              controller: _nameController,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _phoneController,
              decoration: const InputDecoration(labelText: 'Phone'),
              keyboardType: TextInputType.phone,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _emailController,
              decoration: const InputDecoration(labelText: 'Email'),
              keyboardType: TextInputType.emailAddress,
            ),
            const SizedBox(height: 12),
            TimeField(
              controller: _callTimeController,
              label: 'Call time',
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

  /// Dropdown of crew contacts that pre-fills position/name/phone/email;
  /// hidden when the project has no crew contacts yet.
  Widget _buildContactPicker() {
    final crew = ref.watch(crewContactsProvider(widget.projectId));
    if (crew.isEmpty) {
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
          for (final contact in crew)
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
            _nameController.text = contact.name;
            if (contact.role.isNotEmpty) {
              _positionController.text = contact.role;
            }
            if (contact.phone.isNotEmpty) {
              _phoneController.text = contact.phone;
            }
            if (contact.email.isNotEmpty) {
              _emailController.text = contact.email;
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
    final member = CallSheetCrewMember(
      id: existing?.id ?? '',
      callSheetId: widget.callSheetId,
      projectId: widget.projectId,
      position: _positionController.text.trim(),
      name: _nameController.text.trim(),
      phone: _phoneController.text.trim(),
      email: _emailController.text.trim(),
      callTime: _callTimeController.text.trim(),
      orderIndex: existing?.orderIndex ?? now.microsecondsSinceEpoch,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );

    final repository = ref.read(callSheetRepositoryProvider);
    if (existing == null) {
      await repository.createCrewMember(member);
    } else {
      await repository.updateCrewMember(member);
    }
    if (mounted) {
      Navigator.pop(context, true);
    }
  }
}
