import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../config/app_theme.dart';
import '../../../../core/pdf/pdf_export_service.dart';
import '../../../../core/pdf/pdf_preview_screen.dart';
import '../../../../shared/utils/snackbar.dart';
import '../../../../shared/widgets/empty_state.dart';
import '../../../project/presentation/providers/project_provider.dart';
import '../../data/models/contact.dart';
import '../../services/contact_sheet_pdf_exporter.dart';
import '../providers/contact_provider.dart';
import '../widgets/contact_editor_sheet.dart';

/// Contacts tab: the project's cast & crew directory with phone numbers,
/// emails, and emergency contacts.
class ContactsTab extends ConsumerWidget {
  final String projectId;

  const ContactsTab({Key? key, required this.projectId}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notion = context.notion;
    final contactsAsync = ref.watch(contactsProvider(projectId));
    final cast = ref.watch(castContactsProvider(projectId));
    final crew = ref.watch(crewContactsProvider(projectId));

    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
            child: Row(
              children: [
                const Text(
                  'Contacts',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.normal),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: () => showContactEditorSheet(
                    context,
                    projectId: projectId,
                  ),
                  icon: const Icon(Icons.person_add_outlined, size: 12),
                  label: const Text('Add Contact'),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh),
                  tooltip: 'Refresh',
                  onPressed: () => _refresh(context, ref),
                ),
                IconButton(
                  icon: const Icon(Icons.picture_as_pdf),
                  tooltip: 'Share Contact Sheet PDF',
                  onPressed: (cast.isEmpty && crew.isEmpty)
                      ? null
                      : () => _exportPdf(context, ref, cast, crew),
                ),
              ],
            ),
          ),
          Expanded(
            child: contactsAsync.when(
              data: (contacts) => contacts.isEmpty
                  ? EmptyState(
                      icon: Icons.contacts_outlined,
                      title: 'No contacts yet',
                      message:
                          'Add cast and crew with phone numbers, emails, and '
                          'emergency contacts. Call sheets can auto-fill from '
                          'this list.',
                      actionLabel: 'Add Contact',
                      onAction: () => showContactEditorSheet(
                        context,
                        projectId: projectId,
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      children: [
                        if (cast.isNotEmpty)
                          _ContactSection(
                            projectId: projectId,
                            title: 'Cast',
                            type: ContactType.cast,
                            contacts: cast,
                            notion: notion,
                          ),
                        if (crew.isNotEmpty)
                          _ContactSection(
                            projectId: projectId,
                            title: 'Crew',
                            type: ContactType.crew,
                            contacts: crew,
                            notion: notion,
                          ),
                      ],
                    ),
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(child: Text('Error: $err')),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _refresh(BuildContext context, WidgetRef ref) async {
    await ref.read(contactRepositoryProvider).refresh(projectId);
    if (context.mounted) {
      showInfoSnackBar(context, 'Contacts refreshed');
    }
  }

  Future<void> _exportPdf(
    BuildContext context,
    WidgetRef ref,
    List<Contact> cast,
    List<Contact> crew,
  ) async {
    final project = ref.read(projectProvider(projectId));
    if (project == null) return;

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PdfPreviewScreen(
          title: 'Contact Sheet PDF',
          filename: PdfExportService.safeFilename(project.name, 'contacts'),
          buildPdf: (format) => ContactSheetPdfExporter.build(
            projectName: project.name,
            cast: cast,
            crew: crew,
          ),
        ),
      ),
    );
  }
}

class _ContactSection extends ConsumerWidget {
  final String projectId;
  final String title;
  final ContactType type;
  final List<Contact> contacts;
  final NotionColors notion;

  const _ContactSection({
    required this.projectId,
    required this.title,
    required this.type,
    required this.contacts,
    required this.notion,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 8),
          child: Row(
            children: [
              Text(
                title,
                style:
                    const TextStyle(fontSize: 12, fontWeight: FontWeight.normal),
              ),
              const SizedBox(width: 8),
              Text(
                '${contacts.length}',
                style: TextStyle(fontSize: 12, color: notion.faint),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: () => showContactEditorSheet(
                  context,
                  projectId: projectId,
                  initialType: type,
                ),
                icon: const Icon(Icons.add, size: 12),
                label: Text('Add ${type == ContactType.cast ? 'Cast' : 'Crew'}'),
              ),
            ],
          ),
        ),
        Container(
          decoration: BoxDecoration(
            border: Border.all(color: notion.border),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Column(
            children: [
              for (final contact in contacts)
                _ContactRow(
                  projectId: projectId,
                  contact: contact,
                  notion: notion,
                  showDivider: contact != contacts.last,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ContactRow extends ConsumerWidget {
  final String projectId;
  final Contact contact;
  final NotionColors notion;
  final bool showDivider;

  const _ContactRow({
    required this.projectId,
    required this.contact,
    required this.notion,
    required this.showDivider,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final details = [
      if (contact.role.isNotEmpty) contact.role,
      if (contact.phone.isNotEmpty) contact.phone,
      if (contact.email.isNotEmpty) contact.email,
    ].join('  ·  ');

    return InkWell(
      onTap: () => showContactEditorSheet(
        context,
        projectId: projectId,
        contact: contact,
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          border: showDivider
              ? Border(bottom: BorderSide(color: notion.border))
              : null,
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 14,
              backgroundColor: notion.accentSoft,
              child: Text(
                contact.name.isNotEmpty ? contact.name[0].toUpperCase() : '?',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.normal,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    contact.name,
                    style: const TextStyle(
                        fontWeight: FontWeight.normal, fontSize: 12),
                  ),
                  if (details.isNotEmpty)
                    Text(
                      details,
                      style: TextStyle(fontSize: 12, color: notion.muted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            if (contact.unavailableDates.isNotEmpty) ...[
              Tooltip(
                message: 'Unavailable on ${contact.unavailableDates.length} '
                    'date${contact.unavailableDates.length == 1 ? '' : 's'}',
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: notion.chip,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.event_busy_outlined,
                          size: 12, color: notion.muted),
                      const SizedBox(width: 4),
                      Text('${contact.unavailableDates.length}',
                          style:
                              TextStyle(fontSize: 12, color: notion.muted)),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 4),
            ],
            if (contact.emergencyName.isNotEmpty ||
                contact.emergencyPhone.isNotEmpty)
              Tooltip(
                message:
                    'Emergency: ${contact.emergencyName} ${contact.emergencyPhone}'
                        .trim(),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: notion.chip,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.emergency_outlined,
                          size: 12, color: notion.muted),
                      const SizedBox(width: 4),
                      Text('ICE',
                          style:
                              TextStyle(fontSize: 12, color: notion.muted)),
                    ],
                  ),
                ),
              ),
            const SizedBox(width: 4),
            IconButton(
              icon: const Icon(Icons.delete_outline, size: 12),
              tooltip: 'Delete',
              onPressed: () => ref
                  .read(contactRepositoryProvider)
                  .deleteContact(projectId, contact.id),
            ),
          ],
        ),
      ),
    );
  }
}
