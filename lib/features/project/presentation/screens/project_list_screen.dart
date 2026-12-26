import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../config/app_theme.dart';
import '../../../../core/backup/project_archive_providers.dart';
import '../../../../shared/utils/snackbar.dart';
import '../../../../shared/widgets/responsive.dart';
import '../../../shot_list/presentation/providers/shot_list_provider.dart';
import '../../data/models/project.dart';
import '../providers/project_provider.dart';

/// Home page content: the workspace's project table (Name / Description /
/// Shots / Created), matching the design handoff's "All Projects" view.
///
/// Rendered inside [AppShell]'s content area -- no `Scaffold`/`AppBar` of its
/// own, since the shell already provides the sidebar and breadcrumb chrome.
class ProjectsHomeView extends ConsumerWidget {
  final void Function(String projectId) onOpenProject;

  const ProjectsHomeView({Key? key, required this.onOpenProject})
      : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final projectsAsync = ref.watch(projectListProvider);
    final notion = context.notion;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Workspace',
                        style: TextStyle(fontSize: 12, color: notion.faint)),
                    const SizedBox(height: 4),
                    const Text(
                      'Projects',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.normal,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                onPressed: () => importProjectArchive(context, ref),
                icon: const Icon(Icons.unarchive_outlined, size: 12),
                label: const Text('Import'),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: () => showCreateProjectDialog(context, ref),
                icon: const Icon(Icons.add, size: 12),
                label: const Text('New'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Expanded(
          child: projectsAsync.when(
            data: (projects) {
              if (projects.isEmpty) {
                return _buildEmptyState(context, ref);
              }
              return isDesktop(context)
                  ? _buildProjectTable(context, ref, projects)
                  : _buildProjectListMobile(context, ref, projects);
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => Center(child: Text('Error: $error')),
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState(BuildContext context, WidgetRef ref) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.folder_open_outlined,
            size: 12,
            color: Theme.of(context).colorScheme.primary.withOpacity(0.4),
          ),
          const SizedBox(height: 16),
          const Text(
            'No Projects Yet',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.normal),
          ),
          const SizedBox(height: 8),
          const Text(
            'Create a new project to start managing shot lists.',
            style: TextStyle(color: Colors.grey),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: () => showCreateProjectDialog(context, ref),
            icon: const Icon(Icons.add),
            label: const Text('Create First Project'),
          ),
          const SizedBox(height: 10),
          TextButton.icon(
            onPressed: () => importProjectArchive(context, ref),
            icon: const Icon(Icons.unarchive_outlined, size: 12),
            label: const Text('Import a project backup (.prodraft)'),
          ),
        ],
      ),
    );
  }

  Widget _buildProjectTable(
    BuildContext context,
    WidgetRef ref,
    List<Project> projects,
  ) {
    final notion = context.notion;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Column header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: notion.border)),
            ),
            child: Row(
              children: [
                Expanded(
                    flex: 16,
                    child: _headerLabel('Name', notion, icon: 'Aa')),
                Expanded(flex: 20, child: _headerLabel('Description', notion)),
                SizedBox(width: 90, child: _headerLabel('Shots', notion)),
                SizedBox(width: 120, child: _headerLabel('Created', notion)),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: projects.length + 1,
              itemBuilder: (context, index) {
                if (index == projects.length) {
                  return _NewProjectRow(
                    onTap: () => showCreateProjectDialog(context, ref),
                  );
                }
                return _ProjectRow(
                  project: projects[index],
                  onTap: () => onOpenProject(projects[index].id),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  /// Narrow-width fallback: the table's Name/Description/Shots/Created grid
  /// doesn't have room to breathe below the desktop breakpoint, so each
  /// project instead renders as a stacked, single-column row.
  Widget _buildProjectListMobile(
    BuildContext context,
    WidgetRef ref,
    List<Project> projects,
  ) {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: projects.length + 1,
      itemBuilder: (context, index) {
        if (index == projects.length) {
          return _NewProjectRow(
            onTap: () => showCreateProjectDialog(context, ref),
          );
        }
        return _ProjectRowMobile(
          project: projects[index],
          onTap: () => onOpenProject(projects[index].id),
        );
      },
    );
  }

  Widget _headerLabel(String label, NotionColors notion, {String? icon}) {
    return Row(
      children: [
        if (icon != null) ...[
          Text(icon,
              style: TextStyle(
                  fontSize: 12, color: notion.faint.withOpacity(0.7))),
          const SizedBox(width: 6),
        ],
        Text(
          label,
          style: TextStyle(
              fontSize: 12, color: notion.faint, fontWeight: FontWeight.w500),
        ),
      ],
    );
  }

}

/// Restores a `.prodraft` backup (exported from the project Overview tab) as
/// a new project, with all ids remapped so it can live alongside the
/// original.
///
/// Top-level so both [ProjectsHomeView] and the desktop project switcher
/// (see `AppShell`) can trigger an import without a project already open.
Future<void> importProjectArchive(BuildContext context, WidgetRef ref) async {
  final result = await FilePicker.pickFiles(
    dialogTitle: 'Import project backup',
    type: FileType.custom,
    allowedExtensions: const ['prodraft'],
  );
  final path = result?.files.single.path;
  if (path == null || !context.mounted) return;

  try {
    final bytes = await File(path).readAsBytes();
    final imported =
        await ref.read(projectArchiveImporterProvider).import(bytes);
    // The projects stream only re-emits on local repository writes, so
    // pick up the rows the importer wrote directly to the database.
    await ref.read(shotListRepositoryProvider).refreshProjects();
    if (context.mounted) {
      showInfoSnackBar(context, 'Imported "${imported.name}"');
    }
  } catch (error) {
    if (context.mounted) {
      showErrorSnackBar(context, 'Import failed: $error');
    }
  }
}

/// Prompts for a name/description and creates a new project.
///
/// Top-level for the same reason as [importProjectArchive].
void showCreateProjectDialog(BuildContext context, WidgetRef ref) {
    final nameController = TextEditingController();
    final descriptionController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Create New Project'),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: nameController,
                  decoration: const InputDecoration(
                    labelText: 'Project Name',
                    hintText: 'e.g., Short Film Project Alpha',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Please enter a project name';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: descriptionController,
                  decoration: const InputDecoration(
                    labelText: 'Description',
                    hintText: 'e.g., A sci-fi short film set in space.',
                    border: OutlineInputBorder(),
                  ),
                  maxLines: 3,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                if (formKey.currentState!.validate()) {
                  final project = Project(
                    id: '',
                    name: nameController.text.trim(),
                    description: descriptionController.text.trim(),
                    createdAt: DateTime.now(),
                    updatedAt: DateTime.now(),
                  );

                  await ref.read(shotListRepositoryProvider).createProject(project);
                  if (dialogContext.mounted) {
                    Navigator.pop(dialogContext);
                  }
                }
              },
              child: const Text('Create'),
            ),
          ],
        );
      },
    );
}

