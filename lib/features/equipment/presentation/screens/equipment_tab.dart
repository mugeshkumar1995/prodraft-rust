import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../config/app_theme.dart';
import '../../../../core/pdf/pdf_export_service.dart';
import '../../../../core/pdf/pdf_preview_screen.dart';
import '../../../../shared/utils/snackbar.dart';
import '../../../../shared/widgets/empty_state.dart';
import '../../../project/presentation/providers/project_provider.dart';
import '../../../schedule/data/models/schedule_day.dart';
import '../../../schedule/presentation/providers/schedule_provider.dart';
import '../../../shot_list/presentation/providers.dart';
import '../../data/models/equipment_item.dart';
import '../../services/equipment_pdf_exporter.dart';
import '../providers/equipment_provider.dart';
import '../widgets/equipment_item_editor_sheet.dart';

/// Equipment tab: a gear checklist grouped by shoot day (plus a General
/// list), seedable from the gear already entered on that day's shots.
class EquipmentTab extends ConsumerWidget {
  final String projectId;

  const EquipmentTab({Key? key, required this.projectId}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notion = context.notion;
    final itemsAsync = ref.watch(equipmentItemsProvider(projectId));
    final byDay = ref.watch(equipmentByDayProvider(projectId));
    final days =
        ref.watch(scheduleDaysProvider(projectId)).valueOrNull ?? <ScheduleDay>[];
    final sortedDays = [...days]
      ..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));

    final generalItems = byDay[null] ?? [];
    final isEmpty = (itemsAsync.valueOrNull ?? []).isEmpty && days.isEmpty;

    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
            child: Row(
              children: [
                const Text(
                  'Equipment',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.normal),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: () => showEquipmentItemEditorSheet(
                    context,
                    projectId: projectId,
                  ),
                  icon: const Icon(Icons.add, size: 12),
                  label: const Text('Add Item'),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh),
                  tooltip: 'Refresh',
                  onPressed: () => _refresh(context, ref),
                ),
                IconButton(
                  icon: const Icon(Icons.picture_as_pdf),
                  tooltip: 'Share PDF',
                  onPressed: (itemsAsync.valueOrNull ?? []).isEmpty
                      ? null
                      : () => _exportPdf(context, ref, sortedDays, byDay),
                ),
              ],
            ),
          ),
          Expanded(
            child: isEmpty
                ? EmptyState(
                    icon: Icons.handyman_outlined,
                    title: 'No equipment yet',
                    message:
                        'Build a gear checklist per shoot day, or keep a '
                        'general list. Days come from the Schedule tab; gear '
                        'can be seeded from each day\'s shots.',
                    actionLabel: 'Add Item',
                    onAction: () => showEquipmentItemEditorSheet(
                      context,
                      projectId: projectId,
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    children: [
                      for (final day in sortedDays)
                        _DaySection(
                          projectId: projectId,
                          day: day,
                          items: byDay[day.id] ?? [],
                          notion: notion,
                        ),
                      _DaySection(
                        projectId: projectId,
                        day: null,
                        items: generalItems,
                        notion: notion,
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _refresh(BuildContext context, WidgetRef ref) async {
    await ref.read(equipmentRepositoryProvider).refresh(projectId);
    if (context.mounted) {
      showInfoSnackBar(context, 'Equipment refreshed');
    }
  }

  Future<void> _exportPdf(
    BuildContext context,
    WidgetRef ref,
    List<ScheduleDay> days,
    Map<String?, List<EquipmentItem>> byDay,
  ) async {
    final project = ref.read(projectProvider(projectId));
    if (project == null) return;

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PdfPreviewScreen(
          title: 'Equipment PDF',
          filename: PdfExportService.safeFilename(project.name, 'equipment'),
          buildPdf: (format) => EquipmentPdfExporter.build(
            projectName: project.name,
            days: days,
            itemsByDay: byDay,
          ),
        ),
      ),
    );
  }
}

class _DaySection extends ConsumerWidget {
  final String projectId;

  /// Null renders the "General" (day-independent) section.
  final ScheduleDay? day;
  final List<EquipmentItem> items;
  final NotionColors notion;

  const _DaySection({
    required this.projectId,
    required this.day,
    required this.items,
    required this.notion,
  });

  String get _title {
    final day = this.day;
    if (day == null) return 'General';
    if (day.location.isNotEmpty) {
      return 'Day ${day.dayNumber} — ${day.location}';
    }
    return 'Day ${day.dayNumber}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Hide an empty General section when there are day sections to show,
    // unless nothing exists at all (then it acts as the starting point).
    final checkedCount = items.where((i) => i.checked).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 6),
          child: Row(
            children: [
              Flexible(
                child: Text(
                  _title,
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.normal),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              if (items.isNotEmpty)
                Text(
                  '$checkedCount/${items.length}',
                  style: TextStyle(fontSize: 12, color: notion.faint),
                ),
              const Spacer(),
              if (day != null)
                TextButton.icon(
                  onPressed: () => _seedFromShots(context, ref),
                  icon: const Icon(Icons.auto_awesome, size: 12),
                  label: const Text('Seed from Shots'),
                ),
              TextButton.icon(
                onPressed: () => showEquipmentItemEditorSheet(
                  context,
                  projectId: projectId,
                  initialDayId: day?.id,
                ),
                icon: const Icon(Icons.add, size: 12),
                label: const Text('Add'),
              ),
            ],
          ),
        ),
        if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              'No gear listed.',
              style: TextStyle(color: notion.faint, fontSize: 12),
            ),
          )
        else
          Container(
            decoration: BoxDecoration(
              border: Border.all(color: notion.border),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Column(
              children: [
                for (final item in items)
                  _ItemRow(
                    projectId: projectId,
                    item: item,
                    notion: notion,
                    showDivider: item != items.last,
                  ),
              ],
            ),
          ),
      ],
    );
  }

  /// Collects gear from shots scheduled on this day and adds any items not
  /// already on the day's checklist (case-insensitive).
  Future<void> _seedFromShots(BuildContext context, WidgetRef ref) async {
    final day = this.day!;
    final shots = ref.read(shotListProvider(projectId)).valueOrNull ?? [];
    final gearNames = <String>{};
    for (final shot in shots) {
      if (shot.dayNumber != day.dayNumber) continue;
      for (final gear in shot.equipment) {
        final trimmed = gear.trim();
        if (trimmed.isNotEmpty) {
          gearNames.add(trimmed);
        }
      }
    }

    final existingLower =
        items.map((i) => i.name.toLowerCase()).toSet();
    final now = DateTime.now();
    var order = now.microsecondsSinceEpoch;
    final newItems = <EquipmentItem>[
      for (final name in gearNames)
        if (!existingLower.contains(name.toLowerCase()))
          EquipmentItem(
            id: '',
            projectId: projectId,
            dayId: day.id,
            name: name,
            orderIndex: order++,
            createdAt: now,
            updatedAt: now,
          ),
    ];

    if (newItems.isEmpty) {
      if (context.mounted) {
        showInfoSnackBar(
            context, 'No new gear found on Day ${day.dayNumber} shots');
      }
      return;
    }

    await ref.read(equipmentRepositoryProvider).createItems(newItems);
    if (context.mounted) {
      showInfoSnackBar(context,
          'Added ${newItems.length} item${newItems.length == 1 ? '' : 's'} from shots');
    }
  }
}

