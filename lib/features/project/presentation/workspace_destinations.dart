import 'package:flutter/material.dart';

/// One entry in a project's workspace navigation. Shared by the sidebar's
/// project tree, the desktop tab strip/Window menu, and the workspace body
/// so all three stay in sync with a single source of truth.
///
/// Order here is the core pre-production/project-management modules first
/// (Overview, Story, Script, Shots, Storyboard, Lists, Call Sheet, Contacts,
/// Equipment), then the remaining production-management modules (Schedule,
/// Budget, Locations, Continuity) -- every index is still referenced by a
/// handful of call sites (see [kStoryboardTabIndex] and the stat-card links
/// in `project_overview_tab.dart`), so reordering this list means updating
/// those too.
///
/// Story sits at 1, ahead of Script, so the row reads in creative order:
/// ideas and research, then the script they become, then the shots.
class WorkspaceDestination {
  final String label;
  final IconData icon;
  final IconData selectedIcon;

  const WorkspaceDestination(this.label, this.icon, this.selectedIcon);
}

/// Destinations the Overview tab's stat cards link to. Named because those
/// links used to be bare integers in `project_overview_tab.dart`, which
/// silently pointed at the wrong tab the first time this list was reordered.
/// (Storyboard's equivalent is `kStoryboardTabIndex` in
/// `project_workspace_screen.dart`, where the shell already reads it from.)
const int kShotsTabIndex = 3;
const int kBudgetTabIndex = 10;

/// Pitch Deck's index. Appended at the end rather than slotted next to
/// Storyboard on purpose: every other index above is hardcoded at a call
/// site, so inserting in the middle would silently repoint them.
const int kPitchDeckTabIndex = 13;

/// Destinations the desktop launcher row shows as always-visible tabs: the
/// creative core, the handful you move between constantly.
///
/// Split out from [kManagementDestinations] because all twelve labels no
/// longer fit the row at a normal window width -- the tail was scrolling off
/// the left edge, which made the last few effectively unreachable.
const List<int> kPrimaryDestinations = [0, 1, 2, 3, 4];

/// Destinations grouped under the launcher row's "Management" dropdown: the
/// production-management modules you open occasionally rather than live in.
const List<int> kManagementDestinations = [5, 6, 7, 8, 9, 10, 11, 12, 13];

const List<WorkspaceDestination> kWorkspaceDestinations = [
  WorkspaceDestination('Overview', Icons.dashboard_outlined, Icons.dashboard),
  WorkspaceDestination(
      'Story', Icons.auto_stories_outlined, Icons.auto_stories),
  WorkspaceDestination(
      'Script', Icons.description_outlined, Icons.description),
  WorkspaceDestination('Shots', Icons.videocam_outlined, Icons.videocam),
  WorkspaceDestination('Storyboard', Icons.image_outlined, Icons.image),
  WorkspaceDestination(
      'Lists', Icons.view_column_outlined, Icons.view_column),
  WorkspaceDestination(
      'Call Sheet', Icons.assignment_outlined, Icons.assignment),
  WorkspaceDestination('Contacts', Icons.contacts_outlined, Icons.contacts),
  WorkspaceDestination('Equipment', Icons.handyman_outlined, Icons.handyman),
  WorkspaceDestination(
      'Schedule', Icons.calendar_month_outlined, Icons.calendar_month),
  WorkspaceDestination(
      'Budget', Icons.attach_money_outlined, Icons.attach_money),
  WorkspaceDestination('Locations', Icons.pin_drop_outlined, Icons.pin_drop),
  WorkspaceDestination(
      'Continuity', Icons.track_changes_outlined, Icons.track_changes),
  WorkspaceDestination(
      'Pitch Deck', Icons.slideshow_outlined, Icons.slideshow),
];