class _ProjectRow extends ConsumerWidget {
  final Project project;
  final VoidCallback onTap;

  const _ProjectRow({required this.project, required this.onTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notion = context.notion;
    final formattedDate = DateFormat.yMMMd().format(project.createdAt);
    final hasDescription = project.description.isNotEmpty;

    return _HoverRow(
      onTap: onTap,
      notion: notion,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            flex: 16,
            child: Row(
              children: [
                Icon(Icons.description_outlined,
                    size: 12, color: notion.muted),
                const SizedBox(width: 9),
                Flexible(
                  child: Text(
                    project.name,
                    style: const TextStyle(
                        fontWeight: FontWeight.normal, fontSize: 12),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 20,
            child: Text(
              hasDescription ? project.description : 'No description provided.',
              style: TextStyle(
                fontSize: 12,
                color: notion.muted,
                fontStyle: hasDescription ? FontStyle.normal : FontStyle.italic,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          SizedBox(
            width: 90,
            child: ref.watch(shotListProvider(project.id)).when(
                  data: (shots) => Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 2),
                      decoration: BoxDecoration(
                        color: notion.accentSoft,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '${shots.length} ${shots.length == 1 ? 'shot' : 'shots'}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.normal,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ),
                  ),
                  loading: () => const SizedBox.shrink(),
                  error: (_, __) => const SizedBox.shrink(),
                ),
          ),
          SizedBox(
            width: 120,
            child: Text(formattedDate,
                style: TextStyle(fontSize: 12, color: notion.faint)),
          ),
        ],
      ),
    );
  }
}

/// Stacked single-column project row for narrow widths (see
/// [ProjectsHomeView._buildProjectListMobile]).
class _ProjectRowMobile extends ConsumerWidget {
  final Project project;
  final VoidCallback onTap;

  const _ProjectRowMobile({required this.project, required this.onTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notion = context.notion;
    final formattedDate = DateFormat.yMMMd().format(project.createdAt);
    final hasDescription = project.description.isNotEmpty;

    return _HoverRow(
      onTap: onTap,
      notion: notion,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.description_outlined, size: 12, color: notion.muted),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  project.name,
                  style:
                      const TextStyle(fontWeight: FontWeight.normal, fontSize: 12),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              ref.watch(shotListProvider(project.id)).when(
                    data: (shots) => Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                      decoration: BoxDecoration(
                        color: notion.accentSoft,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '${shots.length} ${shots.length == 1 ? 'shot' : 'shots'}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.normal,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ),
                    loading: () => const SizedBox.shrink(),
                    error: (_, __) => const SizedBox.shrink(),
                  ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            hasDescription ? project.description : 'No description provided.',
            style: TextStyle(
              fontSize: 12,
              color: notion.muted,
              fontStyle: hasDescription ? FontStyle.normal : FontStyle.italic,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 6),
          Text('Created $formattedDate',
              style: TextStyle(fontSize: 12, color: notion.faint)),
        ],
      ),
    );
  }
}

class _NewProjectRow extends StatelessWidget {
  final VoidCallback onTap;
  const _NewProjectRow({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final notion = context.notion;
    return _HoverRow(
      onTap: onTap,
      notion: notion,
      child: Row(
        children: [
          Icon(Icons.add, size: 12, color: notion.faint),
          const SizedBox(width: 9),
          Text('New project',
              style: TextStyle(fontSize: 12, color: notion.faint)),
        ],
      ),
    );
  }
}

class _HoverRow extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  final NotionColors notion;

  const _HoverRow(
      {required this.child, required this.onTap, required this.notion});

  @override
  State<_HoverRow> createState() => _HoverRowState();
}

class _HoverRowState extends State<_HoverRow> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          decoration: BoxDecoration(
            color: _hovering ? widget.notion.hover : Colors.transparent,
            border: Border(bottom: BorderSide(color: widget.notion.border)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          child: widget.child,
        ),
      ),
    );
  }
}
