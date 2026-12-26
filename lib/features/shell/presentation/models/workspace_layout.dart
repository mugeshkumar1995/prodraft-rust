import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../project/presentation/workspace_destinations.dart';

/// Where a dragged tab lands when dropped on a pane: in the pane's tab strip
/// ([center]) or against one of its edges, which splits that pane and puts
/// the tab in the new half.
enum DockZone { center, left, right, top, bottom }

/// A node in the desktop workspace's pane tree -- either a [TabsPane] holding
/// open destinations, or a [SplitPane] dividing space between children.
///
/// The tree is immutable: every edit returns a new tree, which keeps the
/// Riverpod notifier's state changes explicit and makes autosave a matter of
/// serializing whatever the notifier currently holds.
@immutable
sealed class PaneNode {
  const PaneNode();

  Map<String, dynamic> toJson();

  static PaneNode? fromJson(Map<String, dynamic> json) {
    return json['type'] == 'split'
        ? SplitPane.fromJson(json)
        : TabsPane.fromJson(json);
  }

  /// Every destination index open anywhere in this subtree.
  Set<int> get openDestinations;

  /// Every pane id in this subtree, used to keep generated ids unique.
  Set<String> get paneIds;
}

/// A leaf pane: a tab strip of open workspace destinations (indices into
/// [kWorkspaceDestinations]) plus which one is showing.
@immutable
class TabsPane extends PaneNode {
  final String id;
  final List<int> tabs;
  final int active;

  const TabsPane({required this.id, required this.tabs, required this.active});

  TabsPane copyWith({List<int>? tabs, int? active}) => TabsPane(
        id: id,
        tabs: tabs ?? this.tabs,
        active: active ?? this.active,
      );

  @override
  Set<int> get openDestinations => tabs.toSet();

  @override
  Set<String> get paneIds => {id};

  @override
  Map<String, dynamic> toJson() =>
      {'type': 'tabs', 'id': id, 'tabs': tabs, 'active': active};

  static TabsPane? fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final rawTabs = json['tabs'];
    if (id is! String || rawTabs is! List) return null;
    final tabs = rawTabs
        .whereType<num>()
        .map((n) => n.toInt())
        .where((i) => i >= 0 && i < kWorkspaceDestinations.length)
        .toSet()
        .toList();
    if (tabs.isEmpty) return null;
    final rawActive = json['active'];
    final active = rawActive is num ? rawActive.toInt() : tabs.first;
    return TabsPane(
      id: id,
      tabs: tabs,
      active: tabs.contains(active) ? active : tabs.first,
    );
  }
}

/// An internal node splitting its space between [children] along [axis], with
/// one flex [weight] per child.
///
/// Weights are proportional rather than pixel sizes so the layout keeps its
/// shape when the window resizes or the sidebar collapses.
@immutable
class SplitPane extends PaneNode {
  final Axis axis;
  final List<PaneNode> children;
  final List<double> weights;

  const SplitPane({
    required this.axis,
    required this.children,
    required this.weights,
  });

  @override
  Set<int> get openDestinations =>
      {for (final child in children) ...child.openDestinations};

  @override
  Set<String> get paneIds => {for (final child in children) ...child.paneIds};

  @override
  Map<String, dynamic> toJson() => {
        'type': 'split',
        'axis': axis == Axis.horizontal ? 'row' : 'col',
        'weights': weights,
        'children': [for (final child in children) child.toJson()],
      };

  static PaneNode? fromJson(Map<String, dynamic> json) {
    final rawChildren = json['children'];
    if (rawChildren is! List) return null;
    final children = <PaneNode>[];
    for (final child in rawChildren) {
      if (child is! Map) continue;
      final node = PaneNode.fromJson(Map<String, dynamic>.from(child));
      if (node != null) children.add(node);
    }
    if (children.isEmpty) return null;
    if (children.length == 1) return children.first;
    final rawWeights = json['weights'];
    final weights = rawWeights is List
        ? rawWeights
            .whereType<num>()
            .map((n) => n.toDouble())
            .where((w) => w > 0 && w.isFinite)
            .toList()
        : <double>[];
    return SplitPane(
      axis: json['axis'] == 'col' ? Axis.vertical : Axis.horizontal,
      children: children,
      weights: weights.length == children.length
          ? weights
          : List.filled(children.length, 1.0),
    );
  }
}

/// The desktop workspace's pane layout for one project, plus the id of the
/// pane that last had focus -- menu and toolbar actions open destinations
/// there.
@immutable
class WorkspaceLayout {
  final PaneNode root;
  final String focusedPaneId;

  /// Pane temporarily filling the workspace, or null when the splits are
  /// showing normally. Deliberately not persisted: like Unity's maximize,
  /// it's a look-closer gesture, not part of the layout you designed.
  final String? maximizedPaneId;

