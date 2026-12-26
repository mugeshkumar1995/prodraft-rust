import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart' show kMiddleMouseButton;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../config/app_theme.dart';
import '../../../../shared/providers/focus_mode_provider.dart';
import '../../../project/presentation/workspace_destinations.dart';
import '../models/workspace_layout.dart';
import '../providers/workspace_layout_provider.dart';

/// Desktop-only workspace: renders the project's pane tree and each pane's
/// tab strip. Every change goes through [workspaceLayoutProvider], which
/// persists it.
///
/// Panes are created by splitting (the "..." menu, right-clicking a tab, or
/// dropping a tab on a pane's edge) and resized by dragging their divider.
/// Tabs themselves are draggable: sideways within a strip to reorder, onto
/// another pane's strip to move, or onto a pane's edge to split it -- see
/// [_TabDrag], [_TabStrip], and [_PaneDropZone].
///
/// Destination bodies come from [buildDestination] and are kept alive per pane
/// in an [IndexedStack]; each is wrapped in a [GlobalKey] so a pane update
/// reuses its element rather than rebuilding it, preserving scroll position
/// and editor state.
class WorkspaceDockArea extends ConsumerStatefulWidget {
  final String projectId;
  final Widget Function(int destination) buildDestination;

  const WorkspaceDockArea({
    Key? key,
    required this.projectId,
    required this.buildDestination,
  }) : super(key: key);

  @override
  ConsumerState<WorkspaceDockArea> createState() => _WorkspaceDockAreaState();
}

class _WorkspaceDockAreaState extends ConsumerState<WorkspaceDockArea> {
  // Keyed by "paneId-destination" rather than destination alone: the same
  // destination can be open in more than one pane at once (nothing stops a
  // split from picking a destination another pane already has open), and two
  // simultaneously-live widgets can never share one GlobalKey.
  final Map<String, GlobalKey> _bodyKeys = {};

  Widget _body(String paneId, int destination) => KeyedSubtree(
        key: _bodyKeys.putIfAbsent('$paneId-$destination', () => GlobalKey()),
        child: widget.buildDestination(destination),
      );

  @override
  Widget build(BuildContext context) {
    final layout = ref.watch(workspaceLayoutProvider(widget.projectId));
    return _buildNode(layout, layout.root, const []);
  }

  Widget _buildNode(WorkspaceLayout layout, PaneNode node, List<int> path) {
    final notifier = ref.read(workspaceLayoutProvider(widget.projectId).notifier);
    if (node is TabsPane) {
      return _TabsPaneView(
        pane: node,
        focused: layout.focusedPaneId == node.id,
        maximized: layout.maximizedPaneId == node.id,
        // Maximize only means something once there's more than one pane to
        // expand over, so a single-pane layout leaves it out of the menu.
        canMaximize: layout.root is! TabsPane,
        buildBody: (destination) => _body(node.id, destination),
        notifier: notifier,
      );
    }
    final split = node as SplitPane;

    // While a pane is maximized, the branch holding it takes the whole area
    // and its siblings go `Offstage` rather than being dropped: they stay in
    // the element tree, so scroll offsets and editor state survive maximizing
    // and restoring.
    final maximized = layout.maximizedPaneId;
    if (maximized != null) {
      final index =
          split.children.indexWhere((c) => c.paneIds.contains(maximized));
      if (index >= 0) {
        return Stack(
          children: [
            _buildNode(layout, split.children[index], [...path, index]),
            for (var i = 0; i < split.children.length; i++)
              if (i != index)
                Offstage(
                    child:
                        _buildNode(layout, split.children[i], [...path, i])),
          ],
        );
      }
    }

    return _SplitView(
      split: split,
      splitPath: path,
      notifier: notifier,
      buildChild: (index, child) =>
          _buildNode(layout, child, [...path, index]),
    );
  }
}

/// A split node: lays its children out along one axis at the stored
/// proportions, separated by a divider that can be dragged to resize them.
class _SplitView extends StatefulWidget {
  final SplitPane split;

  /// Child indices from the root down to this split, so a divider drag can
  /// tell [WorkspaceLayoutNotifier.resizeSplit] which split it belongs to.
  final List<int> splitPath;

  final WorkspaceLayoutNotifier notifier;
  final Widget Function(int index, PaneNode child) buildChild;

  const _SplitView({
    required this.split,
    required this.splitPath,
    required this.notifier,
    required this.buildChild,
  });

  @override
  State<_SplitView> createState() => _SplitViewState();
}

