import 'package:flutter/widgets.dart' show Axis;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/workspace_layout.dart';

String _prefsKey(String projectId) => 'workspace_layout_$projectId';

/// The desktop workspace's pane layout for one project, restored from
/// [SharedPreferences] on open and saved after every change, so a project
/// reopens with the same panes, tabs, and divider positions.
///
/// Mobile never reads this: the shell only builds the dock area on desktop
/// (see `isDesktopWorkspace`), so phones keep the single-tab layout and never
/// write a layout entry.
class WorkspaceLayoutNotifier extends StateNotifier<WorkspaceLayout> {
  final String projectId;

  WorkspaceLayoutNotifier(this.projectId) : super(WorkspaceLayout.initial()) {
    _load();
  }

  bool _loaded = false;

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final restored =
        WorkspaceLayout.fromJsonString(prefs.getString(_prefsKey(projectId)));
    _loaded = true;
    if (!mounted || restored == null) return;
    state = restored;
  }

  /// Replaces the layout and persists it. Saves are skipped until the initial
  /// load finishes so an early edit can't be overwritten by the restore.
  void _update(WorkspaceLayout next) {
    if (identical(next, state)) return;
    state = next;
    _save();
  }

  Future<void> _save() async {
    if (!_loaded) return;
    final json = state.toJsonString();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey(projectId), json);
  }

  void openDestination(int destination) =>
      _update(state.openDestination(destination));

  /// Toggles a pane filling the workspace. Set directly rather than through
  /// [_update] because maximize is transient -- it isn't part of the saved
  /// layout, so there's nothing to write.
  void toggleMaximize(String paneId) => state = state.toggleMaximize(paneId);

  void activateTab(String paneId, int destination) =>
      _update(state.activateTab(paneId, destination));

  void focusPane(String paneId) => _update(state.focusPane(paneId));

  void closeTab(String paneId, int destination) =>
      _update(state.closeTab(paneId, destination));

  void closeOtherTabs(String paneId, int keep) =>
      _update(state.closeOtherTabs(paneId, keep));

  void splitPane(String paneId, Axis axis, int destination) =>
      _update(state.splitPane(paneId, axis, destination));

  void reorderTab(String paneId, int destination, int index) =>
      _update(state.reorderTab(paneId, destination, index));

  void dockTab({
    required String fromPaneId,
    required int destination,
    required String toPaneId,
    required DockZone zone,
    int? index,
  }) =>
      _update(state.dockTab(
        fromPaneId: fromPaneId,
        destination: destination,
        toPaneId: toPaneId,
        zone: zone,
        index: index,
      ));

  void resizeSplit({
    required List<int> splitPath,
    required int dividerIndex,
    required double firstWeight,
    required double secondWeight,
  }) =>
      _update(state.resizeSplit(
        splitPath: splitPath,
        dividerIndex: dividerIndex,
        firstWeight: firstWeight,
        secondWeight: secondWeight,
      ));

  /// Drops every split and reopens the destination the user is looking at as
  /// a single pane, then clears the saved entry so the project starts fresh
  /// next time too.
  Future<void> resetLayout() async {
    final active = state.activeDestination;
    state = WorkspaceLayout(
      root: TabsPane(id: 'pane-0', tabs: [active], active: active),
      focusedPaneId: 'pane-0',
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefsKey(projectId));
  }
}

final workspaceLayoutProvider = StateNotifierProvider.family<
    WorkspaceLayoutNotifier, WorkspaceLayout, String>(
  (ref, projectId) => WorkspaceLayoutNotifier(projectId),
);

/// Minimum pane size. Dragging a divider past this stops rather than letting
/// a pane collapse to nothing, and an edge drop on a pane too small to halve
/// falls back to docking as a tab.
const double kMinPaneWidth = 200;
const double kMinPaneHeight = 110;

/// Fraction of a pane's width/height that counts as its edge drop zone; the
/// remaining middle docks the tab into the pane's tab strip instead.
const double kDockEdgeFraction = 0.28;

/// Thickness of the draggable divider between two panes.
const double kPaneDividerThickness = 5;

/// Height of a pane's tab strip. Deliberately short, matching the density of
/// a desktop editor's dock headers rather than a Material tab bar -- with just
/// enough room for each tab's close button.
const double kTabStripHeight = 30;

/// Height of the window's top row -- menus and workspace destination tabs
/// share it -- and of the status bar along the bottom.
const double kMenuBarHeight = 28;
const double kStatusBarHeight = 22;