  const WorkspaceLayout({
    required this.root,
    required this.focusedPaneId,
    this.maximizedPaneId,
  });

  /// The single-pane layout every project starts on, so nothing changes for
  /// anyone who never splits anything.
  factory WorkspaceLayout.initial() => const WorkspaceLayout(
        root: TabsPane(id: 'pane-0', tabs: [0], active: 0),
        focusedPaneId: 'pane-0',
      );

  /// The pane sidebar clicks and new tabs target: the focused one, or the
  /// first pane if the focused id no longer exists (e.g. it was closed).
  TabsPane get focusedPane =>
      _findPane(root, focusedPaneId) ?? _firstPane(root);

  /// The destination showing in the focused pane -- what the breadcrumb bar
  /// and the sidebar's selection highlight follow.
  int get activeDestination => focusedPane.active;

  WorkspaceLayout _with(PaneNode? next, {String? focusedPaneId}) {
    final pruned = next == null ? null : _prune(next);
    if (pruned == null) return WorkspaceLayout.initial();
    final wanted = focusedPaneId ?? this.focusedPaneId;
    final resolved =
        _findPane(pruned, wanted) != null ? wanted : _firstPane(pruned).id;
    final maximized = maximizedPaneId;
    return WorkspaceLayout(
      root: pruned,
      focusedPaneId: resolved,
      // Drop the maximize if that pane is gone -- otherwise closing the last
      // tab of a maximized pane would leave the workspace showing nothing.
      maximizedPaneId:
          maximized != null && _findPane(pruned, maximized) != null
              ? maximized
              : null,
    );
  }

  /// Expands [paneId] to fill the workspace, or restores the splits if it is
  /// already the maximized one.
  WorkspaceLayout toggleMaximize(String paneId) {
    if (_findPane(root, paneId) == null) return this;
    return WorkspaceLayout(
      root: root,
      focusedPaneId: paneId,
      maximizedPaneId: maximizedPaneId == paneId ? null : paneId,
    );
  }

  /// Shows [destination] in the focused pane, opening it as a new tab there
  /// unless some pane already has it -- in which case that pane is focused
  /// and raised instead, so picking a destination twice never duplicates it.
  WorkspaceLayout openDestination(int destination) {
    final owner = _paneWithTab(root, destination);
    if (owner != null) {
      return _with(
        _mapPane(root, owner.id, (p) => p.copyWith(active: destination)),
        focusedPaneId: owner.id,
      );
    }
    final target = focusedPane;
    return _with(
      _mapPane(
        root,
        target.id,
        (p) => p.copyWith(tabs: [...p.tabs, destination], active: destination),
      ),
      focusedPaneId: target.id,
    );
  }

  /// Focuses [paneId] and raises [destination] within it.
  WorkspaceLayout activateTab(String paneId, int destination) => _with(
        _mapPane(root, paneId, (p) => p.copyWith(active: destination)),
        focusedPaneId: paneId,
      );

  WorkspaceLayout focusPane(String paneId) =>
      _findPane(root, paneId) == null ? this : _with(root, focusedPaneId: paneId);

  /// Closes one tab. Emptying a pane removes it and collapses its split, so
  /// the remaining panes expand to fill the space.
  WorkspaceLayout closeTab(String paneId, int destination) {
    final pane = _findPane(root, paneId);
    if (pane == null || !pane.tabs.contains(destination)) return this;
    final tabs = [...pane.tabs]..remove(destination);
    if (tabs.isEmpty) return _with(_removePane(root, paneId));
    return _with(
      _mapPane(
        root,
        paneId,
        (p) => p.copyWith(
          tabs: tabs,
          active: p.active == destination ? tabs.last : p.active,
        ),
      ),
      focusedPaneId: paneId,
    );
  }

  /// Closes every tab in [paneId] except [keep], leaving that one showing.
  /// Tabs open in *other* panes are left alone, matching an editor's "Close
  /// Others", which only ever acts on the group you invoked it from.
  WorkspaceLayout closeOtherTabs(String paneId, int keep) {
    final pane = _findPane(root, paneId);
    if (pane == null || !pane.tabs.contains(keep) || pane.tabs.length < 2) {
      return this;
    }
    return _with(
      _mapPane(root, paneId, (p) => p.copyWith(tabs: [keep], active: keep)),
      focusedPaneId: paneId,
    );
  }