class _SplitViewState extends State<_SplitView> {
  /// Weights while a divider is being dragged. Kept local rather than pushed
  /// through [WorkspaceLayoutNotifier] on every pixel of movement, so
  /// dragging doesn't spam a state update (and a SharedPreferences write) per
  /// frame -- those only happen once, when the drag ends.
  List<double>? _liveWeights;

  @override
  Widget build(BuildContext context) {
    final split = widget.split;
    final isRow = split.axis == Axis.horizontal;
    final stored = split.weights;
    final storedSum = stored.fold<double>(0, (a, b) => a + b);
    final baseWeights =
        storedSum > 0 ? stored : List.filled(stored.length, 1.0);
    final weights = _liveWeights ?? baseWeights;

    return LayoutBuilder(builder: (context, constraints) {
      final totalExtent = (isRow ? constraints.maxWidth : constraints.maxHeight) -
          (split.children.length - 1) * kPaneDividerThickness;
      final weightSum = weights.fold<double>(0, (a, b) => a + b);
      final pixelPerWeight = weightSum > 0 ? totalExtent / weightSum : 0.0;
      final minWeight = pixelPerWeight > 0
          ? (isRow ? kMinPaneWidth : kMinPaneHeight) / pixelPerWeight
          : 0.0;

      final children = <Widget>[];
      for (var i = 0; i < split.children.length; i++) {
        if (i > 0) {
          final dividerIndex = i - 1;
          children.add(_PaneDivider(
            isRow: isRow,
            onDragUpdate: (deltaPx) {
              if (pixelPerWeight <= 0) return;
              final base = _liveWeights ?? baseWeights;
              final deltaWeight = deltaPx / pixelPerWeight;
              final first = base[dividerIndex] + deltaWeight;
              final second = base[dividerIndex + 1] - deltaWeight;
              if (first < minWeight || second < minWeight) return;
              final next = [...base];
              next[dividerIndex] = first;
              next[dividerIndex + 1] = second;
              setState(() => _liveWeights = next);
            },
            onDragEnd: () {
              final live = _liveWeights;
              if (live != null) {
                widget.notifier.resizeSplit(
                  splitPath: widget.splitPath,
                  dividerIndex: dividerIndex,
                  firstWeight: live[dividerIndex],
                  secondWeight: live[dividerIndex + 1],
                );
              }
              setState(() => _liveWeights = null);
            },
          ));
        }
        children.add(Expanded(
          flex: (weights[i] * 1000).round().clamp(1, 1000000),
          child: widget.buildChild(i, split.children[i]),
        ));
      }

      return Flex(direction: split.axis, children: children);
    });
  }
}

/// The draggable line between two panes: a thin visible bar inside a wider
/// invisible hit area (dragging a 5px line is fiddly), with a resize cursor
/// and an accent highlight while hovered or dragged.
class _PaneDivider extends StatefulWidget {
  final bool isRow;
  final void Function(double deltaPx) onDragUpdate;
  final VoidCallback onDragEnd;

  const _PaneDivider({
    required this.isRow,
    required this.onDragUpdate,
    required this.onDragEnd,
  });

  @override
  State<_PaneDivider> createState() => _PaneDividerState();
}

class _PaneDividerState extends State<_PaneDivider> {
  bool _hovering = false;
  bool _dragging = false;

  @override
  Widget build(BuildContext context) {
    final notion = context.notion;
    final accent = Theme.of(context).colorScheme.primary;
    final highlighted = _hovering || _dragging;

    return MouseRegion(
      cursor: widget.isRow
          ? SystemMouseCursors.resizeColumn
          : SystemMouseCursors.resizeRow,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart:
            widget.isRow ? (_) => setState(() => _dragging = true) : null,
        onHorizontalDragUpdate:
            widget.isRow ? (d) => widget.onDragUpdate(d.delta.dx) : null,
        onHorizontalDragEnd: widget.isRow
            ? (_) {
                setState(() => _dragging = false);
                widget.onDragEnd();
              }
            : null,
        onVerticalDragStart:
            widget.isRow ? null : (_) => setState(() => _dragging = true),
        onVerticalDragUpdate:
            widget.isRow ? null : (d) => widget.onDragUpdate(d.delta.dy),
        onVerticalDragEnd: widget.isRow
            ? null
            : (_) {
                setState(() => _dragging = false);
                widget.onDragEnd();
              },
        child: Container(
          width: widget.isRow ? kPaneDividerThickness + 4 : null,
          height: widget.isRow ? null : kPaneDividerThickness + 4,
          color: Colors.transparent,
          alignment: Alignment.center,
          child: Container(
            width: widget.isRow ? kPaneDividerThickness : null,
            height: widget.isRow ? null : kPaneDividerThickness,
            color: highlighted ? accent : notion.border,
          ),
        ),
      ),
    );
  }
}

