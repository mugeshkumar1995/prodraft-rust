import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../config/app_theme.dart';
import '../../../project/presentation/providers/project_provider.dart';
import '../../../project/presentation/workspace_destinations.dart';
import '../../../screenplay/presentation/providers/screenplay_provider.dart';
import '../../../shot_list/presentation/providers/shot_list_provider.dart';
import '../providers/workspace_layout_provider.dart';

/// The thin strip along the window's bottom edge: what's open on the left,
/// counts on the right. Purely informational -- nothing here is a control,
/// so it never competes with the menu bar or the panes for attention.
class WorkspaceStatusBar extends ConsumerWidget {
  /// Open project, or null on the Home view.
  final String? projectId;

  /// Destination showing in the focused pane.
  final int activeDestination;

  /// How many panes the workspace is split into, or null when not docking.
  final int? paneCount;

  const WorkspaceStatusBar({
    Key? key,
    required this.projectId,
    required this.activeDestination,
    this.paneCount,
  }) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notion = context.notion;
    final id = projectId;
    final project = id == null ? null : ref.watch(projectProvider(id));
    final shotCount = id == null
        ? null
        : ref.watch(shotListProvider(id)).valueOrNull?.length;
    final panes = paneCount ?? 0;
    final position = ref.watch(screenplayPositionProvider);

    return Container(
      height: kStatusBarHeight,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: notion.sidebar,
        border: Border(top: BorderSide(color: notion.border)),
      ),
      child: Row(
        children: [
          Icon(
            id == null ? Icons.grid_view_outlined : Icons.description_outlined,
            size: 12,
            color: notion.faint,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              id == null ? 'All projects' : (project?.name ?? 'Project'),
              style: _style(notion),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (id != null) ...[
            _dot(notion),
            Text(
              kWorkspaceDestinations[activeDestination].label,
              style: _style(notion),
            ),
          ],
          const Spacer(),
          // Present only while a screenplay editor is open; it publishes
          // its scroll position to screenplayPositionProvider.
          if (position != null) ...[
            Text(
              'Page ${position.page} of ${position.totalPages}',
              style: _style(notion),
            ),
            if (position.scene > 0) ...[
              _dot(notion),
              Text('Scene ${position.scene}', style: _style(notion)),
            ],
            _dot(notion),
          ],
          if (shotCount != null)
            Text(
              '$shotCount ${shotCount == 1 ? 'shot' : 'shots'}',
              style: _style(notion),
            ),
          if (panes > 1) ...[
            _dot(notion),
            Text('$panes panes', style: _style(notion)),
          ],
        ],
      ),
    );
  }

  TextStyle _style(NotionColors notion) =>
      TextStyle(fontSize: 12, color: notion.muted);

  Widget _dot(NotionColors notion) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7),
        child: Text('•', style: TextStyle(fontSize: 12, color: notion.faint)),
      );
}