  /// Moves [destination] to slot [index] of its own pane's strip, the way
  /// dragging a browser tab sideways does. [index] is a position in the pane's
  /// *current* tab list, so dropping a tab where it already sits is a no-op.
  WorkspaceLayout reorderTab(String paneId, int destination, int index) {
    final pane = _findPane(root, paneId);
    if (pane == null) return this;
    final from = pane.tabs.indexOf(destination);
    if (from < 0) return this;
    final tabs = [...pane.tabs]..removeAt(from);
    // Removing the tab shifts everything after it down one, so an insertion
    // point past the old slot has to come back by one to land where the drop
    // indicator was showing.
    final to = (index > from ? index - 1 : index).clamp(0, tabs.length);
    if (to == from) return _with(root, focusedPaneId: paneId);
    tabs.insert(to, destination);
    return _with(
      _mapPane(root, paneId, (p) => p.copyWith(tabs: tabs)),
      focusedPaneId: paneId,
    );
  }

  /// Moves [destination] out of [fromPaneId] and docks it on [toPaneId]:
  /// [DockZone.center] adds it as a tab there, any edge zone splits the
  /// target pane and puts it in the new half.
  ///
  /// [index] is where a [DockZone.center] drop slots into the target's tab
  /// strip; null appends. It is ignored by the edge zones, which build a new
  /// single-tab pane instead.
  WorkspaceLayout dockTab({
    required String fromPaneId,
    required int destination,
    required String toPaneId,
    required DockZone zone,
    int? index,
  }) {
    final source = _findPane(root, fromPaneId);
    final target = _findPane(root, toPaneId);
    if (source == null || target == null) return this;
    if (!source.tabs.contains(destination)) return this;
    // Dropping a pane's only tab back onto itself, or any tab onto its own
    // tab strip, is a no-op rather than a split into an empty pane.
    if (fromPaneId == toPaneId &&
        (zone == DockZone.center || source.tabs.length < 2)) {
      return _with(root, focusedPaneId: toPaneId);
    }

    final remaining = [...source.tabs]..remove(destination);
    var next = remaining.isEmpty
        ? root
        : _mapPane(
            root,
            fromPaneId,
            (p) => p.copyWith(
              tabs: remaining,
              active: p.active == destination ? remaining.last : p.active,
            ),
          );

    if (zone == DockZone.center) {
      next = _mapPane(next, toPaneId, (p) {
        if (p.tabs.contains(destination)) return p.copyWith(active: destination);
        final tabs = [...p.tabs];
        tabs.insert((index ?? tabs.length).clamp(0, tabs.length), destination);
        return p.copyWith(tabs: tabs, active: destination);
      });
      if (remaining.isEmpty) next = _removePane(next, fromPaneId) ?? next;
      return _with(next, focusedPaneId: toPaneId);
    }

    final newPane = TabsPane(
      id: _nextPaneId(next),
      tabs: [destination],
      active: destination,
    );
    final targetNode = _findPane(next, toPaneId);
    if (targetNode == null) return this;
    final before = zone == DockZone.left || zone == DockZone.top;
    next = _replaceNode(
      next,
      toPaneId,
      SplitPane(
        axis: zone == DockZone.left || zone == DockZone.right
            ? Axis.horizontal
            : Axis.vertical,
        children: before ? [newPane, targetNode] : [targetNode, newPane],
        weights: const [1.0, 1.0],
      ),
    );
    if (remaining.isEmpty) next = _removePane(next, fromPaneId) ?? next;
    return _with(next, focusedPaneId: newPane.id);
  }

  /// Splits [paneId] into two side-by-side (or stacked, for [Axis.vertical])
  /// panes: the existing pane keeps its tabs untouched, and a new pane opens
  /// showing [destination] -- chosen by the caller rather than duplicating
  /// whatever the source pane was already showing, so the split is a second
  /// workspace from the moment it appears. The new pane is focused.
  WorkspaceLayout splitPane(String paneId, Axis axis, int destination) {
    final pane = _findPane(root, paneId);
    if (pane == null) return this;
    final newPane = TabsPane(
      id: _nextPaneId(root),
      tabs: [destination],
      active: destination,
    );
    final next = _replaceNode(
      root,
      paneId,
      SplitPane(axis: axis, children: [pane, newPane], weights: const [1.0, 1.0]),
    );
    return _with(next, focusedPaneId: newPane.id);
  }

  /// Applies a divider drag: redistributes weight between two neighbouring
  /// children of the split that owns [splitPath], leaving the rest alone.
  WorkspaceLayout resizeSplit({
    required List<int> splitPath,
    required int dividerIndex,
    required double firstWeight,
    required double secondWeight,
  }) {
    final next = _mapSplit(root, splitPath, 0, (split) {
      if (dividerIndex < 0 || dividerIndex + 1 >= split.weights.length) {
        return split;
      }
      final weights = [...split.weights];
      weights[dividerIndex] = firstWeight;
      weights[dividerIndex + 1] = secondWeight;
      return SplitPane(
        axis: split.axis,
        children: split.children,
        weights: weights,
      );
    });
    return _with(next);
  }