class _ItemRow extends ConsumerWidget {
  final String projectId;
  final EquipmentItem item;
  final NotionColors notion;
  final bool showDivider;

  const _ItemRow({
    required this.projectId,
    required this.item,
    required this.notion,
    required this.showDivider,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      decoration: BoxDecoration(
        border: showDivider
            ? Border(bottom: BorderSide(color: notion.border))
            : null,
      ),
      child: Row(
        children: [
          Checkbox(
            value: item.checked,
            onChanged: (_) =>
                ref.read(equipmentRepositoryProvider).toggleChecked(item),
          ),
          Expanded(
            child: InkWell(
              onTap: () => showEquipmentItemEditorSheet(
                context,
                projectId: projectId,
                item: item,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      style: TextStyle(
                        fontSize: 12,
                        decoration: item.checked
                            ? TextDecoration.lineThrough
                            : null,
                        color: item.checked ? notion.faint : null,
                      ),
                    ),
                    if (item.notes.isNotEmpty)
                      Text(
                        item.notes,
                        style: TextStyle(fontSize: 12, color: notion.faint),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline, size: 12),
            tooltip: 'Delete',
            onPressed: () => ref
                .read(equipmentRepositoryProvider)
                .deleteItem(projectId, item.id),
          ),
        ],
      ),
    );
  }
}