/// What a tab drag carries: the tab, the pane it left, and the geometry a
/// drop target needs -- [size] to compare the dragged tab's centre against its
/// neighbours, and [grab] (where inside the tab the pointer went down) to
/// recover the pointer from the feedback's top-left corner, which is what
/// [DragTargetDetails.offset] reports.
///
/// Deliberately mutable and owned by [_WorkspaceTabState]: [Draggable] reads
/// `data` when the drag actually starts, but the geometry isn't known until
/// the pointer lands, which is after the last build. Updating the one instance
/// in place is what lets both values be current by then.
class _TabDrag {
  String paneId;
  int destination;

  /// Filled in when the pointer lands on the tab. The starting values only
  /// stand in for the frame before that, and for the rare case where the tab's
  /// box can't be measured.
  Size size = const Size(120, kTabStripHeight);
  Offset grab = Offset.zero;

  _TabDrag({required this.paneId, required this.destination});

  /// The pointer's global position, given a drag target's report of where the
  /// feedback widget's top-left corner currently sits.
  Offset pointerFrom(Offset feedbackTopLeft) => feedbackTopLeft + grab;

  /// The dragged tab's horizontal centre, which is what decides the slot it
  /// drops into -- the same rule a browser's tab strip uses.
  double centerXFrom(Offset feedbackTopLeft) =>
      feedbackTopLeft.dx + size.width / 2;
}

/// A leaf pane: its tab strip plus the body of whichever tab is active.
class _TabsPaneView extends ConsumerWidget {
  final TabsPane pane;
  final bool focused;
  final bool maximized;

  /// Whether the pane menu offers maximize -- only meaningful once the layout
  /// has more than one pane.
  final bool canMaximize;

  final Widget Function(int destination) buildBody;
  final WorkspaceLayoutNotifier notifier;

  const _TabsPaneView({
    required this.pane,
    required this.focused,
    required this.maximized,
    required this.canMaximize,
    required this.buildBody,
    required this.notifier,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeIndex = pane.tabs.indexOf(pane.active);
    // Focus Mode is meant to be full screen, so the strip goes too -- the
    // menu bar and status bar are already hidden by then, leaving only the
    // destination's own chrome.
    final focusMode = ref.watch(focusModeProvider);

    // Every opened destination stays built in the stack so its scroll offset
    // and editor state survive switching away and back -- only the active
    // one is painted.
    final body = Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) {
        if (!focused) notifier.focusPane(pane.id);
      },
      child: IndexedStack(
        index: activeIndex < 0 ? 0 : activeIndex,
        children: [
          for (final destination in pane.tabs) buildBody(destination),
        ],
      ),
    );

