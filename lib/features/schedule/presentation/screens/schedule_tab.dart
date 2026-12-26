import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/pdf/pdf_export_service.dart';
import '../../../../core/pdf/pdf_preview_screen.dart';
import '../../../../shared/utils/snackbar.dart';
import '../../../../shared/widgets/empty_state.dart';
import '../../../../shared/widgets/responsive.dart';
import '../../../alerts/presentation/widgets/conflict_banner.dart';
import '../../../project/presentation/providers/project_provider.dart';
import '../../../shot_list/presentation/providers/shot_list_provider.dart';
import '../../data/models/schedule_day.dart';
import '../../services/schedule_pdf_exporter.dart';
import '../providers/schedule_provider.dart';
import '../widgets/day_editor_sheet.dart';
import '../widgets/day_header.dart';
import '../widgets/scene_strip.dart';
import '../widgets/strip_editor_sheet.dart';

/// The header actions, named so the narrow-width overflow menu and the
/// desktop button row drive the same handlers.
enum _ScheduleAction { generate, refresh, exportPdf }

/// Shooting Schedule tab: a single-column stripboard. Days are headers;
/// scene strips drag between and within days via one flat
/// ReorderableListView, mirroring how a physical stripboard works.
class ScheduleTab extends ConsumerWidget {
  final String projectId;

