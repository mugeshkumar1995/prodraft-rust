import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/pdf/pdf_export_service.dart';
import '../../../../core/pdf/pdf_preview_screen.dart';
import '../../../../shared/utils/snackbar.dart';
import '../../../../shared/widgets/empty_state.dart';
import '../../../project/presentation/providers/project_provider.dart';
import '../../../shot_list/presentation/providers/shot_list_provider.dart';
import '../../data/models/storyboard_panel.dart';
import '../../services/storyboard_pdf_exporter.dart';
import '../providers/storyboard_provider.dart';
import '../widgets/panel_card.dart';
import '../widgets/panel_editor_sheet.dart';

/// Storyboard tab: panels grouped by scene with drag-reorder within
/// each scene, add/edit/delete, and PDF export.
class StoryboardTab extends ConsumerStatefulWidget {
  final String projectId;

  /// Scene to scroll into view when this tab is shown (e.g. after tapping a
  /// shot's linked-panel thumbnail in the Shot List). Set this to a new
  /// value each time -- unchanged values don't trigger a re-scroll.
  final String? highlightSceneNumber;

  const StoryboardTab({
    Key? key,
    required this.projectId,
    this.highlightSceneNumber,
  }) : super(key: key);

  @override
  ConsumerState<StoryboardTab> createState() => _StoryboardTabState();
}

class _StoryboardTabState extends ConsumerState<StoryboardTab> {
  /// One key per rendered scene section, so a highlighted scene can be
  /// scrolled into view with [Scrollable.ensureVisible].
  final Map<String, GlobalKey> _sceneKeys = {};

  @override
  void initState() {
    super.initState();
    // The tab may be built for the first time already carrying a highlight
    // (e.g. the user's first-ever tap of a shot's panel thumbnail) -- in
    // that case didUpdateWidget below never fires, so kick off the scroll
    // here too.
    final target = widget.highlightSceneNumber;
    if (target != null) {
      _scrollToScene(target);
    }
  }

  @override
  void didUpdateWidget(StoryboardTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    final target = widget.highlightSceneNumber;
    if (target != null && target != oldWidget.highlightSceneNumber) {
      _scrollToScene(target);
    }
  }

