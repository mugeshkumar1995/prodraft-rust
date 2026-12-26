import 'package:flutter/material.dart';

import '../../../../config/app_theme.dart';

/// A single documented topic: an icon, title, short description, and a
/// list of step-by-step instructions shown when expanded.
class _DocTopic {
  final IconData icon;
  final String title;
  final String description;
  final List<String> steps;

  const _DocTopic({
    required this.icon,
    required this.title,
    required this.description,
    required this.steps,
  });
}

const List<_DocTopic> _kDocTopics = [
  _DocTopic(
    icon: Icons.folder_outlined,
    title: 'Projects',
    description:
        'Every shoot starts as a project. Projects hold your script, '
        'shot list, storyboard, schedule and tags in one place.',
    steps: [
      'From Home, tap "New project" and give it a name.',
      'Open a project from the sidebar or Home to enter its workspace.',
      'Use the tabs (Overview, Script, Shots, Storyboard, Schedule, Lists) '
          'to move between areas of the project.',
      'The Overview tab shows quick stats: duration, locations and cast.',
    ],
  ),
  _DocTopic(
    icon: Icons.picture_as_pdf_outlined,
    title: 'Script Viewer',
    description:
        'Import a PDF script and read it directly inside the app, side '
        'by side with your other planning tools.',
    steps: [
      'Open a project and go to the Script tab.',
      'Tap "Import script" and choose a PDF file from your device.',
      'Scroll or page through the script while planning shots.',
      'Re-import at any time to replace the script with a newer draft.',
    ],
  ),
  _DocTopic(
    icon: Icons.movie_creation_outlined,
    title: 'Shot List',
    description:
        'Break each scene into individual shots with type, camera '
        'movement, status, cast, location and custom tags.',
    steps: [
      'Open a project and go to the Shots tab.',
      'Tap "Add shot" to create a new shot under a scene.',
      'Set the shot type (Wide, Medium, Close-up, POV, etc.) and camera '
          'movement.',
      'Set a status (Planned, Scheduled, Shot, Needs reshoot, Edit '
          'approved) to track progress.',
      'Use the filter and sort controls to find shots by scene, status, '
          'location or tag.',
    ],
  ),
  _DocTopic(
    icon: Icons.view_carousel_outlined,
    title: 'Storyboard',
    description:
        'Plan the visual look of each scene with a panel per shot, '
        'grouped by scene and reorderable by drag and drop.',
    steps: [
      'Open a project and go to the Storyboard tab.',
      'Tap "Add panel" to create a panel for a shot.',
      'Drag panels to reorder them within a scene.',
      'Tap a panel to open it in the Paint Editor and draw or annotate.',
      'Export the storyboard as a PDF to share with your crew.',
    ],
  ),
  _DocTopic(
    icon: Icons.brush_outlined,
    title: 'Paint Editor',
    description:
        'A full-screen drawing tool for sketching or annotating '
        'storyboard panels.',
    steps: [
      'Open a storyboard panel to launch the Paint Editor.',
      'Choose a color and stroke width from the toolbar.',
      'Draw directly on the canvas; use undo to fix mistakes.',
      'Tap Save to store the drawing back onto the panel.',
    ],
  ),
  _DocTopic(
    icon: Icons.event_note_outlined,
    title: 'Schedule',
    description:
        'Plan shooting days and track which shots are scheduled or '
        'completed for each day.',
    steps: [
      'Open a project and go to the Schedule tab.',
      'Add a shooting day and assign shots to it.',
      'Check off shots as they are completed during the shoot.',
      'Use the schedule to see what remains for each day at a glance.',
    ],
  ),
  _DocTopic(
    icon: Icons.label_outline,
    title: 'Custom Tags',
    description:
        'Define your own tag categories, such as Props or Wardrobe, in '
        'addition to the built-in Cast and Location tags.',
    steps: [
      'Open a project and go to the Lists tab.',
      'Tap "New tag category" and give it a name.',
      'Add tag values under the category (e.g. "Umbrella" under Props).',
      'Assign tags to shots from the Shots tab; tags appear as columns '
          'in the shot list.',
    ],
  ),
  _DocTopic(
    icon: Icons.keyboard_outlined,
    title: 'Keyboard',
    description:
        'Most day-to-day work can be driven from the keyboard. Shortcuts '
        'for the Paint Editor, Shot List and Story can be reassigned from '
        'Keyboard Shortcuts in the sidebar.',
    steps: [
      'Anywhere: F11 toggles fullscreen (Esc leaves it) and Ctrl+N starts '
          'a new project.',
      'Script editor: Enter splits the current element, Tab and Shift+Tab '
          'cycle its type, and Ctrl+1 to Ctrl+6 set a type directly.',
      'Script editor: Ctrl+Z undoes, Ctrl+Y or Ctrl+Shift+Z redoes, Ctrl+G '
          'jumps to a page, and Ctrl+plus / Ctrl+minus / Ctrl+0 change zoom.',
      'Paint Editor: press B, E, L, A, R, O, S, G, T, I, C or P to pick a '
          'tool; Ctrl+Z, Ctrl+Y, Ctrl+S and Ctrl+V work as usual.',
      'Shot List: Ctrl+S saves the open row, Ctrl+P downloads the list as '
          'a PDF. Story: Ctrl+S forces a save.',
      'Pitch deck presenting: arrow keys, Space, Page Up and Page Down move '
          'between slides, Home and End jump to the ends, S toggles speaker '
          'notes and Esc exits.',
      'Note: Tab moves between fields and buttons inside dialogs and forms, '
          'but does not yet reach the sidebar, workspace tabs or project '
          'cards — use the mouse for those.',
    ],
  ),
  _DocTopic(
    icon: Icons.dark_mode_outlined,
    title: 'Theme',
    description: 'Switch between light and dark appearance at any time.',
    steps: [
      'Tap the sun/moon icon at the top of the sidebar to toggle theme.',
      'The app remembers your choice for next time you open it.',
    ],
  ),
];