    return Container(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Column(
        children: [
          // Hidden rather than dropped from the list: the body below is
          // matched by position, so shortening the list would tear the
          // destination down and rebuild it on every Focus Mode toggle (see
          // the same note in `app_shell.dart`).
          Visibility(
            visible: !focusMode,
            child: _TabStrip(
              pane: pane,
              focused: focused,
              maximized: maximized,
              canMaximize: canMaximize,
              onSelect: (destination) =>
                  notifier.activateTab(pane.id, destination),
              onClose: (destination) => notifier.closeTab(pane.id, destination),
              onCloseOthers: (destination) =>
                  notifier.closeOtherTabs(pane.id, destination),
              onToggleMaximize: () => notifier.toggleMaximize(pane.id),
              onSplitRight: (destination) =>
                  notifier.splitPane(pane.id, Axis.horizontal, destination),
              onSplitDown: (destination) =>
                  notifier.splitPane(pane.id, Axis.vertical, destination),
              onDrop: (drag, index) => _dropOnStrip(drag, index),
            ),
          ),
          Expanded(
            child: Stack(
              children: [
                body,
                // Above the body so a dragged tab reaches it, but hit-test
                // translucent, so ordinary clicks still land on the content
                // underneath (see [_PaneDropZone]).
                Positioned.fill(
                  child: _PaneDropZone(
                    onDrop: (drag, zone) => notifier.dockTab(
                      fromPaneId: drag.paneId,
                      destination: drag.destination,
                      toPaneId: pane.id,
                      zone: zone,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// A tab dropped on this pane's strip: a slide within the same pane is a
  /// reorder, anything from another pane moves in at that slot.
  void _dropOnStrip(_TabDrag drag, int index) {
    if (drag.paneId == pane.id) {
      notifier.reorderTab(pane.id, drag.destination, index);
    } else {
      notifier.dockTab(
        fromPaneId: drag.paneId,
        destination: drag.destination,
        toPaneId: pane.id,
        zone: DockZone.center,
        index: index,
      );
    }
  }
}

/// Covers a pane's body while a tab is being dragged: near an edge it offers
/// to split the pane and put the tab in the new half, anywhere else it docks
/// the tab into this pane's strip. The zone under the pointer is previewed as
/// a tinted rectangle showing the space the tab would take.
///
/// The overlay sits above the pane's content but never steals from it: a
/// [DragTarget] hit-tests translucently, so it registers itself for drags
/// while ordinary pointer events keep falling through to the body behind it.
class _PaneDropZone extends StatefulWidget {
  final void Function(_TabDrag drag, DockZone zone) onDrop;

  const _PaneDropZone({required this.onDrop});

  @override
  State<_PaneDropZone> createState() => _PaneDropZoneState();
}

class _PaneDropZoneState extends State<_PaneDropZone> {
  DockZone? _zone;

  /// Which zone a pointer at [local] falls in. Whichever edge it is nearest
  /// wins -- comparing distances rather than testing edges in a fixed order
  /// keeps the corners from always resolving to the same side -- and edges
  /// that would split the pane below the minimum size fall back to the centre.
  DockZone _zoneFor(Offset local, Size size) {
    final fractions = <DockZone, double>{
      if (size.width / 2 >= kMinPaneWidth) ...{
        DockZone.left: local.dx / size.width,
        DockZone.right: 1 - local.dx / size.width,
      },
      if (size.height / 2 >= kMinPaneHeight) ...{
        DockZone.top: local.dy / size.height,
        DockZone.bottom: 1 - local.dy / size.height,
      },
    };
    var best = DockZone.center;
    var nearest = kDockEdgeFraction;
    fractions.forEach((zone, fraction) {
      if (fraction < nearest) {
        nearest = fraction;
        best = zone;
      }
    });
    return best;
  }

  void _updateZone(Offset feedbackTopLeft, _TabDrag drag) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final zone = _zoneFor(box.globalToLocal(drag.pointerFrom(feedbackTopLeft)),
        box.size);
    if (zone != _zone) setState(() => _zone = zone);
  }

  @override
  Widget build(BuildContext context) {
    return DragTarget<_TabDrag>(
      onWillAcceptWithDetails: (details) {
        _updateZone(details.offset, details.data);
        return true;
      },
      onMove: (details) => _updateZone(details.offset, details.data),
      onLeave: (_) => setState(() => _zone = null),
      onAcceptWithDetails: (details) {
        final zone = _zone;
        setState(() => _zone = null);
        if (zone != null) widget.onDrop(details.data, zone);
      },
      builder: (context, candidate, _) {
        final zone = _zone;
        if (zone == null || candidate.isEmpty) return const SizedBox.expand();
        return _DockPreview(zone: zone);
      },
    );
  }
}

/// The tinted rectangle showing where a dropped tab would land: the whole pane
/// for a centre drop, or the half the new pane would occupy for an edge one.
class _DockPreview extends StatelessWidget {
  final DockZone zone;

  const _DockPreview({required this.zone});

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final fill = Container(
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.14),
        border: Border.all(color: accent, width: 2),
      ),
    );
    if (zone == DockZone.center) return fill;
    final horizontal = zone == DockZone.left || zone == DockZone.right;
    return Align(
      alignment: switch (zone) {
        DockZone.left => Alignment.centerLeft,
        DockZone.right => Alignment.centerRight,
        DockZone.top => Alignment.topCenter,
        _ => Alignment.bottomCenter,
      },
      child: FractionallySizedBox(
        widthFactor: horizontal ? 0.5 : 1,
        heightFactor: horizontal ? 1 : 0.5,
        child: fill,
      ),
    );
  }
}

/// A pane's row of open tabs, sized like an editor's dock header rather than
/// a Material tab bar: short and small-typed, but with a per-tab close button
/// so an open destination reads as something you can dismiss. Middle-click
/// closes too, and the pane menu owns "close others" and maximizing.
///
/// Always visible, even on a single-pane layout: the menu bar's destination
/// row is the *launcher* (every destination, opened on click) while this strip
/// is what's actually open -- the same split as an editor's file explorer and
/// its tab bar.
class _TabStrip extends StatefulWidget {
  final TabsPane pane;
  final bool focused;
  final bool maximized;
  final bool canMaximize;
  final void Function(int destination) onSelect;
  final void Function(int destination) onClose;
  final void Function(int destination) onCloseOthers;
  final VoidCallback onToggleMaximize;

  /// Splits the pane along the given axis, opening the chosen destination in
  /// the new pane. Bound by the caller; the destination itself comes from
  /// the strip's split menu, which is what actually invokes these.
  final void Function(int destination) onSplitRight;
  final void Function(int destination) onSplitDown;

  /// A tab dropped on this strip, with the slot it landed in.
  final void Function(_TabDrag drag, int index) onDrop;

  const _TabStrip({
    required this.pane,
    required this.focused,
    required this.maximized,
    required this.canMaximize,
    required this.onSelect,
    required this.onClose,
    required this.onCloseOthers,
    required this.onToggleMaximize,
    required this.onSplitRight,
    required this.onSplitDown,
    required this.onDrop,
  });

  @override
  State<_TabStrip> createState() => _TabStripState();
}

class _TabStripState extends State<_TabStrip> {
  /// Slot a dragged tab would drop into, or null when nothing is over the
  /// strip. The strip opens a gap there so the drop point reads the way a
  /// browser's does.
  int? _dropIndex;

  /// Width of that gap: the dragged tab's own width, so tabs slide by exactly
  /// as much as the tab about to take the space.
  double _dropWidth = 0;

  /// One key per open destination, so a drag can measure where each tab
  /// currently sits -- the strip scrolls, so the positions can't be derived
  /// from the tab list alone.
  final Map<int, GlobalKey> _tabKeys = {};

  GlobalKey _keyFor(int destination) =>
      _tabKeys.putIfAbsent(destination, () => GlobalKey());

  /// The slot the dragged tab's centre currently falls in. Tabs are compared
  /// by their midpoints, so a tab takes a slot once it is more than halfway
  /// past its neighbour.
  ///
  /// The tab being dragged is skipped rather than measured: within its own
  /// strip it collapses to nothing while it's in the air, so its "position"
  /// would just follow the gap around. Its slot still counts, which is what
  /// makes the returned index line up with the pane's current tab list.
  int _indexFor(_TabDrag drag, Offset feedbackTopLeft) {
    final tabs = widget.pane.tabs;
    final centerX = drag.centerXFrom(feedbackTopLeft);
    for (var i = 0; i < tabs.length; i++) {
      if (drag.paneId == widget.pane.id && tabs[i] == drag.destination) {
        continue;
      }
      final box =
          _tabKeys[tabs[i]]?.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) continue;
      if (centerX < box.localToGlobal(Offset(box.size.width / 2, 0)).dx) {
        return i;
      }
    }
    return tabs.length;
  }

  void _updateDrop(_TabDrag drag, Offset feedbackTopLeft) {
    final index = _indexFor(drag, feedbackTopLeft);
    if (index == _dropIndex && drag.size.width == _dropWidth) return;
    setState(() {
      _dropIndex = index;
      _dropWidth = drag.size.width;
    });
  }

  @override
  Widget build(BuildContext context) {
    final notion = context.notion;
    final pane = widget.pane;
    return Container(
      height: kTabStripHeight,
      decoration: BoxDecoration(
        color: notion.sidebar,
        border: Border(bottom: BorderSide(color: notion.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: DragTarget<_TabDrag>(
              onWillAcceptWithDetails: (details) {
                _updateDrop(details.data, details.offset);
                return true;
              },
              onMove: (details) => _updateDrop(details.data, details.offset),
              onLeave: (_) => setState(() => _dropIndex = null),
              onAcceptWithDetails: (details) {
                final index = _dropIndex;
                setState(() => _dropIndex = null);
                if (index != null) widget.onDrop(details.data, index);
              },
              builder: (context, candidate, _) => SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (var i = 0; i < pane.tabs.length; i++) ...[
                      if (_dropIndex == i) _dropGap(),
                      _tab(context, pane.tabs[i]),
                    ],
                    if (_dropIndex == pane.tabs.length) _dropGap(),
                  ],
                ),
              ),
            ),
          ),
          _PaneMenu(
            activeLabel: kWorkspaceDestinations[pane.active].label,
            maximized: widget.maximized,
            canMaximize: widget.canMaximize,
            canClose: pane.tabs.length > 1,
            onClose: () => widget.onClose(pane.active),
            onCloseOthers: () => widget.onCloseOthers(pane.active),
            onToggleMaximize: widget.onToggleMaximize,
            onSplitRight: () => _openSplitMenu(context, Axis.horizontal),
            onSplitDown: () => _openSplitMenu(context, Axis.vertical),
          ),
        ],
      ),
    );
  }

  Widget _tab(BuildContext context, int destination) {
    final pane = widget.pane;
    return _WorkspaceTab(
      key: ValueKey(destination),
      tabKey: _keyFor(destination),
      paneId: pane.id,
      destination: destination,
      active: destination == pane.active,
      paneFocused: widget.focused,
      // The last remaining tab keeps its X hidden: closing it would leave the
      // pane with nothing to show.
      closable: pane.tabs.length > 1,
      onSelect: () => widget.onSelect(destination),
      onClose: () => widget.onClose(destination),
      onToggleMaximize: widget.canMaximize ? widget.onToggleMaximize : null,
      onShowContextMenu: (position) => _showTabContextMenu(
        context: context,
        position: position,
        destination: destination,
      ),
    );
  }

  /// The space held open at the drop slot, marked with an accent edge so the
  /// gap reads as "the tab goes here" rather than as a rendering gap.
  Widget _dropGap() {
    final accent = Theme.of(context).colorScheme.primary;
    return Container(
      width: _dropWidth,
      height: kTabStripHeight,
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.10),
        border: Border(left: BorderSide(color: accent, width: 2)),
      ),
    );
  }

  /// Opens a menu of every workspace destination and, once one is picked,
  /// splits the pane along [axis] with that destination in the new half --
  /// so the second pane starts out as a deliberate choice, not a copy of
  /// whatever the source pane happened to be showing.
  void _openSplitMenu(BuildContext context, Axis axis) {
    final box = context.findRenderObject() as RenderBox;
    final anchor = box.localToGlobal(Offset(box.size.width, 0));
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox;
    showMenu<int>(
      context: context,
      position: RelativeRect.fromRect(
        anchor & const Size(1, 1),
        Offset.zero & overlay.size,
      ),
      constraints: const BoxConstraints(minWidth: 200),
      items: [
        for (var i = 0; i < kWorkspaceDestinations.length; i++)
          PopupMenuItem<int>(
            value: i,
            height: 34,
            child: _paneMenuRow(
              kWorkspaceDestinations[i].icon,
              kWorkspaceDestinations[i].label,
            ),
          ),
      ],
    ).then((destination) {
      if (destination == null) return;
      if (axis == Axis.horizontal) {
        widget.onSplitRight(destination);
      } else {
        widget.onSplitDown(destination);
      }
    });
  }

  /// Right-click on a tab: the same actions as the pane's "..." menu, plus
  /// they act on the tab under the cursor rather than always the active one.
  void _showTabContextMenu({
    required BuildContext context,
    required Offset position,
    required int destination,
  }) {
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox;
    showMenu<VoidCallback>(
      context: context,
      position: RelativeRect.fromRect(
        position & const Size(1, 1),
        Offset.zero & overlay.size,
      ),
      constraints: const BoxConstraints(minWidth: 190),
      items: [
        PopupMenuItem<VoidCallback>(
          value: () => widget.onClose(destination),
          enabled: widget.pane.tabs.length > 1,
          height: 34,
          child: _paneMenuRow(
              Icons.close, 'Close ${kWorkspaceDestinations[destination].label}'),
        ),
        PopupMenuItem<VoidCallback>(
          value: () => widget.onCloseOthers(destination),
          enabled: widget.pane.tabs.length > 1,
          height: 34,
          child: _paneMenuRow(Icons.clear_all, 'Close other tabs'),
        ),
        const PopupMenuDivider(),
        PopupMenuItem<VoidCallback>(
          value: () => _openSplitMenu(context, Axis.horizontal),
          height: 34,
          child: _paneMenuRow(Icons.vertical_split, 'Split right'),
        ),
        PopupMenuItem<VoidCallback>(
          value: () => _openSplitMenu(context, Axis.vertical),
          height: 34,
          child: _paneMenuRow(Icons.horizontal_split, 'Split down'),
        ),
        if (widget.canMaximize) ...[
          const PopupMenuDivider(),
          PopupMenuItem<VoidCallback>(
            value: widget.onToggleMaximize,
            height: 34,
            child: _paneMenuRow(
              widget.maximized ? Icons.close_fullscreen : Icons.open_in_full,
              widget.maximized ? 'Restore panes' : 'Maximize pane',
            ),
          ),
        ],
      ],
    ).then((action) => action?.call());
  }
}

