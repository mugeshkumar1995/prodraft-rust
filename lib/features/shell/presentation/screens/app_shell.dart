import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:window_manager/window_manager.dart';

import '../../../../shared/providers/focus_mode_provider.dart';
import '../../../../shared/widgets/responsive.dart';
import '../../../donation/presentation/widgets/support_button.dart';
import '../../../project/presentation/providers/project_provider.dart';
import '../../../project/presentation/screens/project_list_screen.dart';
import '../../../project/presentation/screens/project_workspace_screen.dart';
import '../../../project/presentation/widgets/project_find_replace_dialog.dart';
import '../../../project/presentation/workspace_destinations.dart';
import '../providers/workspace_layout_provider.dart';
import '../widgets/app_menu_bar.dart';
import '../widgets/app_sidebar.dart';
import '../widgets/breadcrumb_bar.dart';
import '../widgets/workspace_dock_area.dart';
import '../widgets/workspace_status_bar.dart';

/// Persistent app shell: a content area that switches between the Home
/// (projects table) and the selected project's workspace -- replacing the
/// old push-navigation between `ProjectListScreen` and
/// `ProjectWorkspaceScreen` with the design handoff's single-page layout.
///
/// Desktop works one project at a time: no persistent sidebar or project
/// tree. Project switching, creating, and importing live in [AppMenuBar]'s
/// File/Project menus, and the open project's name is shown in the OS window
/// title bar (see [_syncWindowTitle]) rather than duplicated in an in-app
/// breadcrumb. Narrow widths (and non-desktop platforms) keep the original
/// sidebar, shown as a `Drawer`, since a window title isn't part of the UI
/// there and the drawer's project tree is a better fit for touch.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({Key? key}) : super(key: key);

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  String? _selectedProjectId;
  int _selectedDestination = 0;
  String? _storyboardHighlightScene;

  /// Whether this frame is using the dockable multi-pane workspace. Set in
  /// `build`, since the callbacks below run outside it but need to know
  /// whether destination changes belong to the pane layout or to
  /// [_selectedDestination].
  bool _dockable = false;

  final _scaffoldKey = GlobalKey<ScaffoldState>();

  /// The destination the sidebar highlights and the breadcrumb names, read
  /// outside `build`: the focused pane's active tab when docking, otherwise
  /// the single selection.
  int get _activeDestination {
    final projectId = _selectedProjectId;
    if (!_dockable || projectId == null) return _selectedDestination;
    return ref.read(workspaceLayoutProvider(projectId)).activeDestination;
  }

  WorkspaceLayoutNotifier? get _layout {
    final projectId = _selectedProjectId;
    if (!_dockable || projectId == null) return null;
    return ref.read(workspaceLayoutProvider(projectId).notifier);
  }

  void _goHome() {
    ref.read(focusModeProvider.notifier).state = false;
    setState(() => _selectedProjectId = null);
  }

  void _selectProject(String projectId) {
    ref.read(focusModeProvider.notifier).state = false;
    setState(() {
      _selectedProjectId = projectId;
      _selectedDestination = 0;
    });
  }

  void _selectDestination(int index) {
    ref.read(focusModeProvider.notifier).state = false;
    // With docking on, picking a destination opens it as a tab in the focused
    // pane (or raises it wherever it's already open) instead of replacing the
    // whole workspace.
    final layout = _layout;
    if (layout != null) {
      layout.openDestination(index);
      return;
    }
    setState(() => _selectedDestination = index);
  }

  void _onNavigateToStoryboard(String sceneNumber) {
    setState(() => _storyboardHighlightScene = sceneNumber);
    _selectDestination(kStoryboardTabIndex);
  }

  /// Menu-driven counterpart to double-clicking a tab: expands the pane the
  /// user is working in, or restores the splits if it's already expanded.
  void _toggleMaximizeFocusedPane() {
    final projectId = _selectedProjectId;
    if (!_dockable || projectId == null) return;
    final notifier = ref.read(workspaceLayoutProvider(projectId).notifier);
    notifier.toggleMaximize(ref.read(workspaceLayoutProvider(projectId)).focusedPaneId);
  }

  /// Whether the in-app back stack (workspace tab -> project overview ->
  /// Home) has a level to step back to. When false, the system back
  /// gesture/button falls through to its default behavior (e.g. exiting
  /// the app), matching Android's expectation that a swipe-back with
  /// nothing left to unwind should not be swallowed.
  bool get _canStepBack => _selectedProjectId != null;

  /// Steps back one level in the workspace hierarchy: from a non-overview
  /// tab to the project overview, or from the overview to Home. Backs the
  /// system back gesture/button since the shell doesn't push `Navigator`
  /// routes for project/tab selection, so there'd otherwise be nothing for
  /// swipe-back to pop.
  void _stepBack() {
    if (_activeDestination != 0) {
      _selectDestination(0);
    } else {
      _goHome();
    }
  }

  String? _lastWindowTitle;

  /// Mirrors the open project's name into the OS window title bar (the
  /// sidebar used to show it in a project tree; the breadcrumb used to
  /// repeat it again below the menu bar -- now it lives in exactly one
  /// place). Guarded to skip both when `windowManager` was never
  /// initialized (web/mobile) and when nothing actually changed, since
  /// `setTitle` is a platform call best not repeated every rebuild.
  void _syncWindowTitle(String? projectName) {
    if (!isDesktopPlatform) return;
    final title = projectName == null ? 'preCine' : 'preCine — $projectName';
    if (title == _lastWindowTitle) return;
    _lastWindowTitle = title;
    windowManager.setTitle(title);
  }

  /// Focus Mode takes the window itself full screen -- title bar, borders,
  /// and taskbar gone -- so the page is all that's left on the display.
  /// Leaving it restores the window to whatever size it had before.
  ///
  /// Skipped where `windowManager` was never initialized (web/mobile), which
  /// still get the in-app chrome hidden.
  void _syncWindowFullScreen(bool fullScreen) {
    if (!isDesktopPlatform) return;
    windowManager.setFullScreen(fullScreen);
  }

  @override
  Widget build(BuildContext context) {
    final desktop = isDesktop(context);
    final projectId = _selectedProjectId;
    _dockable = isDockableWorkspace(context);
    final layout = _dockable && projectId != null
        ? ref.watch(workspaceLayoutProvider(projectId))
        : null;
    final activeDestination = layout?.activeDestination ?? _selectedDestination;
    final focusMode = ref.watch(focusModeProvider);
    ref.listen<bool>(focusModeProvider,
        (_, next) => _syncWindowFullScreen(next));
    final project = projectId == null ? null : ref.watch(projectProvider(projectId));

    if (desktop) _syncWindowTitle(project?.name);

    final content = _buildContent(context);

    if (desktop) {
      return PopScope(
        canPop: !_canStepBack,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop) _stepBack();
        },
        child: Scaffold(
          body: Column(
            children: [
              // Menu bar and status bar frame the window the way a desktop
              // app does -- the project name lives in the OS title bar
              // instead of a breadcrumb, so there's no second row of chrome
              // repeating it here. Both stay out of focus mode.
              // One Blender-style top row: menus, then every destination as
              // an always-visible tab (no dropdown), hidden on Home since
              // there's nothing to switch between there.
              //
              // Focus mode hides these with `Visibility` rather than by
              // dropping them from the list: shortening the list shifts
              // `content` to a different index, and Flutter matches unkeyed
              // children by position, so the whole workspace below would be
              // torn down and rebuilt on every toggle. The screenplay editor
              // turns Focus Mode off from its `dispose`, so that teardown
              // made the toggle instantly undo itself.
              Visibility(
                visible: !focusMode,
                child: AppMenuBar(
                  projectId: projectId,
                  activeDestination: activeDestination,
                  openDestinations:
                      layout?.root.openDestinations ?? const <int>{},
                  onSelectProject: _selectProject,
                  onGoHome: _goHome,
                  onOpenDestination: _selectDestination,
                  onFindReplace: () {
                    if (projectId != null) {
                      showProjectFindReplaceDialog(context,
                          projectId: projectId);
                    }
                  },
                  onResetLayout: () {
                    if (projectId != null) {
                      ref
                          .read(workspaceLayoutProvider(projectId).notifier)
                          .resetLayout();
                    }
                  },
                  onToggleMaximize: _toggleMaximizeFocusedPane,
                ),
              ),
              Expanded(child: content),
              Visibility(
                visible: !focusMode,
                child: WorkspaceStatusBar(
                  projectId: projectId,
                  activeDestination: activeDestination,
                  paneCount: layout?.root.paneIds.length,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final breadcrumb = BreadcrumbBar(
      crumbs: _buildCrumbs(activeDestination),
      onMenuTap: () => _scaffoldKey.currentState?.openDrawer(),
      menuIcon: Icons.menu,
      // Mobile has no menu bar to hang the Support pill off, so it rides in
      // the breadcrumb bar's actions instead -- same widget as desktop, so
      // the two platforms can't drift apart.
      actions: [
        if (projectId != null)
          IconButton(
            icon: const Icon(Icons.find_replace, size: 12),
            tooltip: 'Find & Replace',
            visualDensity: VisualDensity.compact,
            onPressed: () => showProjectFindReplaceDialog(
              context,
              projectId: projectId,
            ),
          ),
        const SupportButton(),
      ],
    );

    final sidebar = AppSidebar(
      selectedProjectId: _selectedProjectId,
      selectedDestination: activeDestination,
      onHome: _selectedProjectId == null,
      onGoHome: () {
        _goHome();
        Navigator.of(context).maybePop();
      },
      onSelectProject: (id) {
        _selectProject(id);
        Navigator.of(context).maybePop();
      },
      onSelectDestination: (index) {
        _selectDestination(index);
        Navigator.of(context).maybePop();
      },
    );

    return PopScope(
      canPop: !_canStepBack,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _stepBack();
      },
      child: Scaffold(
        key: _scaffoldKey,
        // `drawer` is its own Scaffold slot, so the body's SafeArea below
        // doesn't reach it -- without this the sidebar's title row and theme
        // toggle sit under the status bar and can't be tapped either. Bottom
        // is kept here (unlike the body) because the sidebar anchors its
        // Keyboard Shortcuts/Help rows to the bottom edge.
        drawer: focusMode
            ? null
            : Drawer(child: SafeArea(child: SizedBox.expand(child: sidebar))),
        // Android draws edge-to-edge, and this branch has no `AppBar` to
        // absorb the status bar inset the way the desktop branch's menu bar
        // and the PDF preview's `AppBar` do -- without this the breadcrumb
        // renders under the clock and its hamburger/bell become untappable.
        // Bottom is left unsafe so content still runs to the edge under the
        // gesture bar; nothing here is anchored to the bottom.
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              // Kept in the list and hidden instead of removed -- see the
              // desktop branch above for why the child count has to stay
              // stable across a Focus Mode toggle.
              Visibility(visible: !focusMode, child: breadcrumb),
              Expanded(child: content),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context) {
    final projectId = _selectedProjectId;
    if (projectId == null) {
      return ProjectsHomeView(onOpenProject: _selectProject);
    }
    if (_dockable) {
      return WorkspaceDockArea(
        key: ValueKey('dock-$projectId'),
        projectId: projectId,
        buildDestination: (destination) => buildWorkspaceDestination(
          destination: destination,
          projectId: projectId,
          onNavigateToStoryboard: _onNavigateToStoryboard,
          onNavigateToDestination: _selectDestination,
          storyboardHighlightScene: _storyboardHighlightScene,
        ),
      );
    }
    return ProjectWorkspaceBody(
      key: ValueKey(projectId),
      projectId: projectId,
      selectedIndex: _selectedDestination,
      onNavigateToStoryboard: _onNavigateToStoryboard,
      onNavigateToDestination: _selectDestination,
      storyboardHighlightScene: _storyboardHighlightScene,
    );
  }

  List<BreadcrumbItem> _buildCrumbs(int activeDestination) {
    final projectId = _selectedProjectId;
    if (projectId == null) {
      return [const BreadcrumbItem('Home')];
    }
    final project = ref.watch(projectProvider(projectId));
    final projectName = project?.name ?? 'Project';

    if (activeDestination == 0) {
      return [
        BreadcrumbItem('Home', onTap: _goHome),
        BreadcrumbItem(projectName),
      ];
    }
    return [
      BreadcrumbItem('Home', onTap: _goHome),
      BreadcrumbItem(projectName, onTap: () => _selectDestination(0)),
      BreadcrumbItem(kWorkspaceDestinations[activeDestination].label),
    ];
  }
}
