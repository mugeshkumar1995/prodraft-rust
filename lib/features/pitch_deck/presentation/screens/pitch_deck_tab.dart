import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/pdf/pdf_preview_screen.dart';
import '../../../../core/services/image_storage_provider.dart';
import '../../../../shared/utils/export_filename.dart';
import '../../../../shared/utils/share_export.dart';
import '../../../../shared/utils/snackbar.dart';
import '../../../../shared/widgets/empty_state.dart';
import '../../../../shared/widgets/responsive.dart';
import '../../../project/presentation/providers/project_provider.dart';
import '../../../shot_list/presentation/providers/shot_list_provider.dart';
import '../../../story/presentation/providers/story_provider.dart';
import '../../../storyboard/presentation/providers/storyboard_provider.dart';
import '../../data/models/pitch_deck_slide.dart';
import '../../services/pitch_deck_generator.dart';
import '../../services/pitch_deck_html_exporter.dart';
import '../../services/pitch_deck_pdf_exporter.dart';
import '../../services/pitch_deck_pptx_exporter.dart';
import '../providers/pitch_deck_provider.dart';
import '../widgets/slide_canvas.dart';
import '../widgets/slide_inspector.dart';
import 'pitch_deck_present_screen.dart';

/// Formats the Export menu offers.
enum _ExportFormat { pdf, powerPoint, html }

/// Toolbar actions that lose their inline button on a phone. Rebuilding
/// deletes every slide, so it keeps a full text label in a menu rather than
/// becoming an unlabelled icon.
enum _DeckAction { rebuild }

/// Pitch Deck tab: a slide rail, a 16:9 canvas, and an inspector, plus
/// full-screen present mode and PDF/PowerPoint/HTML export.
///
/// A project's first visit generates a starter deck from what it already
/// contains (title, story page, storyboard art, shot-list numbers) so the
/// tab opens on something to edit rather than an empty canvas -- see
/// [PitchDeckGenerator].
class PitchDeckTab extends ConsumerStatefulWidget {
  final String projectId;

  const PitchDeckTab({Key? key, required this.projectId}) : super(key: key);

  @override
  ConsumerState<PitchDeckTab> createState() => _PitchDeckTabState();
}

class _PitchDeckTabState extends ConsumerState<PitchDeckTab> {
  static const _saveDebounce = Duration(milliseconds: 400);

  String? _selectedId;

  /// The slide currently being typed into, held locally so the canvas
  /// updates on every keystroke while the database write stays debounced.
  PitchDeckSlide? _draft;
  Timer? _saveTimer;

  /// Guards the one-shot starter-deck generation so an empty deck isn't
  /// regenerated every rebuild (or after the user deletes every slide).
  bool _generationAttempted = false;
  bool _generating = false;

  @override
  void dispose() {
    _saveTimer?.cancel();
    // A pending edit would otherwise be lost when switching tabs.
    _flushDraft();
    super.dispose();
  }

  // --- editing -----------------------------------------------------------

  void _onSlideChanged(PitchDeckSlide slide) {
    setState(() => _draft = slide);
    _saveTimer?.cancel();
    _saveTimer = Timer(_saveDebounce, _flushDraft);
  }

  void _flushDraft() {
    final draft = _draft;
    if (draft == null) return;
    _draft = null;
    ref.read(pitchDeckRepositoryProvider).updateSlide(draft);
  }

  /// Writes any pending edit before an action that reads slides back out of
  /// the database (export, present), so what ships is what's on screen.
  Future<void> _commitPendingEdit() async {
    _saveTimer?.cancel();
    final draft = _draft;
    if (draft == null) return;
    _draft = null;
    await ref.read(pitchDeckRepositoryProvider).updateSlide(draft);
  }

  /// The selected slide, with any in-flight edit applied.
  PitchDeckSlide? _effectiveSlide(List<PitchDeckSlide> slides) {
    if (slides.isEmpty) return null;
    final selected = slides.firstWhere(
      (slide) => slide.id == _selectedId,
      orElse: () => slides.first,
    );
    final draft = _draft;
    return draft != null && draft.id == selected.id ? draft : selected;
  }