/// A menu row shared by [_PaneMenu] and the tab strip's right-click menu:
/// an icon plus a label, sized to match the strip's small type.
Widget _paneMenuRow(IconData icon, String label) {
  return Row(
    children: [
      Icon(icon, size: 12),
      const SizedBox(width: 9),
      Flexible(
        child: Text(
          label,
          style: const TextStyle(fontSize: 12),
          overflow: TextOverflow.ellipsis,
        ),
      ),
    ],
  );
}

/// The strip's right-hand menu: close the active tab, close the rest, split
/// the pane, or maximize it.
class _PaneMenu extends StatelessWidget {
  final String activeLabel;
  final bool maximized;
  final bool canMaximize;
  final bool canClose;
  final VoidCallback onClose;
  final VoidCallback onCloseOthers;
  final VoidCallback onToggleMaximize;
  final VoidCallback onSplitRight;
  final VoidCallback onSplitDown;

  const _PaneMenu({
    required this.activeLabel,
    required this.maximized,
    required this.canMaximize,
    required this.canClose,
    required this.onClose,
    required this.onCloseOthers,
    required this.onToggleMaximize,
    required this.onSplitRight,
    required this.onSplitDown,
  });

  @override
  Widget build(BuildContext context) {
    final notion = context.notion;
    return PopupMenuButton<VoidCallback>(
      tooltip: 'Pane options',
      position: PopupMenuPosition.under,
      padding: EdgeInsets.zero,
      splashRadius: 14,
      iconSize: 12,
      icon: Icon(Icons.more_vert, size: 12, color: notion.faint),
      constraints: const BoxConstraints(minWidth: 190),
      onSelected: (action) => action(),
      itemBuilder: (context) => [
        PopupMenuItem<VoidCallback>(
          value: onClose,
          enabled: canClose,
          height: 34,
          child: _paneMenuRow(Icons.close, 'Close $activeLabel'),
        ),
        PopupMenuItem<VoidCallback>(
          value: onCloseOthers,
          enabled: canClose,
          height: 34,
          child: _paneMenuRow(Icons.clear_all, 'Close other tabs'),
        ),
        const PopupMenuDivider(),
        PopupMenuItem<VoidCallback>(
          value: onSplitRight,
          height: 34,
          child: _paneMenuRow(Icons.vertical_split, 'Split right'),
        ),
        PopupMenuItem<VoidCallback>(
          value: onSplitDown,
          height: 34,
          child: _paneMenuRow(Icons.horizontal_split, 'Split down'),
        ),
        if (canMaximize) ...[
          const PopupMenuDivider(),
          PopupMenuItem<VoidCallback>(
            value: onToggleMaximize,
            height: 34,
            child: _paneMenuRow(
              maximized ? Icons.close_fullscreen : Icons.open_in_full,
              maximized ? 'Restore panes' : 'Maximize pane',
            ),
          ),
        ],
      ],
    );
  }
}