/// Full documentation and help screen, opened from the sidebar's
/// "Settings & help" entry. Lists every major feature with a short
/// description and step-by-step usage instructions.
class HelpDocsScreen extends StatefulWidget {
  const HelpDocsScreen({Key? key}) : super(key: key);

  @override
  State<HelpDocsScreen> createState() => _HelpDocsScreenState();
}

class _HelpDocsScreenState extends State<HelpDocsScreen> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final notion = context.notion;
    final query = _query.trim().toLowerCase();
    final topics = query.isEmpty
        ? _kDocTopics
        : _kDocTopics
            .where((t) =>
                t.title.toLowerCase().contains(query) ||
                t.description.toLowerCase().contains(query))
            .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Documentation & help'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                isDense: true,
                prefixIcon: const Icon(Icons.search, size: 12),
                hintText: 'Search documentation',
              ),
            ),
          ),
          Expanded(
            child: topics.isEmpty
                ? Center(
                    child: Text(
                      'No topics match "$_query"',
                      style: TextStyle(color: notion.muted),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    children: [
                      for (final topic in topics)
                        Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: Theme(
                            data: Theme.of(context)
                                .copyWith(dividerColor: Colors.transparent),
                            child: ExpansionTile(
                              leading: Icon(topic.icon,
                                  size: 12, color: notion.muted),
                              title: Text(
                                topic.title,
                                style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.normal),
                              ),
                              subtitle: Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  topic.description,
                                  style: TextStyle(
                                      fontSize: 12, color: notion.muted),
                                ),
                              ),
                              childrenPadding:
                                  const EdgeInsets.fromLTRB(16, 0, 16, 14),
                              expandedCrossAxisAlignment:
                                  CrossAxisAlignment.start,
                              children: [
                                for (final step in topic.steps)
                                  Padding(
                                    padding:
                                        const EdgeInsets.only(bottom: 6),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Padding(
                                          padding: const EdgeInsets.only(
                                              top: 2, right: 8),
                                          child: Icon(Icons.circle,
                                              size: 12, color: notion.faint),
                                        ),
                                        Expanded(
                                          child: Text(
                                            step,
                                            style:
                                                const TextStyle(fontSize: 12),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      const SizedBox(height: 8),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Text(
                          'preCine 1.0.0 — a shot-list and storyboard '
                          'planning tool for filmmakers.',
                          style: TextStyle(fontSize: 12, color: notion.faint),
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