  List<PitchDeckSlide> _withDraft(List<PitchDeckSlide> slides) {
    final draft = _draft;
    if (draft == null) return slides;
    return [
      for (final slide in slides) slide.id == draft.id ? draft : slide,
    ];
  }

  // --- deck actions ------------------------------------------------------

  Future<void> _generateStarterDeck({bool replaceExisting = false}) async {
    if (_generating) return;
    setState(() => _generating = true);
    try {
      final projectId = widget.projectId;
      final repository = ref.read(pitchDeckRepositoryProvider);

      final project = ref.read(projectProvider(projectId));
      final story = await ref.read(storyDocumentProvider(projectId).future);
      final panels =
          await ref.read(storyboardPanelsProvider(projectId).future);
      final shots = await ref.read(fetchAllShotsProvider(projectId).future);

      final scenes = shots.map((shot) => shot.sceneNumber).toSet()
        ..removeWhere((scene) => scene.trim().isEmpty);
      final locations = shots.map((shot) => shot.location).toSet()
        ..removeWhere((location) => location.trim().isEmpty);

      final slides = PitchDeckGenerator.build(PitchDeckSeed(
        projectId: projectId,
        projectName: project?.name ?? 'Untitled project',
        description: project?.description ?? '',
        storyBody: story.body,
        panels: panels,
        sceneCount: scenes.length,
        shotCount: shots.length,
        locationCount: locations.length,
      ));

      if (replaceExisting) {
        await repository.deleteAllSlides(projectId);
      }
      await repository.createSlides(projectId, slides);
      if (mounted) {
        setState(() => _selectedId = null);
      }
    } catch (error) {
      if (mounted) {
        showErrorSnackBar(context, 'Could not build the deck: $error');
      }
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  Future<void> _confirmRebuild() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rebuild starter deck?'),
        content: const Text(
          'This deletes every slide in this deck and regenerates it from the '
          'project. Edits you have made will not survive.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Rebuild'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _generateStarterDeck(replaceExisting: true);
    }
  }

  Future<void> _addSlide(
    PitchDeckSlideLayout layout,
    List<PitchDeckSlide> slides,
  ) async {
    await _commitPendingEdit();
    final now = DateTime.now();
    final selectedIndex =
        slides.indexWhere((slide) => slide.id == _selectedId);
    final insertAt = selectedIndex >= 0 ? selectedIndex + 1 : slides.length;

    final created = await ref.read(pitchDeckRepositoryProvider).createSlide(
          PitchDeckSlide(
            id: '',
            projectId: widget.projectId,
            layout: layout,
            title: layout == PitchDeckSlideLayout.quote ? '' : 'New slide',
            orderIndex: insertAt,
            createdAt: now,
            updatedAt: now,
          ),
        );

    // Push everything at or after the insertion point down one place.
    final reordered = <String, int>{};
    for (var i = insertAt; i < slides.length; i++) {
      reordered[slides[i].id] = i + 1;
    }
    if (reordered.isNotEmpty) {
      await ref
          .read(pitchDeckRepositoryProvider)
          .reorderSlides(widget.projectId, reordered);
    }
    if (mounted) setState(() => _selectedId = created.id);
  }

  Future<void> _deleteSlide(PitchDeckSlide slide) async {
    _saveTimer?.cancel();
    _draft = null;
    await ref
        .read(pitchDeckRepositoryProvider)
        .deleteSlide(widget.projectId, slide.id);
    if (mounted) setState(() => _selectedId = null);
  }

  /// [newIndex] arrives already adjusted for the removed item, since the
  /// rail uses `onReorderItem` rather than the deprecated `onReorder`.
  Future<void> _reorder(
    List<PitchDeckSlide> slides,
    int oldIndex,
    int newIndex,
  ) async {
    final working = [...slides];
    final moved = working.removeAt(oldIndex);
    working.insert(newIndex, moved);

    await ref.read(pitchDeckRepositoryProvider).reorderSlides(
          widget.projectId,
          {for (var i = 0; i < working.length; i++) working[i].id: i},
        );
  }

  Future<void> _pickImage(PitchDeckSlide slide) async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 2560,
        maxHeight: 2560,
      );
      if (picked == null) return;
      final path = await ref
          .read(imageStorageProvider)
          .importPicked(picked, widget.projectId);
      _onSlideChanged(slide.copyWith(imagePath: path));
    } catch (error) {
      if (mounted) {
        showErrorSnackBar(context, 'Failed to pick image: $error');
      }
    }
  }

  // --- export ------------------------------------------------------------

  Future<void> _present(List<PitchDeckSlide> slides) async {
    await _commitPendingEdit();
    if (!mounted || slides.isEmpty) return;
    final startAt = slides.indexWhere((slide) => slide.id == _selectedId);
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (context) => PitchDeckPresentScreen(
          slides: _withDraft(slides),
          initialIndex: startAt < 0 ? 0 : startAt,
        ),
      ),
    );
  }

  Future<void> _export(
    _ExportFormat format,
    List<PitchDeckSlide> slides,
  ) async {
    await _commitPendingEdit();
    if (!mounted) return;
    if (slides.isEmpty) {
      showInfoSnackBar(context, 'Add a slide before exporting');
      return;
    }

    final projectName =
        ref.read(projectProvider(widget.projectId))?.name ?? 'Project';
    final exportable = _withDraft(slides);

    try {
      switch (format) {
        case _ExportFormat.pdf:
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (context) => PdfPreviewScreen(
                title: '$projectName — Pitch Deck',
                filename: exportFilename(projectName, 'pitch-deck', 'pdf'),
                buildPdf: (format) => PitchDeckPdfExporter.build(
                  projectName: projectName,
                  slides: exportable,
                ),
              ),
            ),
          );
          break;

        case _ExportFormat.powerPoint:
          final bytes = await PitchDeckPptxExporter.build(
            projectName: projectName,
            slides: exportable,
          );
          if (!mounted) return;
          await shareExportBytes(
            context,
            bytes: bytes,
            filename: exportFilename(projectName, 'pitch-deck', 'pptx'),
            subject: '$projectName — Pitch Deck',
          );
          break;

        case _ExportFormat.html:
          final bytes = await PitchDeckHtmlExporter.buildBytes(
            projectName: projectName,
            slides: exportable,
          );
          if (!mounted) return;
          await shareExportBytes(
            context,
            bytes: bytes,
            filename: exportFilename(projectName, 'pitch-deck', 'html'),
            subject: '$projectName — Pitch Deck',
          );
          break;
      }
    } catch (error) {
      if (mounted) {
        showErrorSnackBar(context, 'Export failed: $error');
      }
    }
  }

  // --- build -------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final slidesAsync = ref.watch(pitchDeckSlidesProvider(widget.projectId));

    return slidesAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(child: Text('Could not load deck: $error')),
      data: (slides) {
        // First visit with nothing saved: build the starter deck once.
        if (slides.isEmpty && !_generationAttempted && !_generating) {
          _generationAttempted = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _generateStarterDeck();
          });
        }
        return _buildDeck(context, slides);
      },
    );
  }

  Widget _buildDeck(BuildContext context, List<PitchDeckSlide> slides) {
    final theme = Theme.of(context);
    final selected = _effectiveSlide(slides);
    final projectName =
        ref.watch(projectProvider(widget.projectId))?.name ?? 'Project';

    return Column(
      children: [
        _buildToolbar(context, slides),
        const Divider(height: 1),
        if (slides.isEmpty)
          Expanded(
            child: _generating
                ? const Center(child: CircularProgressIndicator())
                : EmptyState(
                    icon: Icons.slideshow_outlined,
                    title: 'No slides yet',
                    message:
                        'Build a starter deck from this project, or add your '
                        'first slide by hand.',
                    actionLabel: 'Build starter deck',
                    onAction: _generateStarterDeck,
                  ),
          )
        else if (isDesktop(context))
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(width: 148, child: _buildRail(context, slides)),
                const VerticalDivider(width: 1),
                Expanded(
                  child: Container(
                    color: theme.colorScheme.surfaceContainerHighest
                        .withValues(alpha: 0.35),
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      children: [
                        Expanded(
                          child: Center(
                            child: selected == null
                                ? const SizedBox.shrink()
                                : SlideCanvas(
                                    slide: selected,
                                    fallbackSubtitle: projectName,
                                  ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _statusLine(slides, selected),
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ),
                const VerticalDivider(width: 1),
                SizedBox(
                  width: 268,
                  child: selected == null
                      ? const SizedBox.shrink()
                      : SlideInspector(
                          key: ValueKey(selected.id),
                          slide: selected,
                          onChanged: _onSlideChanged,
                          onPickImage: () => _pickImage(selected),
                          onClearImage: () => _onSlideChanged(
                              selected.copyWith(clearImagePath: true)),
                        ),
                ),
              ],
            ),
          )
        else
          // Phone: the three panes stack instead of sitting side by side.
          // The rail lies down across the top and the canvas becomes the
          // inspector's scroll header, so canvas and fields share one
          // scroll rather than each fighting for a slice of 393dp.
          Expanded(
            child: Column(
              children: [
                SizedBox(
                  // Tall enough for a 120dp-wide 16:9 thumbnail plus its
                  // caption row, with slack for larger text scales.
                  height: 120,
                  child: _buildRail(context, slides, horizontal: true),
                ),
                const Divider(height: 1),
                Expanded(
                  child: selected == null
                      ? const SizedBox.shrink()
                      : SlideInspector(
                          key: ValueKey(selected.id),
                          slide: selected,
                          onChanged: _onSlideChanged,
                          onPickImage: () => _pickImage(selected),
                          onClearImage: () => _onSlideChanged(
                              selected.copyWith(clearImagePath: true)),
                          header: Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SlideCanvas(
                                  slide: selected,
                                  fallbackSubtitle: projectName,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  _statusLine(slides, selected),
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  String _statusLine(List<PitchDeckSlide> slides, PitchDeckSlide? selected) {
    if (selected == null) return '';
    final index = slides.indexWhere((s) => s.id == selected.id) + 1;
    return 'Slide $index of ${slides.length} · 16:9';
  }

  Widget _buildToolbar(BuildContext context, List<PitchDeckSlide> slides) {
    // Four labelled buttons need ~450dp. On a phone the labels drop away
    // and "Rebuild from project" -- destructive, so a bare icon would be a
    // bad trade -- moves into an overflow menu with its label intact.
    final compact = !isDesktop(context);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          PopupMenuButton<PitchDeckSlideLayout>(
            tooltip: 'Add slide',
            onSelected: (layout) => _addSlide(layout, slides),
            itemBuilder: (context) => [
              for (final layout in PitchDeckSlideLayout.values)
                PopupMenuItem(value: layout, child: Text(layout.label)),
            ],
            child: _ToolbarButton(
              icon: Icons.add,
              label: 'Add slide',
              showLabel: !compact,
            ),
          ),
          const SizedBox(width: 8),
          if (!compact) ...[
            InkWell(
              onTap: _generating ? null : _confirmRebuild,
              child: const _ToolbarButton(
                icon: Icons.auto_awesome_outlined,
                label: 'Rebuild from project',
              ),
            ),
            const SizedBox(width: 8),
          ],
          Tooltip(
            message: 'Present',
            child: InkWell(
              onTap: slides.isEmpty ? null : () => _present(slides),
              child: _ToolbarButton(
                icon: Icons.play_arrow_outlined,
                label: 'Present',
                showLabel: !compact,
              ),
            ),
          ),
          if (compact) ...[
            const SizedBox(width: 8),
            PopupMenuButton<_DeckAction>(
              tooltip: 'Deck actions',
              onSelected: (_) {
                if (!_generating) _confirmRebuild();
              },
              itemBuilder: (context) => const [
                PopupMenuItem(
                  value: _DeckAction.rebuild,
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.auto_awesome_outlined, size: 18),
                    title: Text('Rebuild from project'),
                  ),
                ),
              ],
              child: const _ToolbarButton(
                icon: Icons.more_vert,
                label: 'More',
                showLabel: false,
              ),
            ),
          ],
          const Spacer(),
          PopupMenuButton<_ExportFormat>(
            tooltip: 'Share',
            onSelected: (format) => _export(format, slides),
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: _ExportFormat.pdf,
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.picture_as_pdf_outlined, size: 18),
                  title: Text('PDF'),
                ),
              ),
              PopupMenuItem(
                value: _ExportFormat.powerPoint,
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.slideshow_outlined, size: 18),
                  title: Text('PowerPoint'),
                ),
              ),
              PopupMenuItem(
                value: _ExportFormat.html,
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.public_outlined, size: 18),
                  title: Text('HTML deck'),
                ),
              ),
            ],
            child: _ToolbarButton(
              icon: Icons.ios_share,
              label: 'Share',
              emphasized: true,
              showLabel: !compact,
            ),
          ),
        ],
      ),
    );
  }

  /// The slide strip. Vertical on desktop as a left column; [horizontal]
  /// lays the same tiles out across the top for the phone layout, where a
  /// 148dp column would eat a third of the screen.
  Widget _buildRail(
    BuildContext context,
    List<PitchDeckSlide> slides, {
    bool horizontal = false,
  }) {
    final theme = Theme.of(context);
    final withDraft = _withDraft(slides);

    return ReorderableListView.builder(
      padding: const EdgeInsets.all(8),
      scrollDirection: horizontal ? Axis.horizontal : Axis.vertical,
      itemCount: withDraft.length,
      onReorderItem: (oldIndex, newIndex) =>
          _reorder(slides, oldIndex, newIndex),
      itemBuilder: (context, index) {
        final slide = withDraft[index];
        final isSelected = slide.id == _effectiveSlide(slides)?.id;
        return Padding(
          key: ValueKey(slide.id),
          padding: horizontal
              ? const EdgeInsets.only(right: 8)
              : const EdgeInsets.only(bottom: 8),
          child: SizedBox(
            // Horizontal lists have no cross-axis width to derive a tile
            // size from, so the thumbnail gets an explicit one.
            width: horizontal ? 120 : null,
            child: InkWell(
              onTap: () {
                _flushDraft();
                setState(() => _selectedId = slide.id);
              },
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  border: Border.all(
                    color: isSelected
                        ? theme.colorScheme.primary
                        : theme.dividerColor,
                    width: isSelected ? 2 : 1,
                  ),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SlideCanvas(slide: slide),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${index + 1} · ${slide.layout.label}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                        InkWell(
                          onTap: () => _deleteSlide(slide),
                          child: Icon(Icons.close,
                              size: 14, color: theme.hintColor),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Flat toolbar affordance matching the desktop chrome's density.
class _ToolbarButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool emphasized;

  /// False on narrow screens, where the button shrinks to its icon. The
  /// label is still passed in so it can back a tooltip or menu entry.
  final bool showLabel;

  const _ToolbarButton({
    Key? key,
    required this.icon,
    required this.label,
    this.emphasized = false,
    this.showLabel = true,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = emphasized ? theme.colorScheme.primary : null;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: showLabel ? 10 : 8,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        border: Border.all(
          color: emphasized ? theme.colorScheme.primary : theme.dividerColor,
        ),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: showLabel ? 14 : 18, color: color),
          if (showLabel) ...[
            const SizedBox(width: 6),
            Text(label,
                style: theme.textTheme.bodySmall?.copyWith(color: color)),
          ],
        ],
      ),
    );
  }
}