/// One open destination in the strip: its icon, its label, and a close button
/// that fades in on hover (and stays put on the active tab, the way editor
/// tabs do). Middle-click closes as well, and dragging it picks it up -- along
/// its own strip to reorder, onto another pane to move or split it.
class _WorkspaceTab extends StatefulWidget {
  /// Held by [_TabStripState] so a drag can measure where this tab sits.
  /// Attached above the [Draggable] so it still resolves while the tab is in
  /// the air and its place in the strip has collapsed.
  final GlobalKey tabKey;

  /// The pane this tab is leaving, carried in the drag so the drop target can
  /// tell a reorder from a move.
  final String paneId;

  final int destination;
  final bool active;
  final bool paneFocused;

  /// False for a pane's last remaining tab -- there'd be nothing left to show
  /// after closing it, so the button is hidden rather than shown as a no-op.
  final bool closable;

  final VoidCallback onSelect;
  final VoidCallback onClose;

  /// Null when maximizing isn't available (single-pane layout), which also
  /// leaves double-click doing nothing rather than silently toggling state
  /// that has no visible effect.
  final VoidCallback? onToggleMaximize;

  /// Right-click: opens the same actions as the pane's "..." menu, for this
  /// tab specifically. Called with the click's screen position.
  final void Function(Offset position) onShowContextMenu;

