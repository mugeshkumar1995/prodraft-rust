import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../config/app_theme.dart';
import '../../../../core/pdf/pdf_export_service.dart';
import '../../../../core/pdf/pdf_preview_screen.dart';
import '../../../../shared/utils/snackbar.dart';
import '../../../../shared/widgets/empty_state.dart';
import '../../../project/presentation/providers/project_provider.dart';
import '../../../shot_list/presentation/widgets/shot_reference_image.dart';
import '../../data/models/continuity_entry.dart';
import '../../services/continuity_pdf_exporter.dart';
import '../providers/continuity_provider.dart';
import '../widgets/continuity_entry_editor_sheet.dart';

/// Continuity tab: a per-item sighting log for props, wardrobe, makeup,
/// and set dressing — each item shows where it was last seen (scene/day)
/// and its full history across shooting days.
class ContinuityTab extends ConsumerStatefulWidget {
  final String projectId;

  const ContinuityTab({Key? key, required this.projectId}) : super(key: key);

  @override
  ConsumerState<ContinuityTab> createState() => _ContinuityTabState();
}

class _ContinuityTabState extends ConsumerState<ContinuityTab> {
  final TextEditingController _searchController = TextEditingController();
  String _search = '';
  String? _categoryFilter;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final notion = context.notion;
    final entriesAsync =
        ref.watch(continuityEntriesProvider(widget.projectId));
    final groups = ref.watch(continuityItemGroupsProvider(widget.projectId));
    final categories =
        ref.watch(continuityCategoriesProvider(widget.projectId));

    final visibleGroups = groups.where((group) {
      if (_categoryFilter != null &&
          group.category.trim().toLowerCase() !=
              _categoryFilter!.toLowerCase()) {
        return false;
      }
      if (_search.isEmpty) return true;
      final needle = _search.toLowerCase();
      return group.itemName.toLowerCase().contains(needle) ||
          group.entries.any(
              (entry) => entry.description.toLowerCase().contains(needle));
    }).toList();

    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
            child: Row(
              children: [
                const Text(
                  'Continuity',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.normal),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: () => showContinuityEntryEditorSheet(
                    context,
                    projectId: widget.projectId,
                  ),
                  icon: const Icon(Icons.add, size: 12),
                  label: const Text('Log Entry'),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh),
                  tooltip: 'Refresh',
                  onPressed: _refresh,
                ),
                IconButton(
                  icon: const Icon(Icons.picture_as_pdf),
                  tooltip: 'Share PDF',
                  onPressed:
                      groups.isEmpty ? null : () => _exportPdf(context, groups),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    onChanged: (value) =>
                        setState(() => _search = value.trim()),
                    decoration: InputDecoration(
                      hintText: 'Search items or notes...',
                      prefixIcon: const Icon(Icons.search, size: 12),
                      isDense: true,
                      suffixIcon: _search.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.clear, size: 12),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _search = '');
                              },
                            ),
                    ),
                  ),
                ),
                if (categories.isNotEmpty) ...[
                  const SizedBox(width: 12),
                  DropdownButton<String?>(
                    value: _categoryFilter,
                    hint: const Text('All categories',
                        style: TextStyle(fontSize: 12)),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('All categories',
                            style: TextStyle(fontSize: 12)),
                      ),
                      for (final category in categories)
                        DropdownMenuItem<String?>(
                          value: category,
                          child: Text(category,
                              style: const TextStyle(fontSize: 12)),
                        ),
                    ],
                    onChanged: (value) =>
                        setState(() => _categoryFilter = value),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: entriesAsync.when(
              data: (entries) => entries.isEmpty
                  ? EmptyState(
                      icon: Icons.track_changes_outlined,
                      title: 'No continuity entries yet',
                      message:
                          'Log where each prop, costume, or set piece was '
                          'last seen — scene, shoot day, state, and a '
                          'reference photo — so every item matches between '
                          'takes and days.',
                      actionLabel: 'Log Entry',
                      onAction: () => showContinuityEntryEditorSheet(
                        context,
                        projectId: widget.projectId,
                      ),
                    )
                  : visibleGroups.isEmpty
                      ? Center(
                          child: Text(
                            'No items match the current filter.',
                            style:
                                TextStyle(fontSize: 12, color: notion.muted),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                          itemCount: visibleGroups.length,
                          itemBuilder: (context, index) => _ItemGroupCard(
                            projectId: widget.projectId,
                            group: visibleGroups[index],
                            notion: notion,
                          ),
                        ),
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(child: Text('Error: $err')),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _refresh() async {
    await ref.read(continuityRepositoryProvider).refresh(widget.projectId);
    if (mounted) {
      showInfoSnackBar(context, 'Continuity log refreshed');
    }
  }

  Future<void> _exportPdf(
    BuildContext context,
    List<ContinuityItemGroup> groups,
  ) async {
    final project = ref.read(projectProvider(widget.projectId));
    if (project == null) return;

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PdfPreviewScreen(
          title: 'Continuity PDF',
          filename: PdfExportService.safeFilename(project.name, 'continuity'),
          buildPdf: (format) => ContinuityPdfExporter.build(
            projectName: project.name,
            groups: groups,
          ),
        ),
      ),
    );
  }
}

