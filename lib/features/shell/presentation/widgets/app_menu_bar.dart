import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../config/app_theme.dart';
import '../../../donation/presentation/widgets/support_button.dart';
import '../../../project/data/models/project.dart';
import '../../../project/presentation/providers/project_provider.dart';
import '../../../project/presentation/screens/project_list_screen.dart';
import '../providers/workspace_layout_provider.dart';
import '../screens/help_docs_screen.dart';
import '../screens/keyboard_shortcuts_screen.dart';
import '../screens/preferences_screen.dart';
import 'workspace_destination_bar.dart';

/// The desktop window's single top row: `File Edit Project Window Help`
/// followed inline by the workspace destination tabs (Overview, Shots,
/// Script, ...), the way Blender puts its menus and workspace tabs on one
/// row rather than stacking two bands of chrome.
///
/// File owns creating and importing, Project switches which one is open,
/// Window owns pane arrangement, Help owns the reference screens -- and the
/// destinations sit to their right: the creative core as visible tabs, the
/// rest behind that row's own trailing "Management" dropdown.
///
/// It replaces the sidebar as the place every global action lives, so the
/// workspace below it is nothing but panes.
class AppMenuBar extends ConsumerWidget {
  /// Project currently open, or null on the Home (all projects) view --
  /// project-scoped menus disable themselves when there isn't one, and the
  /// destination tabs are hidden entirely since there's nothing to switch
  /// between.
  final String? projectId;

  /// Destination showing in the focused pane, highlighted in the tab row.
  final int activeDestination;

  /// Destinations open as tabs somewhere in the workspace, marked in the
  /// destination row's Management dropdown. Empty off the dockable layout.
  final Set<int> openDestinations;

  final void Function(String projectId) onSelectProject;
  final VoidCallback onGoHome;
  final void Function(int destination) onOpenDestination;
  final VoidCallback onFindReplace;
  final VoidCallback onResetLayout;
  final VoidCallback onToggleMaximize;

  const AppMenuBar({
    Key? key,
    required this.projectId,
    required this.activeDestination,
    required this.openDestinations,
    required this.onSelectProject,
    required this.onGoHome,
    required this.onOpenDestination,
    required this.onFindReplace,
    required this.onResetLayout,
    required this.onToggleMaximize,
  }) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notion = context.notion;
    final hasProject = projectId != null;
    final projects = ref.watch(projectListProvider).valueOrNull ?? const <Project>[];

    return Container(
      height: kMenuBarHeight,
      decoration: BoxDecoration(
        color: notion.sidebar,
        border: Border(bottom: BorderSide(color: notion.border)),
      ),
      child: Row(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 6, 0),
            child: Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary,
                borderRadius: BorderRadius.circular(4),
              ),
              alignment: Alignment.center,
              padding: const EdgeInsets.all(3),
              child: Image.asset(
                'assets/branding/precine_mark_white.png',
                fit: BoxFit.contain,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 0, 2, 0),
            child: Text(
              'preCine',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.normal,
                color: notion.muted,
                letterSpacing: 0.1,
              ),
            ),
          ),
          _Menu(
            label: 'File',
            items: [
              _MenuAction('New project…', Icons.add,
                  () => showCreateProjectDialog(context, ref)),
              _MenuAction('Import project…', Icons.unarchive_outlined,
                  () => importProjectArchive(context, ref)),
              const _MenuSeparator(),
              _MenuAction('All projects', Icons.grid_view_outlined, onGoHome),
            ],
          ),
          _Menu(
            label: 'Edit',
            items: [
              _MenuAction(
                'Find and replace…',
                Icons.find_replace,
                hasProject ? onFindReplace : null,
              ),
              const _MenuSeparator(),
              _MenuAction(
                'Preferences…',
                Icons.tune,
                () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const PreferencesScreen()),
                ),
              ),
            ],
          ),
          _Menu(
            label: 'Project',
            items: [
              if (projects.isEmpty)
                const _MenuAction('No projects yet', Icons.folder_open, null)
              else
                for (final project in projects)
                  _MenuAction(
                    project.name,
                    project.id == projectId
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    () => onSelectProject(project.id),
                  ),
            ],
          ),
          _Menu(
            label: 'Window',
            items: [
              _MenuAction(
                'Maximize pane',
                Icons.open_in_full,
                hasProject ? onToggleMaximize : null,
              ),
              _MenuAction(
                'Reset layout',
                Icons.restart_alt,
                hasProject ? onResetLayout : null,
              ),
            ],
          ),
          _Menu(
            label: 'Help',
            items: [
              _MenuAction(
                'Keyboard shortcuts',
                Icons.keyboard_outlined,
                () => Navigator.of(context).push(
                  MaterialPageRoute(
                      builder: (_) => const KeyboardShortcutsScreen()),
                ),
              ),
              _MenuAction(
                'Help',
                Icons.help_outline,
                () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const HelpDocsScreen()),
                ),
              ),
            ],
          ),
          // Destination tabs continue the same row, separated by a hairline
          // so the menus and the workspace tabs still read as two groups.
          if (hasProject) ...[
            const SizedBox(width: 6),
            Container(width: 1, height: 14, color: notion.border),
            const SizedBox(width: 6),
            Expanded(
              child: WorkspaceDestinationBar(
                activeDestination: activeDestination,
                openDestinations: openDestinations,
                onSelect: onOpenDestination,
              ),
            ),
          ] else
            // On Home there's no destination bar to absorb the slack, so
            // push the Support pill to the right edge by hand.
            const Spacer(),
          const SupportButton(),
        ],
      ),
    );
  }
}

/// One entry in a menu -- either an action (null [onSelected] renders it
/// greyed out) or, via [_MenuSeparator], a divider.
class _MenuAction {
  final String label;
  final IconData icon;
  final VoidCallback? onSelected;

  const _MenuAction(this.label, this.icon, this.onSelected);
}

class _MenuSeparator extends _MenuAction {
  const _MenuSeparator() : super('', Icons.remove, null);
}

/// A single top-level menu button. Uses [PopupMenuButton] rather than
/// Material's `MenuBar` so the entries match the density and styling of the
/// pane menus elsewhere in the shell.
class _Menu extends StatelessWidget {
  final String label;
  final List<_MenuAction> items;

  const _Menu({required this.label, required this.items});

  @override
  Widget build(BuildContext context) {
    final notion = context.notion;
    return PopupMenuButton<VoidCallback>(
      tooltip: '',
      position: PopupMenuPosition.under,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 170),
      onSelected: (action) => action(),
      itemBuilder: (context) => [
        for (final item in items)
          if (item is _MenuSeparator)
            const PopupMenuDivider(height: 1)
          else
            PopupMenuItem<VoidCallback>(
              value: item.onSelected,
              enabled: item.onSelected != null,
              height: 27,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                children: [
                  Icon(item.icon, size: 12),
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      item.label,
                      style: const TextStyle(fontSize: 12),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
      ],
      child: _HoverLabel(label: label, color: notion.muted),
    );
  }
}

class _HoverLabel extends StatefulWidget {
  final String label;
  final Color color;

  const _HoverLabel({required this.label, required this.color});

  @override
  State<_HoverLabel> createState() => _HoverLabelState();
}

class _HoverLabelState extends State<_HoverLabel> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final notion = context.notion;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: Container(
        height: kMenuBarHeight,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        color: _hovering ? notion.hover : Colors.transparent,
        alignment: Alignment.center,
        child: Text(
          widget.label,
          style: TextStyle(fontSize: 12, color: widget.color),
        ),
      ),
    );
  }
}