  const ScheduleTab({Key? key, required this.projectId}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = ref.watch(stripboardProvider(projectId));
    final days = ref.watch(scheduleDaysProvider(projectId)).valueOrNull ?? [];

    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
            child: Row(
              children: [
                const Text(
                  'Shooting Schedule',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.normal),
                ),
                const Spacer(),
                // "Generate from Scenes" alone is wider than the space left
                // on a phone, so below the desktop breakpoint every action
                // collapses into one overflow menu.
                if (isDesktop(context)) ...[
                  TextButton.icon(
                    onPressed: () => _generateFromScenes(context, ref),
                    icon: const Icon(Icons.auto_awesome, size: 12),
                    label: const Text('Generate from Scenes'),
                  ),
                  IconButton(
                    icon: const Icon(Icons.refresh),
                    tooltip: 'Refresh',
                    onPressed: () => _refresh(context, ref),
                  ),
                  IconButton(
                    icon: const Icon(Icons.picture_as_pdf),
                    tooltip: 'Share PDF',
                    onPressed: () => _exportPdf(context, ref),
                  ),
                ] else
                  PopupMenuButton<_ScheduleAction>(
                    tooltip: 'Schedule actions',
                    icon: const Icon(Icons.more_vert),
                    onSelected: (action) => switch (action) {
                      _ScheduleAction.generate =>
                        _generateFromScenes(context, ref),
                      _ScheduleAction.refresh => _refresh(context, ref),
                      _ScheduleAction.exportPdf => _exportPdf(context, ref),
                    },
                    itemBuilder: (context) => const [
                      PopupMenuItem(
                        value: _ScheduleAction.generate,
                        child: ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.auto_awesome, size: 18),
                          title: Text('Generate from Scenes'),
                        ),
                      ),
                      PopupMenuItem(
                        value: _ScheduleAction.refresh,
                        child: ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.refresh, size: 18),
                          title: Text('Refresh'),
                        ),
                      ),
                      PopupMenuItem(
                        value: _ScheduleAction.exportPdf,
                        child: ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.picture_as_pdf, size: 18),
                          title: Text('Share PDF'),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          ConflictBanner(projectId: projectId),
          Expanded(
            child: rows.length <= 1
                ? EmptyState(
                    icon: Icons.calendar_month_outlined,
                    title: 'No shoot days yet',
                    message:
                        'Add a shoot day, then drag scenes onto it. Or generate '
                        'strips automatically from your shot list scenes.',
                    actionLabel: 'Add Shoot Day',
                    onAction: () => _addDay(context, ref, days),
                  )
                : ReorderableListView.builder(
                    buildDefaultDragHandles: false,
                    itemCount: rows.length,
                    onReorder: (oldIndex, newIndex) =>
                        _handleReorder(ref, rows, oldIndex, newIndex),
                    itemBuilder: (context, index) {
                      final row = rows[index];
                      return switch (row) {
                        DayHeaderRow() => Container(
                            key: ValueKey('day-${row.day.id}'),
                            child: DayHeader(
                              day: row.day,
                              totalMinutes: row.totalMinutes,
                              onEdit: () =>
                                  showDayEditorSheet(context, projectId: projectId, day: row.day),
                              onDelete: () => _confirmDeleteDay(context, ref, row.day),
                            ),
                          ),
                        BoneyardHeaderRow() => Container(
                            key: const ValueKey('boneyard-header'),
                            color: Colors.grey.shade300,
                            padding:
                                const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                            child: const Text(
                              'UNSCHEDULED',
                              style:
                                  TextStyle(fontWeight: FontWeight.normal, fontSize: 12),
                            ),
                          ),
                        StripRow() => SceneStrip(
                            key: ValueKey('strip-${row.strip.id}'),
                            strip: row.strip,
                            estimatedMinutes: row.estimatedMinutes,
                            dragHandle: ReorderableDragStartListener(
                              index: index,
                              child: const Icon(Icons.drag_indicator,
                                  color: Colors.grey, size: 12),
                            ),
                            onTap: () => showStripEditorSheet(
                              context,
                              projectId: projectId,
                              strip: row.strip,
                            ),
                            onDelete: () => ref
                                .read(scheduleRepositoryProvider)
                                .deleteStrip(projectId, row.strip.id),
                          ),
                      };
                    },
                  ),
          ),
        ],
      ),
      floatingActionButton: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          FloatingActionButton.small(
            heroTag: 'add_day',
            onPressed: () => _addDay(context, ref, days),
            tooltip: 'Add Shoot Day',
            child: const Icon(Icons.calendar_today),
          ),
          const SizedBox(height: 8),
          FloatingActionButton(
            heroTag: 'add_strip',
            onPressed: () => showStripEditorSheet(context, projectId: projectId),
            tooltip: 'Add Strip',
            child: const Icon(Icons.add),
          ),
        ],
      ),
    );
  }

  Future<void> _refresh(BuildContext context, WidgetRef ref) async {
    await ref.read(scheduleRepositoryProvider).refresh(projectId);
    if (context.mounted) {
      showInfoSnackBar(context, 'Schedule refreshed');
    }
  }

  Future<void> _addDay(
    BuildContext context,
    WidgetRef ref,
    List<ScheduleDay> days,
  ) async {
    final nextNumber = days.isEmpty
        ? 1
        : days.map((d) => d.dayNumber).reduce((a, b) => a > b ? a : b) + 1;
    await showDayEditorSheet(
      context,
      projectId: projectId,
      nextDayNumber: nextNumber,
    );
  }

  void _confirmDeleteDay(BuildContext context, WidgetRef ref, ScheduleDay day) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Delete Day ${day.dayNumber}?'),
        content: const Text('Strips on this day move to Unscheduled.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              ref.read(scheduleRepositoryProvider).deleteDay(projectId, day.id);
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  /// Derives the strip's new day assignment and order from where it was
  /// dropped: the nearest DayHeaderRow/BoneyardHeaderRow above the drop
  /// index owns it, exactly like a physical stripboard.
  Future<void> _handleReorder(
    WidgetRef ref,
    List<StripboardRow> rows,
    int oldIndex,
    int newIndex,
  ) async {
    if (rows[oldIndex] is! StripRow) {
      return; // only strips are draggable (headers have no drag handle)
    }
    if (newIndex > oldIndex) {
      newIndex--;
    }

    final reordered = [...rows];
    final moved = reordered.removeAt(oldIndex) as StripRow;
    // Reject drops above the very first header.
    if (newIndex == 0 && reordered.isNotEmpty && reordered[0] is StripRow) {
      return;
    }
    reordered.insert(newIndex, moved);

    // Walk the new order, assigning each strip to the nearest header
    // above it and a fresh sequential orderIndex within that group.
    String? currentDayId;
    final updates = <String, (String?, int)>{};
    var indexInGroup = 0;
    for (final row in reordered) {
      switch (row) {
        case DayHeaderRow():
          currentDayId = row.day.id;
          indexInGroup = 0;
        case BoneyardHeaderRow():
          currentDayId = null;
          indexInGroup = 0;
        case StripRow():
          updates[row.strip.id] = (currentDayId, indexInGroup * 1024);
          indexInGroup++;
      }
    }

    await ref.read(scheduleRepositoryProvider).reorderStrips(projectId, updates);
  }

  Future<void> _generateFromScenes(BuildContext context, WidgetRef ref) async {
    final scenes = ref.read(uniqueScenesProvider(projectId));
    final source = [
      for (var i = 0; i < scenes.length; i++) (i + 1, 'Scene ${scenes[i]}'),
    ];

    final created =
        await ref.read(scheduleRepositoryProvider).generateFromScenes(projectId, source);
    if (context.mounted) {
      showInfoSnackBar(
        context,
        created == 0
            ? 'No new scenes to add (already stripped)'
            : 'Added $created strip${created == 1 ? '' : 's'}',
      );
    }
  }

  Future<void> _exportPdf(BuildContext context, WidgetRef ref) async {
    final days = ref.read(scheduleDaysProvider(projectId)).valueOrNull ?? [];
    final strips = ref.read(scheduleStripsProvider(projectId)).valueOrNull ?? [];
    if (days.isEmpty) {
      showInfoSnackBar(context, 'No shoot days to export yet');
      return;
    }
    final project = ref.read(projectProvider(projectId));
    final projectName = project?.name ?? 'Project';

    final durations = <String, int>{
      for (final strip in strips)
        strip.id: ref.read(stripDurationProvider((projectId, strip))),
    };

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PdfPreviewScreen(
          title: 'Schedule PDF',
          filename: PdfExportService.safeFilename(projectName, 'schedule'),
          buildPdf: (format) => SchedulePdfExporter.build(
            projectName: projectName,
            days: days,
            strips: strips,
            durationsByStripId: durations,
          ),
        ),
      ),
    );
  }
}
