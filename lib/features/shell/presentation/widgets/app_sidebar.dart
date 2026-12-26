import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../config/app_theme.dart';
import '../../../../shared/providers/theme_mode_provider.dart';
import '../../../project/data/models/project.dart';
import '../../../project/presentation/providers/project_provider.dart';
import '../../../project/presentation/workspace_destinations.dart';
import '../screens/help_docs_screen.dart';
import '../screens/keyboard_shortcuts_screen.dart';

/// Persistent left navigation: workspace switcher, a project-name filter,
/// a Home shortcut, and the projects tree. Selecting a project expands it
/// in place to reveal its workspace destinations (Overview/Script/Shots/
/// Storyboard/Schedule/Lists), matching the design handoff's sidebar.
class AppSidebar extends ConsumerStatefulWidget {
  final String? selectedProjectId;
  final int selectedDestination;
  final bool onHome;
  final VoidCallback onGoHome;
  final void Function(String projectId) onSelectProject;
  final void Function(int index) onSelectDestination;
  final VoidCallback? onCollapse;

  const AppSidebar({
    Key? key,
    required this.selectedProjectId,
    required this.selectedDestination,
    required this.onHome,
    required this.onGoHome,
    required this.onSelectProject,
    required this.onSelectDestination,
    this.onCollapse,
  }) : super(key: key);

  @override
  ConsumerState<AppSidebar> createState() => _AppSidebarState();
}

class _AppSidebarState extends ConsumerState<AppSidebar> {
  final _searchController = TextEditingController();
  String _query = '';
  String? _expandedProjectId;

