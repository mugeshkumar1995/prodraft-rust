import 'package:flutter/material.dart';

import '../../../../config/app_theme.dart';
import '../../../project/presentation/workspace_destinations.dart';
import '../providers/workspace_layout_provider.dart';

/// The workspace destinations as a row of tabs, rendered inline in
/// [AppMenuBar] directly after the Help menu -- Blender's layout, where
/// `File Edit Render Window Help` and `Layout Modeling Sculpting ...` share a
/// single top row rather than stacking into two bands of chrome.
///
/// Only [kPrimaryDestinations] get their own tab; the rest live behind a
/// trailing "Management" dropdown, since twelve labels overflowed the row at
/// a normal window width and the last few scrolled out of reach.
///
/// This row is the *launcher* -- every destination, open on click. What's
/// actually open is the pane tab strip below it.
///
/// Intentionally has no background, border, or fixed height of its own: the
/// menu bar owns that row's chrome, and this fills whatever height it's given
/// so both halves line up exactly.
class WorkspaceDestinationBar extends StatelessWidget {
  final int activeDestination;

  /// Every destination open as a tab somewhere in the workspace, marked in
  /// the Management dropdown so what's already open is visible without
  /// opening the menu's entries one by one. Empty when the workspace isn't
  /// the dockable multi-pane one.
  final Set<int> openDestinations;

  final void Function(int destination) onSelect;

  const WorkspaceDestinationBar({
    Key? key,
    required this.activeDestination,
    required this.openDestinations,
    required this.onSelect,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final notion = context.notion;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final destination in kPrimaryDestinations)
            _DestinationTab(
              label: kWorkspaceDestinations[destination].label,
              active: destination == activeDestination,
              onTap: () => onSelect(destination),
            ),
          const SizedBox(width: 6),
          Container(width: 1, height: 14, color: notion.border),
          const SizedBox(width: 6),
          _ManagementMenu(
            activeDestination: activeDestination,
            openDestinations: openDestinations,
            onSelect: onSelect,
          ),
        ],
      ),
    );
  }
}

/// The row's trailing dropdown of management destinations. Styled as one more
/// tab rather than as a menu-bar menu, so the row stays the single place a
/// workspace is picked -- it just highlights itself while whatever is showing
/// came from inside it.
class _ManagementMenu extends StatefulWidget {
  final int activeDestination;
  final Set<int> openDestinations;
  final void Function(int destination) onSelect;

  const _ManagementMenu({
    required this.activeDestination,
    required this.openDestinations,
    required this.onSelect,
  });

  @override
  State<_ManagementMenu> createState() => _ManagementMenuState();
}

class _ManagementMenuState extends State<_ManagementMenu> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final notion = context.notion;
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final active = kManagementDestinations.contains(widget.activeDestination);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      cursor: SystemMouseCursors.click,
      child: PopupMenuButton<int>(
        tooltip: '',
        position: PopupMenuPosition.under,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 190),
        onSelected: widget.onSelect,
        itemBuilder: (context) => [
          for (final destination in kManagementDestinations)
            PopupMenuItem<int>(
              value: destination,
              height: 29,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: _MenuRow(
                destination: destination,
                active: destination == widget.activeDestination,
                open: widget.openDestinations.contains(destination),
              ),
            ),
        ],
        child: Container(
          height: kMenuBarHeight,
          padding: const EdgeInsets.fromLTRB(10, 0, 6, 0),
          decoration: BoxDecoration(
            color: active
                ? theme.scaffoldBackgroundColor
                : _hovering
                    ? notion.hover
                    : Colors.transparent,
            border: Border(
              bottom: BorderSide(
                color: active ? accent : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                // While a management destination is showing, name it here
                // instead of the group -- otherwise the row would highlight
                // "Management" without saying which one you're looking at.
                active
                    ? kWorkspaceDestinations[widget.activeDestination].label
                    : 'Management',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: active ? FontWeight.normal : FontWeight.w500,
                  color: active ? theme.colorScheme.onSurface : notion.muted,
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                Icons.arrow_drop_down,
                size: 12,
                color: active ? theme.colorScheme.onSurface : notion.muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One destination inside the Management dropdown: its icon, its label, and a
/// trailing dot when it's already open as a tab.
class _MenuRow extends StatelessWidget {
  final int destination;
  final bool active;
  final bool open;

  const _MenuRow({
    required this.destination,
    required this.active,
    required this.open,
  });

  @override
  Widget build(BuildContext context) {
    final notion = context.notion;
    final accent = Theme.of(context).colorScheme.primary;
    final dest = kWorkspaceDestinations[destination];

    return Row(
      children: [
        Icon(
          active ? dest.selectedIcon : dest.icon,
          size: 12,
          color: active ? accent : notion.muted,
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            dest.label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: active ? FontWeight.normal : FontWeight.w400,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (open) ...[
          const SizedBox(width: 8),
          Icon(Icons.circle, size: 12, color: active ? accent : notion.faint),
        ],
      ],
    );
  }
}

class _DestinationTab extends StatefulWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _DestinationTab({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  State<_DestinationTab> createState() => _DestinationTabState();
}

class _DestinationTabState extends State<_DestinationTab> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final notion = context.notion;
    final accent = Theme.of(context).colorScheme.primary;
    final active = widget.active;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          height: kMenuBarHeight,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: active
                ? Theme.of(context).scaffoldBackgroundColor
                : _hovering
                    ? notion.hover
                    : Colors.transparent,
            border: Border(
              bottom: BorderSide(
                color: active ? accent : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            widget.label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: active ? FontWeight.normal : FontWeight.w500,
              color:
                  active ? Theme.of(context).colorScheme.onSurface : notion.muted,
            ),
          ),
        ),
      ),
    );
  }
}