  String toJsonString() => jsonEncode({
        'version': 1,
        'focused': focusedPaneId,
        'root': root.toJson(),
      });

  /// Restores a saved layout, falling back to the default whenever the stored
  /// JSON is missing, malformed, or written by a build whose destination list
  /// no longer lines up.
  static WorkspaceLayout? fromJsonString(String? source) {
    if (source == null || source.isEmpty) return null;
    try {
      final decoded = jsonDecode(source);
      if (decoded is! Map) return null;
      final rawRoot = decoded['root'];
      if (rawRoot is! Map) return null;
      final root = PaneNode.fromJson(Map<String, dynamic>.from(rawRoot));
      if (root == null) return null;
      final pruned = _prune(root);
      if (pruned == null) return null;
      final focused = decoded['focused'];
      return WorkspaceLayout(
        root: pruned,
        focusedPaneId: focused is String && _findPane(pruned, focused) != null
            ? focused
            : _firstPane(pruned).id,
      );
    } catch (_) {
      return null;
    }
  }
}

// --- tree helpers -----------------------------------------------------------

TabsPane? _findPane(PaneNode node, String id) {
  if (node is TabsPane) return node.id == id ? node : null;
  for (final child in (node as SplitPane).children) {
    final found = _findPane(child, id);
    if (found != null) return found;
  }
  return null;
}

TabsPane _firstPane(PaneNode node) =>
    node is TabsPane ? node : _firstPane((node as SplitPane).children.first);

TabsPane? _paneWithTab(PaneNode node, int destination) {
  if (node is TabsPane) return node.tabs.contains(destination) ? node : null;
  for (final child in (node as SplitPane).children) {
    final found = _paneWithTab(child, destination);
    if (found != null) return found;
  }
  return null;
}

PaneNode _mapPane(PaneNode node, String id, TabsPane Function(TabsPane) edit) {
  if (node is TabsPane) return node.id == id ? edit(node) : node;
  final split = node as SplitPane;
  return SplitPane(
    axis: split.axis,
    children: [for (final c in split.children) _mapPane(c, id, edit)],
    weights: split.weights,
  );
}

PaneNode _replaceNode(PaneNode node, String id, PaneNode replacement) {
  if (node is TabsPane) return node.id == id ? replacement : node;
  final split = node as SplitPane;
  return SplitPane(
    axis: split.axis,
    children: [
      for (final c in split.children) _replaceNode(c, id, replacement)
    ],
    weights: split.weights,
  );
}

PaneNode? _removePane(PaneNode node, String id) {
  if (node is TabsPane) return node.id == id ? null : node;
  final split = node as SplitPane;
  final children = <PaneNode>[];
  final weights = <double>[];
  for (var i = 0; i < split.children.length; i++) {
    final kept = _removePane(split.children[i], id);
    if (kept != null) {
      children.add(kept);
      weights.add(split.weights[i]);
    }
  }
  if (children.isEmpty) return null;
  if (children.length == 1) return children.first;
  return SplitPane(axis: split.axis, children: children, weights: weights);
}

/// Drops empty panes and collapses any split left with a single child, so the
/// tree never accumulates dead nodes as tabs are dragged around.
PaneNode? _prune(PaneNode node) {
  if (node is TabsPane) return node.tabs.isEmpty ? null : node;
  final split = node as SplitPane;
  final children = <PaneNode>[];
  final weights = <double>[];
  for (var i = 0; i < split.children.length; i++) {
    final kept = _prune(split.children[i]);
    if (kept != null) {
      children.add(kept);
      weights.add(i < split.weights.length ? split.weights[i] : 1.0);
    }
  }
  if (children.isEmpty) return null;
  if (children.length == 1) return children.first;
  return SplitPane(axis: split.axis, children: children, weights: weights);
}

/// Rebuilds the split reached by following [path] (child indices from the
/// root) through [edit]; splits elsewhere in the tree are shared unchanged.
PaneNode _mapSplit(
  PaneNode node,
  List<int> path,
  int depth,
  SplitPane Function(SplitPane) edit,
) {
  if (node is! SplitPane) return node;
  if (depth == path.length) return edit(node);
  final index = path[depth];
  if (index < 0 || index >= node.children.length) return node;
  final children = [...node.children];
  children[index] = _mapSplit(children[index], path, depth + 1, edit);
  return SplitPane(axis: node.axis, children: children, weights: node.weights);
}

String _nextPaneId(PaneNode root) {
  final taken = root.paneIds;
  var i = taken.length;
  while (taken.contains('pane-$i')) {
    i++;
  }
  return 'pane-$i';
}