  @override
  void didUpdateWidget(covariant AppSidebar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedProjectId != oldWidget.selectedProjectId &&
        widget.selectedProjectId != null) {
      _expandedProjectId = widget.selectedProjectId;
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final notion = context.notion;
    final projectsAsync = ref.watch(projectListProvider);
    final themeMode = ref.watch(themeModeProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      color: notion.sidebar,
      child: Column(
        children: [
          // Workspace switcher
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 10),
            child: Row(
              children: [
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primary,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.all(4),
                  child: Image.asset(
                    'assets/branding/precine_mark_white.png',
                    fit: BoxFit.contain,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'preCine',
                    style: TextStyle(
                      fontWeight: FontWeight.normal,
                      fontSize: 12,
                      letterSpacing: -0.1,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  tooltip: themeMode == ThemeMode.system
                      ? 'Toggle theme (following system)'
                      : 'Toggle theme',
                  icon: Icon(
                    isDark
                        ? Icons.dark_mode_outlined
                        : Icons.light_mode_outlined,
                    size: 12,
                    color: notion.faint,
                  ),
                  visualDensity: VisualDensity.compact,
                  onPressed: () =>
                      ref.read(themeModeProvider.notifier).toggle(),
                ),
                if (widget.onCollapse != null)
                  IconButton(
                    tooltip: 'Collapse sidebar',
                    icon: Icon(
                      Icons.menu_open,
                      size: 12,
                      color: notion.faint,
                    ),
                    visualDensity: VisualDensity.compact,
                    onPressed: widget.onCollapse,
                  ),
              ],
            ),
          ),

          // Search + Home
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Column(
              children: [
                _HoverRow(
                  child: Row(
                    children: [
                      Icon(Icons.search, size: 12, color: notion.muted),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _searchController,
                          onChanged: (v) => setState(() => _query = v),
                          style: const TextStyle(fontSize: 12),
                          decoration: const InputDecoration(
                            isDense: true,
                            border: InputBorder.none,
                            hintText: 'Search projects',
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                _HoverRow(
                  selected: widget.onHome,
                  onTap: widget.onGoHome,
                  child: Row(
                    children: [
                      Icon(Icons.home_outlined, size: 12, color: notion.muted),
                      const SizedBox(width: 9),
                      const Text(
                        'Home',
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Projects tree
          Expanded(
            child: projectsAsync.when(
              data: (projects) {
                final filtered = _query.trim().isEmpty
                    ? projects
                    : projects
                        .where((p) => p.name
                            .toLowerCase()
                            .contains(_query.trim().toLowerCase()))
                        .toList();
                return ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(6, 4, 8, 4),
                      child: Text(
                        'PROJECTS',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.normal,
                          letterSpacing: 0.4,
                          color: notion.faint,
                        ),
                      ),
                    ),
                    for (final project in filtered)
                      _ProjectNode(
                        project: project,
                        expanded: _expandedProjectId == project.id,
                        isCurrent: widget.selectedProjectId == project.id,
                        selectedDestination: widget.selectedDestination,
                        onToggleExpand: () => setState(() {
                          _expandedProjectId = _expandedProjectId == project.id
                              ? null
                              : project.id;
                        }),
                        onSelectProject: () =>
                            widget.onSelectProject(project.id),
                        onSelectDestination: widget.onSelectDestination,
                      ),
                  ],
                );
              },
              loading: () => const Center(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
              error: (err, _) => Padding(
                padding: const EdgeInsets.all(16),
                child:
                    Text('Error: $err', style: const TextStyle(fontSize: 12)),
              ),
            ),
          ),

          // Footer
          Container(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: notion.border)),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _HoverRow(
                  onTap: () => _openKeyboardShortcuts(context),
                  child: Row(
                    children: [
                      Icon(Icons.keyboard_outlined,
                          size: 12, color: notion.muted),
                      const SizedBox(width: 9),
                      Text('Keyboard Shortcuts',
                          style: TextStyle(fontSize: 12, color: notion.muted)),
                    ],
                  ),
                ),
                _HoverRow(
                  onTap: () => _openHelpDocs(context),
                  child: Row(
                    children: [
                      Icon(Icons.help_outline, size: 12, color: notion.muted),
                      const SizedBox(width: 9),
                      Text('Help',
                          style: TextStyle(fontSize: 12, color: notion.muted)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _openHelpDocs(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const HelpDocsScreen()),
    );
  }

  void _openKeyboardShortcuts(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const KeyboardShortcutsScreen()),
    );
  }
}

class _ProjectNode extends StatelessWidget {
  final Project project;
  final bool expanded;
  final bool isCurrent;
  final int selectedDestination;
  final VoidCallback onToggleExpand;
  final VoidCallback onSelectProject;
  final void Function(int index) onSelectDestination;

  const _ProjectNode({
    required this.project,
    required this.expanded,
    required this.isCurrent,
    required this.selectedDestination,
    required this.onToggleExpand,
    required this.onSelectProject,
    required this.onSelectDestination,
  });

  @override
  Widget build(BuildContext context) {
    final notion = context.notion;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _HoverRow(
          selected: isCurrent,
          interactive: true,
          child: Row(
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onToggleExpand,
                child: SizedBox(
                  width: 16,
                  child: Icon(
                    expanded ? Icons.expand_more : Icons.chevron_right,
                    size: 12,
                    color: notion.faint,
                  ),
                ),
              ),
              const SizedBox(width: 2),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onSelectProject,
                  child: Row(
                    children: [
                      Icon(Icons.description_outlined,
                          size: 12, color: notion.muted),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          project.name,
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w500),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        ClipRect(
          child: AnimatedSize(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeInOut,
            alignment: Alignment.topCenter,
            child: !expanded
                ? const SizedBox(width: double.infinity)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < kWorkspaceDestinations.length; i++)
                        _HoverRow(
                          indent: true,
                          selected: isCurrent && i == selectedDestination,
                          onTap: () {
                            onSelectProject();
                            onSelectDestination(i);
                          },
                          child: Row(
                            children: [
                              Icon(
                                isCurrent && i == selectedDestination
                                    ? kWorkspaceDestinations[i].selectedIcon
                                    : kWorkspaceDestinations[i].icon,
                                size: 12,
                                color: notion.faint,
                              ),
                              const SizedBox(width: 9),
                              Text(
                                kWorkspaceDestinations[i].label,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight:
                                      isCurrent && i == selectedDestination
                                          ? FontWeight.normal
                                          : FontWeight.w500,
                                  color: isCurrent && i == selectedDestination
                                      ? Theme.of(context).colorScheme.onSurface
                                      : notion.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

/// Row with the design's subtle hover/selected background, used throughout
/// the sidebar for consistent affordance.
class _HoverRow extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final bool selected;
  final bool indent;
  final bool interactive;

  const _HoverRow({
    required this.child,
    this.onTap,
    this.selected = false,
    this.indent = false,
    bool? interactive,
  }) : interactive = interactive ?? (onTap != null);

  @override
  State<_HoverRow> createState() => _HoverRowState();
}

class _HoverRowState extends State<_HoverRow> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final notion = context.notion;
    final bg = widget.selected
        ? notion.hover2
        : _hovering
            ? notion.hover
            : Colors.transparent;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      cursor: widget.interactive
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 1),
          padding: EdgeInsets.fromLTRB(widget.indent ? 30 : 8, 5, 8, 5),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(6),
          ),
          child: widget.child,
        ),
      ),
    );
  }
}