class _ItemGroupCard extends ConsumerWidget {
  final String projectId;
  final ContinuityItemGroup group;
  final NotionColors notion;

  const _ItemGroupCard({
    required this.projectId,
    required this.group,
    required this.notion,
  });

  String _whereSeen(ContinuityEntry entry) {
    final parts = <String>[
      if (entry.sceneNumber.isNotEmpty) 'Scene ${entry.sceneNumber}',
      if (entry.dayNumber != null) 'Day ${entry.dayNumber}',
    ];
    return parts.isEmpty ? 'Unplaced' : parts.join(' · ');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lastSeen = group.lastSeen;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      decoration: BoxDecoration(
        border: Border.all(color: notion.border),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              group.itemName,
                              style: const TextStyle(
                                  fontWeight: FontWeight.normal, fontSize: 12),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (group.category.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: notion.chip,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                group.category,
                                style: TextStyle(
                                    fontSize: 12, color: notion.muted),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Last seen: ${_whereSeen(lastSeen)}'
                        '${lastSeen.description.isNotEmpty ? ' — ${lastSeen.description}' : ''}',
                        style: TextStyle(fontSize: 12, color: notion.muted),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: () => showContinuityEntryEditorSheet(
                    context,
                    projectId: projectId,
                    initialItemName: group.itemName,
                    initialCategory: group.category,
                  ),
                  icon: const Icon(Icons.add, size: 12),
                  label: const Text('Log'),
                ),
              ],
            ),
          ),
          for (final entry in group.entries)
            _EntryRow(
              projectId: projectId,
              entry: entry,
              whereSeen: _whereSeen(entry),
              notion: notion,
              isLatest: entry == group.entries.first,
            ),
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}

class _EntryRow extends ConsumerWidget {
  final String projectId;
  final ContinuityEntry entry;
  final String whereSeen;
  final NotionColors notion;
  final bool isLatest;

  const _EntryRow({
    required this.projectId,
    required this.entry,
    required this.whereSeen,
    required this.notion,
    required this.isLatest,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return InkWell(
      onTap: () => showContinuityEntryEditorSheet(
        context,
        projectId: projectId,
        entry: entry,
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: notion.border)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (entry.imagePath != null) ...[
              ShotReferenceImage(
                storedPath: entry.imagePath!,
                width: 56,
                height: 40,
                borderRadius: BorderRadius.circular(6),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          whereSeen,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.normal,
                            color: isLatest
                                ? Theme.of(context).colorScheme.primary
                                : notion.muted,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (isLatest) ...[
                        const SizedBox(width: 6),
                        Text(
                          'latest',
                          style: TextStyle(fontSize: 12, color: notion.faint),
                        ),
                      ],
                    ],
                  ),
                  if (entry.description.isNotEmpty)
                    Text(
                      entry.description,
                      style: TextStyle(
                          fontSize: 12, color: notion.muted, height: 1.3),
                    ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline, size: 12),
              tooltip: 'Delete entry',
              padding: EdgeInsets.zero,
              onPressed: () => ref
                  .read(continuityRepositoryProvider)
                  .deleteEntry(projectId, entry),
            ),
          ],
        ),
      ),
    );
  }
}
