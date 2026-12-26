import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prodraft/features/shell/presentation/models/workspace_layout.dart';

/// The index arithmetic behind dragging tabs around: a drop reports the slot
/// its indicator was sitting in, which is a position in the pane's *current*
/// tab list, and the model has to land the tab exactly there.
void main() {
  TabsPane paneOf(WorkspaceLayout layout, String id) =>
      _panes(layout.root).firstWhere((p) => p.id == id);

  WorkspaceLayout threeTabs() => const WorkspaceLayout(
        root: TabsPane(id: 'pane-0', tabs: [0, 1, 2], active: 0),
        focusedPaneId: 'pane-0',
      );

  group('reorderTab', () {
    test('moves a tab forward, accounting for its own slot closing up', () {
      final layout = threeTabs().reorderTab('pane-0', 0, 2);
      expect(paneOf(layout, 'pane-0').tabs, [1, 0, 2]);
    });

    test('moves a tab to the end', () {
      final layout = threeTabs().reorderTab('pane-0', 0, 3);
      expect(paneOf(layout, 'pane-0').tabs, [1, 2, 0]);
    });

    test('moves a tab backward', () {
      final layout = threeTabs().reorderTab('pane-0', 2, 0);
      expect(paneOf(layout, 'pane-0').tabs, [2, 0, 1]);
    });

    test('dropping a tab back where it started changes nothing', () {
      final layout = threeTabs();
      expect(paneOf(layout.reorderTab('pane-0', 1, 1), 'pane-0').tabs,
          [0, 1, 2]);
      expect(paneOf(layout.reorderTab('pane-0', 1, 2), 'pane-0').tabs,
          [0, 1, 2]);
    });

    test('leaves the active tab and the tab set alone', () {
      final layout = threeTabs().reorderTab('pane-0', 0, 3);
      expect(paneOf(layout, 'pane-0').active, 0);
      expect(paneOf(layout, 'pane-0').tabs.toSet(), {0, 1, 2});
    });

    test('ignores a tab that isn\'t in the pane', () {
      final layout = threeTabs();
      expect(layout.reorderTab('pane-0', 7, 0).root, layout.root);
    });
  });

  group('dockTab into another pane', () {
    /// Two panes side by side: [0, 1] on the left, [2] on the right.
    WorkspaceLayout twoPanes() => const WorkspaceLayout(
          root: SplitPane(
            axis: Axis.horizontal,
            children: [
              TabsPane(id: 'pane-0', tabs: [0, 1], active: 0),
              TabsPane(id: 'pane-1', tabs: [2], active: 2),
            ],
            weights: [1, 1],
          ),
          focusedPaneId: 'pane-0',
        );

    test('drops at the slot the indicator was showing', () {
      final layout = twoPanes().dockTab(
        fromPaneId: 'pane-0',
        destination: 1,
        toPaneId: 'pane-1',
        zone: DockZone.center,
        index: 0,
      );
      expect(paneOf(layout, 'pane-1').tabs, [1, 2]);
      expect(paneOf(layout, 'pane-1').active, 1);
      expect(paneOf(layout, 'pane-0').tabs, [0]);
    });

    test('appends when no slot is given', () {
      final layout = twoPanes().dockTab(
        fromPaneId: 'pane-0',
        destination: 1,
        toPaneId: 'pane-1',
        zone: DockZone.center,
      );
      expect(paneOf(layout, 'pane-1').tabs, [2, 1]);
    });

    test('emptying a pane collapses the split', () {
      final layout = twoPanes().dockTab(
        fromPaneId: 'pane-1',
        destination: 2,
        toPaneId: 'pane-0',
        zone: DockZone.center,
        index: 1,
      );
      expect(layout.root, isA<TabsPane>());
      expect(paneOf(layout, 'pane-0').tabs, [0, 2, 1]);
    });

    test('an edge drop splits the target and ignores the slot', () {
      final layout = twoPanes().dockTab(
        fromPaneId: 'pane-0',
        destination: 1,
        toPaneId: 'pane-1',
        zone: DockZone.bottom,
        index: 0,
      );
      expect(paneOf(layout, 'pane-0').tabs, [0]);
      final split = _splits(layout.root)
          .firstWhere((s) => s.axis == Axis.vertical);
      expect((split.children.last as TabsPane).tabs, [1]);
      expect((split.children.first as TabsPane).tabs, [2]);
    });
  });
}

Iterable<TabsPane> _panes(PaneNode node) sync* {
  if (node is TabsPane) {
    yield node;
  } else {
    for (final child in (node as SplitPane).children) {
      yield* _panes(child);
    }
  }
}

Iterable<SplitPane> _splits(PaneNode node) sync* {
  if (node is SplitPane) {
    yield node;
    for (final child in node.children) {
      yield* _splits(child);
    }
  }
}