  void _scrollToScene(String sceneNumber) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final key = _sceneKeys[sceneNumber];
      final sceneContext = key?.currentContext;
      if (sceneContext == null) {
        if (mounted) {
          showInfoSnackBar(context, 'No storyboard panels for Scene $sceneNumber yet');
        }
        return;
      }
      Scrollable.ensureVisible(
        sceneContext,
        duration: const Duration(milliseconds: 300),
        alignment: 0.1,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final projectId = widget.projectId;
    final panelsByScene = ref.watch(panelsBySceneProvider(projectId));
    final shotsAsync = ref.watch(shotListProvider(projectId));
    final shotLabels = <String, String>{
      for (final shot in shotsAsync.valueOrNull ?? [])
        shot.id: 'Shot ${shot.shotNumber}',
    };

    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
            child: Row(
              children: [
                const Text(
                  'Storyboard',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.normal),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.refresh),
                  tooltip: 'Refresh',
                  onPressed: () => _refresh(context, ref),
                ),
                IconButton(
                  icon: const Icon(Icons.picture_as_pdf),
                  tooltip: 'Share PDF',
                  onPressed: () => _exportPdf(context, ref, panelsByScene),
                ),
              ],
            ),
          ),
          Expanded(
            child: panelsByScene.isEmpty
                ? EmptyState(
                    icon: Icons.image_outlined,
                    title: 'No storyboard panels yet',
                    message:
                        'Add a panel to start visualizing your scenes. You can '
                        'pick an image or draw one from scratch.',
                    actionLabel: 'Add Panel',
                    onAction: () => _addPanel(context),
                  )
                : ListView(
                    padding: const EdgeInsets.only(bottom: 88),
                    children: [
                      for (final entry in panelsByScene.entries)
                        _buildSceneSection(
                          context,
                          ref,
                          entry.key,
                          entry.value,
                          shotLabels,
                        ),
                    ],
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'storyboard_fab',
        onPressed: () => _addPanel(context),
        tooltip: 'Add Panel',
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _buildSceneSection(
    BuildContext context,
    WidgetRef ref,
    String sceneNumber,
    List<StoryboardPanel> panels,
    Map<String, String> shotLabels,
  ) {
    final sceneKey = _sceneKeys.putIfAbsent(sceneNumber, () => GlobalKey());
    return Column(
      key: sceneKey,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Row(
            children: [
              Flexible(
                child: Text(
                  'Scene $sceneNumber',
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.normal),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.blue.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  '${panels.length} panel${panels.length != 1 ? 's' : ''}',
                  style: const TextStyle(fontSize: 12, color: Colors.blue),
                ),
              ),
              const Spacer(),
              IconButton(
                icon: Icon(Icons.add,
                    size: 12, color: Theme.of(context).colorScheme.primary),
                tooltip: 'Add panel to scene $sceneNumber',
                onPressed: () => _addPanel(context, scene: sceneNumber),
              ),
            ],
          ),
        ),
        ReorderableListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          itemCount: panels.length,
          onReorder: (oldIndex, newIndex) =>
              _reorderPanels(ref, panels, oldIndex, newIndex),
          itemBuilder: (context, index) {
            final panel = panels[index];
            return PanelCard(
              key: ValueKey(panel.id),
              panel: panel,
              panelNumber: index + 1,
              shotLabel: panel.shotId != null ? shotLabels[panel.shotId] : null,
              dragHandle: ReorderableDragStartListener(
                index: index,
                child: const Icon(Icons.drag_indicator, color: Colors.grey),
              ),
              onTap: () => showPanelEditorSheet(
                context,
                projectId: widget.projectId,
                panel: panel,
              ),
              onDelete: () => _confirmDelete(context, ref, panel),
            );
          },
        ),
      ],
    );
  }

  Future<void> _refresh(BuildContext context, WidgetRef ref) async {
    await ref
        .read(storyboardRepositoryProvider)
        .refreshPanels(widget.projectId);
    if (context.mounted) {
      showInfoSnackBar(context, 'Storyboard refreshed');
    }
  }

  Future<void> _addPanel(BuildContext context, {String? scene}) async {
    final saved = await showPanelEditorSheet(
      context,
      projectId: widget.projectId,
      initialScene: scene,
    );
    if (saved == true && context.mounted) {
      showInfoSnackBar(context, 'Panel added');
    }
  }

  Future<void> _reorderPanels(
    WidgetRef ref,
    List<StoryboardPanel> panels,
    int oldIndex,
    int newIndex,
  ) async {
    if (newIndex > oldIndex) {
      newIndex--;
    }
    final reordered = [...panels];
    final moved = reordered.removeAt(oldIndex);
    reordered.insert(newIndex, moved);

    await ref.read(storyboardRepositoryProvider).reorderPanels(
      widget.projectId,
      {for (var i = 0; i < reordered.length; i++) reordered[i].id: i},
    );
  }

  void _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    StoryboardPanel panel,
  ) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Panel?'),
        content: const Text('This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(dialogContext);
              try {
                await ref
                    .read(storyboardRepositoryProvider)
                    .deletePanel(widget.projectId, panel.id);
                if (context.mounted) {
                  showInfoSnackBar(context, 'Panel deleted');
                }
              } catch (error) {
                if (context.mounted) {
                  showErrorSnackBar(
                      context, 'Failed to delete panel: $error');
                }
              }
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  void _exportPdf(
    BuildContext context,
    WidgetRef ref,
    Map<String, List<StoryboardPanel>> panelsByScene,
  ) {
    if (panelsByScene.isEmpty) {
      showInfoSnackBar(context, 'No panels to export yet');
      return;
    }
    final project = ref.read(projectProvider(widget.projectId));
    final projectName = project?.name ?? 'Project';
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PdfPreviewScreen(
          title: 'Storyboard PDF',
          filename: PdfExportService.safeFilename(projectName, 'storyboard'),
          buildPdf: (format) => StoryboardPdfExporter.build(
            projectName: projectName,
            panelsByScene: panelsByScene,
          ),
        ),
      ),
    );
  }
}
