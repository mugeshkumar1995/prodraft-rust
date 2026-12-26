import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../budget/presentation/screens/budget_tab.dart';
import '../../../call_sheet/presentation/screens/call_sheet_tab.dart';
import '../../../contacts/presentation/screens/contacts_tab.dart';
import '../../../continuity/presentation/screens/continuity_tab.dart';
import '../../../equipment/presentation/screens/equipment_tab.dart';
import '../../../locations/presentation/screens/locations_tab.dart';
import '../../../pitch_deck/presentation/screens/pitch_deck_tab.dart';
import '../../../schedule/presentation/screens/schedule_tab.dart';
import '../../../script_viewer/presentation/screens/script_viewer_tab.dart';
import '../../../shot_list/presentation/screens/shot_list_screen.dart';
import '../../../shot_list/presentation/screens/shot_lists_tab.dart';
import '../../../story/presentation/screens/story_tab.dart';
import '../../../storyboard/presentation/screens/storyboard_tab.dart';
import '../widgets/project_overview_tab.dart';
import '../workspace_destinations.dart';

/// Index of the Storyboard destination within [kWorkspaceDestinations] /
/// the tab order this widget builds -- shared with the shell so it knows
/// which destination to switch to on [ProjectWorkspaceBody.onNavigateToStoryboard].
const int kStoryboardTabIndex = 4;

/// Builds the body of a single workspace destination.
///
/// Shared by [ProjectWorkspaceBody]'s `IndexedStack` (mobile, and desktop
/// before anything is split) and the desktop dock area, so a destination
/// renders identically however the workspace is laid out.
Widget buildWorkspaceDestination({
  required int destination,
  required String projectId,
  required void Function(String sceneNumber) onNavigateToStoryboard,
  required void Function(int index) onNavigateToDestination,
  String? storyboardHighlightScene,
}) {
  switch (destination) {
    case 0:
      return ProjectOverviewTab(
        projectId: projectId,
        onNavigateToDestination: onNavigateToDestination,
      );
    case 1:
      return StoryTab(projectId: projectId);
    case 2:
      return ScriptViewerTab(projectId: projectId);
    case 3:
      return ShotListScreen(
        projectId: projectId,
        embedded: true,
        onNavigateToStoryboard: onNavigateToStoryboard,
      );
    case 4:
      return StoryboardTab(
        projectId: projectId,
        highlightSceneNumber: storyboardHighlightScene,
      );
    case 5:
      return ShotListsTab(projectId: projectId);
    case 6:
      return CallSheetTab(projectId: projectId);
    case 7:
      return ContactsTab(projectId: projectId);
    case 8:
      return EquipmentTab(projectId: projectId);
    case 9:
      return ScheduleTab(projectId: projectId);
    case 10:
      return BudgetTab(projectId: projectId);
    case 11:
      return LocationsTab(projectId: projectId);
    case 12:
      return ContinuityTab(projectId: projectId);
    case 13:
      return PitchDeckTab(projectId: projectId);
    default:
      return const SizedBox.shrink();
  }
}

/// The per-project workspace content: Overview, Script, Shots, Storyboard,
/// Schedule, Call Sheet, and Lists tab bodies.
///
/// This used to own its own `Scaffold`/`NavigationRail`/`NavigationBar` --
/// that chrome now lives in the persistent app shell (`AppShell` +
/// `AppSidebar`), which drives [selectedIndex] from its own project-tree
/// selection. This widget only lays out the tab bodies in an `IndexedStack`
/// so editor focus, scroll positions, and filters survive tab switches --
/// but each tab is only added to the stack once it's actually been visited,
/// so opening a project doesn't eagerly fire every tab's database queries
/// (storyboard/schedule streams) before the user ever looks at them.
class ProjectWorkspaceBody extends ConsumerStatefulWidget {
  final String projectId;
  final int selectedIndex;

  /// Called when a shot's linked storyboard panel is tapped in the Shots
  /// tab; the shell is expected to switch to [kStoryboardTabIndex] and pass
  /// [sceneNumber] back down so the Storyboard tab scrolls to it.
  final void Function(String sceneNumber) onNavigateToStoryboard;

  /// Scene number the Storyboard tab should scroll to, set by the shell
  /// after [onNavigateToStoryboard] fires.
  final String? storyboardHighlightScene;

  /// Called when a workspace destination is tapped from within a tab body
  /// (e.g. the Overview tab's quick links) so the shell can switch to it,
  /// same as picking it from the sidebar.
  final void Function(int index) onNavigateToDestination;

  const ProjectWorkspaceBody({
    Key? key,
    required this.projectId,
    required this.selectedIndex,
    required this.onNavigateToStoryboard,
    required this.onNavigateToDestination,
    this.storyboardHighlightScene,
  }) : super(key: key);

  @override
  ConsumerState<ProjectWorkspaceBody> createState() =>
      _ProjectWorkspaceBodyState();
}

class _ProjectWorkspaceBodyState extends ConsumerState<ProjectWorkspaceBody> {
  late final Set<int> _visited = {widget.selectedIndex};

  @override
  void didUpdateWidget(covariant ProjectWorkspaceBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedIndex != oldWidget.selectedIndex) {
      _visited.add(widget.selectedIndex);
    }
  }

  @override
  Widget build(BuildContext context) {
    _visited.add(widget.selectedIndex);

    return IndexedStack(
      index: widget.selectedIndex,
      children: [
        for (var i = 0; i < kWorkspaceDestinations.length; i++)
          _visited.contains(i)
              ? buildWorkspaceDestination(
                  destination: i,
                  projectId: widget.projectId,
                  onNavigateToStoryboard: widget.onNavigateToStoryboard,
                  onNavigateToDestination: widget.onNavigateToDestination,
                  storyboardHighlightScene: widget.storyboardHighlightScene,
                )
              : const SizedBox.shrink(),
      ],
    );
  }
}