  const _WorkspaceTab({
    Key? key,
    required this.tabKey,
    required this.paneId,
    required this.destination,
    required this.active,
    required this.paneFocused,
    required this.closable,
    required this.onSelect,
    required this.onClose,
    required this.onToggleMaximize,
    required this.onShowContextMenu,
  }) : super(key: key);

  @override
  State<_WorkspaceTab> createState() => _WorkspaceTabState();
}

class _WorkspaceTabState extends State<_WorkspaceTab> {
  bool _hovering = false;

  /// This tab's drag payload, kept as one long-lived instance so the geometry
  /// recorded when the pointer lands is still there when the drag starts and
  /// [Draggable] reads it.
  late final _TabDrag _drag =
      _TabDrag(paneId: widget.paneId, destination: widget.destination);

  @override
  Widget build(BuildContext context) {
    // The strip rebuilds tabs in place as they move around, so keep the
    // payload pointing at whatever this slot now holds.
    _drag
      ..paneId = widget.paneId
      ..destination = widget.destination;

    return KeyedSubtree(
      key: widget.tabKey,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovering = true),
        onExit: (_) => setState(() => _hovering = false),
        cursor: SystemMouseCursors.click,
        child: Listener(
          onPointerDown: (event) {
            // Middle-click closes, the way editor and browser tabs do.
            if (event.buttons == kMiddleMouseButton && widget.closable) {
              widget.onClose();
              return;
            }
            final box = context.findRenderObject() as RenderBox?;
            if (box != null && box.hasSize) {
              _drag
                ..size = box.size
                ..grab = event.localPosition;
            }
          },
          child: Draggable<_TabDrag>(
            data: _drag,
            // Dragging a tab raises it first, so what's under the cursor is
            // also what the pane is showing -- browser and editor tabs both
            // behave this way.
            onDragStarted: widget.onSelect,
            // The tab's place in the strip closes up while it's in the air;
            // the strip opens a gap wherever it would land instead.
            childWhenDragging: const SizedBox.shrink(),
            feedback: Material(
              color: Colors.transparent,
              child: SizedBox(
                height: kTabStripHeight,
                child: Opacity(opacity: 0.85, child: _tabBody(context)),
              ),
            ),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onSelect,
              onDoubleTap: widget.onToggleMaximize,
              onSecondaryTapDown: (details) =>
                  widget.onShowContextMenu(details.globalPosition),
              child: _tabBody(context),
            ),
          ),
        ),
      ),
    );
  }

  Widget _tabBody(BuildContext context) {
    final notion = context.notion;
    final accent = Theme.of(context).colorScheme.primary;
    final dest = kWorkspaceDestinations[widget.destination];
    final active = widget.active;
    final foreground =
        active ? Theme.of(context).colorScheme.onSurface : notion.muted;

    return Container(
      padding: EdgeInsets.fromLTRB(9, 0, widget.closable ? 3 : 9, 0),
      decoration: BoxDecoration(
        color: active
            ? Theme.of(context).scaffoldBackgroundColor
            : _hovering
                ? notion.hover
                : Colors.transparent,
        border: Border(
          right: BorderSide(color: notion.border),
          top: BorderSide(
            color: active && widget.paneFocused ? accent : Colors.transparent,
            width: 2,
          ),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            active ? dest.selectedIcon : dest.icon,
            size: 12,
            color: active ? accent : notion.faint,
          ),
          const SizedBox(width: 6),
          Text(
            dest.label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: active ? FontWeight.normal : FontWeight.w500,
              color: foreground,
            ),
          ),
          if (widget.closable) ...[
            const SizedBox(width: 4),
            // Kept in the layout even while invisible so hovering a tab
            // doesn't nudge its neighbours sideways -- and ignored by
            // hit-testing then, so a tap in that spot still selects the
            // tab instead of hitting a button nobody can see.
            Opacity(
              opacity: _hovering || active ? 1 : 0,
              child: IgnorePointer(
                ignoring: !(_hovering || active),
                child: _TabCloseButton(
                  color: foreground,
                  onClose: widget.onClose,
                  tooltip: 'Close ${dest.label}',
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TabCloseButton extends StatefulWidget {
  final Color color;
  final VoidCallback onClose;
  final String tooltip;

  const _TabCloseButton({
    required this.color,
    required this.onClose,
    required this.tooltip,
  });

  @override
  State<_TabCloseButton> createState() => _TabCloseButtonState();
}

class _TabCloseButtonState extends State<_TabCloseButton> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final notion = context.notion;
    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 600),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovering = true),
        onExit: (_) => setState(() => _hovering = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onClose,
          child: Container(
            width: 17,
            height: 17,
            decoration: BoxDecoration(
              color: _hovering ? notion.hover : Colors.transparent,
              borderRadius: BorderRadius.circular(3),
            ),
            child: Icon(Icons.close, size: 12, color: widget.color),
          ),
        ),
      ),
    );
  }
}
