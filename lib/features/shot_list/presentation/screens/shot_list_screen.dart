import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;

import '../../../../config/app_theme.dart';
import '../../../../core/pdf/pdf_export_service.dart';
import '../../../../core/pdf/pdf_preview_screen.dart';
import '../../../../core/services/image_storage_provider.dart';
import '../../../../shared/models/shortcut_action.dart';
import '../../../../shared/providers/keyboard_shortcuts_provider.dart';
import '../../../../shared/utils/export_filename.dart';
import '../../../../shared/utils/share_export.dart';
import '../../../../shared/utils/snackbar.dart';
import '../../../../shared/widgets/responsive.dart';
import '../../../../shared/widgets/top_right_notification.dart';
import '../../../project/presentation/providers/project_provider.dart';
import '../../../schedule/data/models/schedule_enums.dart';
import '../../../storyboard/data/models/storyboard_panel.dart';
import '../../../storyboard/presentation/providers/storyboard_provider.dart';
import '../../../storyboard/presentation/widgets/panel_editor_sheet.dart';
import '../../../tags/data/models/tag_category.dart';
import '../../../tags/presentation/providers/tag_providers.dart';
import '../../data/models/option_value.dart';
import '../../data/models/shot.dart';
import '../../services/shot_export_runner.dart';
import '../../services/shot_list_data_exporter.dart';
import '../../services/shot_list_pdf_exporter.dart';
import '../providers.dart';
import '../widgets/filter_bottom_sheet.dart';
import '../widgets/inline_shot_editor.dart';
import '../widgets/inline_shot_row_editor.dart';
import '../widgets/shot_columns.dart';
import '../widgets/shot_gallery_view.dart';
import '../widgets/shot_image_library_import_dialog.dart';
import '../widgets/shot_image_suggestion_picker.dart';
import '../widgets/shot_list_tile.dart';
import '../widgets/shot_reference_image.dart';

/// Which visual layout the Shots screen renders shots in.
enum ShotView { table, gallery }

/// Which file format the export toolbar button produces.
/// Orders a set of columns back into their fixed [ShotExportColumn]
/// declaration order, since checkbox selection doesn't preserve order.
extension _OrderedShotExportColumns on Set<ShotExportColumn> {
  List<ShotExportColumn> toOrderedList() =>
      ShotExportColumn.values.where(contains).toList();
}

/// Which file format the Share toolbar button builds. Where the result goes
/// is the share menu's decision, not this enum's.
enum _ExportFormat { pdf, excel, csv, json }

/// Main Shot List Screen
/// Displays all shots (scene shown as its own column) with filtering,
/// sorting, optional grouping (none / location / cast), and search.
class ShotListScreen extends ConsumerStatefulWidget {
  final String projectId;
  final VoidCallback? onAddShot;
  final Function(Shot)? onShotTap;

  /// When true, the screen renders as a workspace tab: no AppBar of its
  /// own, actions move into an inline toolbar row.
  final bool embedded;

  /// Called when the user taps a shot's linked storyboard panel thumbnail.
  /// The parent workspace is expected to switch to the Storyboard tab and
  /// scroll to this scene.
  final void Function(String sceneNumber)? onNavigateToStoryboard;

  const ShotListScreen({
    Key? key,
    required this.projectId,
    this.onAddShot,
    this.onShotTap,
    this.embedded = false,
    this.onNavigateToStoryboard,
  }) : super(key: key);

  @override
  ConsumerState<ShotListScreen> createState() => _ShotListScreenState();
}

/// Sentinel key for the "add a shot in a brand-new group" inline editor.
const String _kNewGroupKey = ' __new_group__';

/// Width at or above which this screen uses the spreadsheet table; below it,
/// shots render as stacked tiles. Deliberately lower than the app-wide
/// [kDesktopBreakpoint] -- the table stays usable on a tablet that the rest of
/// the app already treats as mobile.
const double _kTableLayoutBreakpoint = 800.0;

class _ShotListScreenState extends ConsumerState<ShotListScreen> {
  late TextEditingController _searchController;

  /// IDs of shots currently being edited inline (in place, no dialog).
  /// On desktop these render as spreadsheet-style in-grid rows; on mobile as
  /// a stacked form.
  final Set<String> _editingIds = {};

  /// IDs of shots being edited in the full stacked form (the extra columns not
  /// shown in the grid: scene, location, duration, day, notes). Desktop only.
  final Set<String> _detailEditIds = {};

  /// Which on-screen group (scene/location/cast section) has an open inline
  /// "add shot" editor. Holds the group's key, or [_kNewGroupKey] for a shot
  /// added from the top-level FAB. Null when no add editor is open.
  String? _addGroupKey;

  /// Shot number pre-filled into the currently open "add" editor.
  int _addShotNumber = 1;

  /// Columns included in the CSV/Excel export or download, last chosen in
  /// the column-picker dialog. Kept for the life of the screen so re-running
  /// an export doesn't reset the selection back to "everything".
  Set<ShotExportColumn> _selectedExportColumns = ShotExportColumn.values.toSet();

  /// Columns included in the PDF table export or download, last chosen in
  /// the column-picker dialog.
  Set<ShotExportColumn> _selectedPdfColumns = kDefaultShotPdfColumns.toSet();

  /// Whether the PDF table export/download includes the IMAGE column.
  bool _includePdfImage = true;

  /// Table (spreadsheet-style, groupable) vs Gallery (card grid) layout.
  ShotView _shotView = ShotView.table;

  /// Whether the search bar is currently shown. Toggled via the search
  /// icon in the toolbar so it can be collapsed out of the way.
  bool _searchBarVisible = true;

  final FocusNode _keyboardFocusNode = FocusNode();

  /// Shared controller for horizontal table scroll so the Listener and
  /// SingleChildScrollView are attached to the same position.
  final ScrollController _tableHScrollController = ScrollController();

  /// Group keys the user has collapsed. Groups start expanded, so absence
  /// means expanded. Tracked here (rather than left to each ExpansionTile's
  /// own state) because a group's rows are now sibling slivers of its header
  /// -- the build needs to know whether to emit them at all.
  final Set<String> _collapsedGroups = <String>{};

  /// How long an export may run before it earns a progress indicator.
  /// Below this, a snackbar would flash in and straight back out; above it,
  /// silence reads as a dead click.
  static const Duration _exportProgressDelay = Duration(milliseconds: 500);

  /// A desktop group's card margin, and the padding inside it that the
  /// column headers and rows sit in.
  static const double _groupCardMarginH = 16;
  static const double _groupContentPadH = 12;

  /// Total horizontal space a group spends on chrome before a row starts.
  ///
  /// The horizontally-scrolling box is sized to the table's content width
  /// *plus* this, so a row still receives exactly its content width after
  /// the card margin and content padding are taken out of it. (Sizing the
  /// box to the content width alone hands rows 56px less than they asked
  /// for, and every row overflows by exactly that much.)
  static const double _groupChromeWidth =
      (_groupCardMarginH + _groupContentPadH) * 2;

  /// Keys for currently open inline row editors / full-form editors, so a
  /// Ctrl+S press can reach into whichever editor is open and commit it
  /// (mirroring that editor's own Save button/checkmark). Keyed the same
  /// way as each editor's [ValueKey] (shot id, or the add-editor's group
  /// key) so a lookup always matches the live widget instance.
  final Map<String, GlobalKey<InlineShotRowEditorState>> _rowEditorKeys = {};
  final Map<String, GlobalKey<InlineShotEditorState>> _formEditorKeys = {};

  GlobalKey<InlineShotRowEditorState> _rowEditorKey(String id) =>
      _rowEditorKeys.putIfAbsent(id, () => GlobalKey());

  GlobalKey<InlineShotEditorState> _formEditorKey(String id) =>
      _formEditorKeys.putIfAbsent(id, () => GlobalKey());

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
  }

  void _startAddNewShot() {
    setState(() {
      _addGroupKey = _kNewGroupKey;
      _addShotNumber = 1;
    });
  }

  void _startAddToGroup(String groupKey, List<Shot> shotsInGroup) {
    final nextNumber = shotsInGroup.isEmpty
        ? 1
        : (shotsInGroup
                .map((s) => s.shotNumber)
                .reduce((a, b) => a > b ? a : b) +
            1);
    setState(() {
      _addGroupKey = groupKey;
      _addShotNumber = nextNumber;
    });
  }

  void _closeAddEditor() => setState(() {
        if (_addGroupKey != null) {
          _rowEditorKeys.remove('row-add-$_addGroupKey-$_addShotNumber');
          _formEditorKeys.remove('add-$_addGroupKey-$_addShotNumber');
        }
        _addGroupKey = null;
      });

  void _startEditing(Shot shot) => setState(() => _editingIds.add(shot.id));

  void _startDetailEditing(Shot shot) =>
      setState(() => _detailEditIds.add(shot.id));

  void _stopEditing(String shotId) => setState(() {
        _editingIds.remove(shotId);
        _detailEditIds.remove(shotId);
        _rowEditorKeys.remove(shotId);
        _formEditorKeys.remove(shotId);
      });

  /// Ctrl+S handler: commits whichever inline editor(s) are currently open,
  /// the same way pressing that editor's own Save button/checkmark would.
  /// A no-op when nothing is being edited.
  void _saveOpenEditors() {
    for (final id in _editingIds) {
      _rowEditorKeys[id]?.currentState?.save();
    }
    for (final id in _detailEditIds) {
      _formEditorKeys[id]?.currentState?.save();
    }
    if (_addGroupKey != null) {
      final addId = '$_addGroupKey-$_addShotNumber';
      _rowEditorKeys['row-add-$addId']?.currentState?.save();
      _formEditorKeys['add-$addId']?.currentState?.save();
    }
  }

  void _handleKey(KeyEvent event) {
    if (event is! KeyDownEvent) return;
    final ctrl = HardwareKeyboard.instance.isControlPressed;
    final shortcuts = ref.read(keyboardShortcutsProvider);
    bool bound(ShortcutAction action) =>
        shortcuts[action]?.matches(event, ctrlPressed: ctrl) ?? false;

    if (bound(ShortcutAction.shotListSave)) {
      _saveOpenEditors();
      return;
    }
    if (bound(ShortcutAction.shotListDownload)) {
      _downloadShotsPdf(context);
    }
  }

  /// Quick popup to show/hide table columns. Backed by the same
  /// [shotColumnSettingsProvider] as the dedicated Customize Columns tab, so
  /// changes made here or there stay in sync everywhere.
  void _showColumnsMenu() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Show columns'),
          content: SizedBox(
            width: 320,
            height: MediaQuery.of(context).size.height * 0.6,
            child: Consumer(
              builder: (context, ref, _) {
                final settings = ref.watch(shotColumnSettingsProvider);
                final notifier = ref.read(shotColumnSettingsProvider.notifier);
                return ListView(
                  shrinkWrap: true,
                  children: [
                    for (final column in settings.order)
                      CheckboxListTile(
                        dense: true,
                        controlAffinity: ListTileControlAffinity.leading,
                        title: Text(_titleCase(column.label)),
                        value: settings.visible.contains(column),
                        // Description can't be hidden.
                        onChanged: column.canHide
                            ? (checked) =>
                                notifier.setVisible(column, checked ?? false)
                            : null,
                      ),
                  ],
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                ref.read(shotColumnSettingsProvider.notifier).resetToDefaults();
                Navigator.pop(dialogContext);
              },
              child: const Text('Reset'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Done'),
            ),
          ],
        );
      },
    );
  }

  /// "SHOT SIZE" -> "Shot size" for the friendlier column-picker labels.
  String _titleCase(String upper) {
    final lower = upper.toLowerCase();
    return lower.isEmpty ? lower : lower[0].toUpperCase() + lower.substring(1);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _keyboardFocusNode.dispose();
    _tableHScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final groupedShots = ref.watch(groupedShotsProvider(widget.projectId));
    final groupBy = ref.watch(shotFilterProvider).groupBy;
    final serialNumbers =
        ref.watch(shotSerialNumbersProvider(widget.projectId));
    final shotCounts = ref.watch(shotCountsProvider(widget.projectId));
    // Sourced live from the Cast/Location master lists (managed in the
    // Lists tab) rather than derived from what's already typed into shots,
    // so a newly-added entry shows up in the filter immediately.
    final uniqueLocations = ref
        .watch(locationTagValuesProvider(widget.projectId))
        .map((v) => v.name)
        .toList();
    final uniqueCharacters = ref
        .watch(castTagValuesProvider(widget.projectId))
        .map((v) => v.name)
        .toList();
    final uniqueDays = ref.watch(uniqueDaysProvider(widget.projectId));
    final columnSettings = ref.watch(shotColumnSettingsProvider);
    final visibleColumns = columnSettings.visibleOrdered;
    final panelsByShotId =
        ref.watch(panelsByShotIdProvider(widget.projectId));

    final actions = [
      // Add a new shot -- moved up here from a bottom-right FAB so it sits
      // with the rest of the toolbar actions at the top of the screen.
      IconButton(
        icon: const Icon(Icons.add),
        tooltip: 'Add Shot',
        onPressed: widget.onAddShot ?? _startAddNewShot,
      ),
      // Refresh from disk (picks up changes made in another window/session)
      IconButton(
        icon: const Icon(Icons.refresh),
        tooltip: 'Refresh',
        onPressed: () => _refresh(context, ref),
      ),
      // Import reference images into the per-shot-type suggestion library
      IconButton(
        icon: const Icon(Icons.add_photo_alternate_outlined),
        tooltip: 'Import reference images',
        onPressed: () => _importReferenceImages(context),
      ),
      // Share the shot list. This picks the *format* only -- where it goes
      // (chat apps, disk, clipboard, printer) is the share menu's job, which
      // is why there's no longer a separate Download button beside this one.
      PopupMenuButton<_ExportFormat>(
        icon: const Icon(Icons.ios_share),
        tooltip: 'Share',
        onSelected: (format) => _exportShots(context, format),
        itemBuilder: (context) => [
          PopupMenuItem(
            value: _ExportFormat.pdf,
            child: ListTile(
              leading: const Icon(Icons.picture_as_pdf_outlined),
              title: Text(_shotView == ShotView.gallery
                  ? 'Gallery as PDF'
                  : 'PDF'),
              contentPadding: EdgeInsets.zero,
            ),
          ),
          const PopupMenuItem(
            value: _ExportFormat.excel,
            child: ListTile(
              leading: Icon(Icons.table_chart_outlined),
              title: Text('Excel'),
              contentPadding: EdgeInsets.zero,
            ),
          ),
          const PopupMenuItem(
            value: _ExportFormat.csv,
            child: ListTile(
              leading: Icon(Icons.grid_on_outlined),
              title: Text('CSV'),
              contentPadding: EdgeInsets.zero,
            ),
          ),
          const PopupMenuItem(
            value: _ExportFormat.json,
            child: ListTile(
              leading: Icon(Icons.data_object_outlined),
              title: Text('JSON'),
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ],
      ),
      // Settings icon (adds settings button on top)
      IconButton(
        key: const Key('project_settings_btn'),
        icon: const Icon(Icons.settings),
        tooltip: 'Project Settings',
        onPressed: () {
          _showProjectSettingsDialog(context, ref);
        },
      ),
      // Filter icon
      IconButton(
        icon: const Icon(Icons.tune),
        tooltip: 'Filter & Sort',
        onPressed: () {
          showModalBottomSheet(
            context: context,
            builder: (context) => FilterBottomSheet(
              projectId: widget.projectId,
              availableLocations: uniqueLocations,
              availableCharacters: uniqueCharacters,
              availableDays: uniqueDays,
            ),
          );
        },
      ),
      // Show/hide columns
      IconButton(
        icon: const Icon(Icons.view_column_outlined),
        tooltip: 'Columns',
        onPressed: _showColumnsMenu,
      ),
      // Show/hide the search bar
      IconButton(
        icon: Icon(_searchBarVisible ? Icons.search_off : Icons.search),
        tooltip: _searchBarVisible ? 'Hide search' : 'Show search',
        onPressed: () =>
            setState(() => _searchBarVisible = !_searchBarVisible),
      ),
    ];

    return KeyboardListener(
      focusNode: _keyboardFocusNode,
      autofocus: true,
      onKeyEvent: _handleKey,
      child: Scaffold(
      appBar: widget.embedded
          ? null
          : AppBar(
              title: const Text('Shot List'),
              elevation: 0,
              actions: actions,
            ),
      body: Column(
        children: [
          // Inline toolbar replaces the AppBar when embedded as a tab
          if (widget.embedded)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
              child: Row(
                children: [
                  const Text(
                    'Shot List',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.normal,
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Narrow (mobile) widths can't fit the title plus every
                  // toolbar icon on one line -- rather than overflow, let the
                  // icons scroll horizontally in the space left after the
                  // title instead of forcing them all to fit.
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: actions,
                      ),
                    ),
                  ),
                ],
              ),
            ),

          // Search bar -- collapsible via the search toggle icon above.
          if (_searchBarVisible)
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                controller: _searchController,
                onChanged: (value) {
                  ref
                      .read(shotFilterProvider.notifier)
                      .setSearchQuery(value);
                },
                decoration: InputDecoration(
                  hintText: 'Search shots...',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            _searchController.clear();
                            ref
                                .read(shotFilterProvider.notifier)
                                .setSearchQuery('');
                          },
                        )
                      : null,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),

          // Total / completed summary + Table/Gallery toggle. Side by side
          // on desktop; on a phone the toggle alone eats most of the width,
          // leaving the stats too little to render, so they stack instead.
          // Uses _kTableLayoutBreakpoint, not the app-wide kDesktopBreakpoint,
          // so this flips on the same width as the table/tile switch below.
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: MediaQuery.of(context).size.width >= _kTableLayoutBreakpoint
                ? Row(
                    children: [
                      Expanded(child: _buildStatsBar(context, shotCounts)),
                      _buildViewToggle(context),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildStatsBar(context, shotCounts),
                      const SizedBox(height: 4),
                      _buildViewToggle(context),
                    ],
                  ),
          ),
          const SizedBox(height: 8),

          // Shots list
          Expanded(
            child: _shotView == ShotView.gallery
                ? _buildGalleryBody(context, groupedShots, panelsByShotId)
                : (groupedShots.isEmpty && _addGroupKey != _kNewGroupKey)
                    ? _buildEmptyState(context)
                    : _buildTableBody(
                        context,
                        groupedShots,
                        visibleColumns,
                        columnSettings,
                        panelsByShotId,
                        serialNumbers,
                        groupBy,
                      ),
          ),
        ],
      ),
      ),
    );
  }

  /// Builds an inline add editor (no dialog window). [sceneNumber] is the
  /// scene to pre-fill.
  Widget _buildAddEditor(BuildContext context, {required String sceneNumber}) {
    return InlineShotEditor(
      // Key ensures a fresh editor state when switching target group.
      key: _formEditorKey('add-$_addGroupKey-$_addShotNumber'),
      projectId: widget.projectId,
      initialScene: sceneNumber,
      initialShotNumber: _addShotNumber,
      onCancel: _closeAddEditor,
      onSaved: (saved) {
        _closeAddEditor();
        _showMessage(context, 'Shot added');
      },
    );
  }

  Future<void> _refresh(BuildContext context, WidgetRef ref) async {
    await ref.read(shotListRepositoryProvider).refreshShots(widget.projectId);
    if (context.mounted) {
      _showMessage(context, 'Shot list refreshed');
    }
  }

  /// Every dropdown field's current values for this project, for exporters
  /// to resolve a shot's Status/Shot Size/Shot Type/Movement keys to labels.
  ShotOptionLookups _optionLookups() => ShotOptionLookups(
        shotSize: ref.read(shotSizeOptionsProvider(widget.projectId)),
        shotType: ref.read(shotTypeOptionsProvider(widget.projectId)),
        movement: ref.read(movementOptionsProvider(widget.projectId)),
        status: ref.read(statusOptionsProvider(widget.projectId)),
      );

  Future<void> _exportShots(BuildContext context, _ExportFormat format) async {
    final project = ref.read(projectProvider(widget.projectId));
    final shotsGrouped = ref.read(shotsBySceneProvider(widget.projectId));

    if (shotsGrouped.isEmpty) {
      showInfoSnackBar(context, 'No shots to export yet');
      return;
    }

    final projectName = project?.name ?? 'Project';
    final options = _optionLookups();
    final panelsByShotId =
        ref.read(panelsByShotIdProvider(widget.projectId));

    switch (format) {
      case _ExportFormat.pdf:
        // The Gallery view exports as a thumbnail card grid (matching what's
        // on screen); Table view exports as the spreadsheet-style PDF.
        final isGallery = _shotView == ShotView.gallery;
        if (!isGallery) {
          final confirmed = await _pickPdfExportColumns(context);
          if (!confirmed || !context.mounted) return;
        }
        if (!context.mounted) return;
        final pdfTitle = isGallery ? 'Shot Gallery PDF' : 'Shot List PDF';
        final pdfFilename = PdfExportService.safeFilename(
            projectName, isGallery ? 'shot-gallery' : 'shot-list');
        // PDF now lands on the same destination menu as every other format.
        // The preview screen is offered there as "Preview and print" instead
        // of being forced on the way to saving or sharing.
        await _runExport(
          context,
          request: ShotExportRequest.prepare(
            format:
                isGallery ? ShotExportFormat.galleryPdf : ShotExportFormat.tablePdf,
            projectName: projectName,
            shotsByScene: shotsGrouped,
            options: options,
            columns: _selectedPdfColumns.toOrderedList(),
            includeImage: _includePdfImage,
            linkedImagePathFor: (shot) =>
                _linkedPanelFor(shot, panelsByShotId)?.imagePath,
          ),
          deliver: (context, bytes) => shareExportBytes(
            context,
            bytes: bytes,
            filename: pdfFilename,
            subject:
                '$projectName — ${isGallery ? 'Shot Gallery' : 'Shot List'}',
            onPreviewAndPrint: () async {
              if (!context.mounted) return;
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => PdfPreviewScreen(
                    title: pdfTitle,
                    filename: pdfFilename,
                    // Already built -- reuse the bytes rather than rendering a
                    // 2000-shot PDF a second time just to preview it.
                    buildPdf: (_) async => bytes,
                  ),
                ),
              );
            },
          ),
        );
        break;

      case _ExportFormat.excel:
        final columns = await _pickExportColumns(context);
        if (columns == null || !context.mounted) return;
        await _runExport(
          context,
          request: ShotExportRequest.prepare(
            format: ShotExportFormat.excel,
            projectName: projectName,
            shotsByScene: shotsGrouped,
            options: options,
            columns: columns,
          ),
          deliver: (context, bytes) => shareExportBytes(
            context,
            bytes: bytes,
            filename: exportFilename(projectName, 'shot-list', 'xlsx'),
            subject: '$projectName — Shot List',
          ),
        );
        break;

      case _ExportFormat.csv:
        final columns = await _pickExportColumns(context);
        if (columns == null || !context.mounted) return;
        await _runExport(
          context,
          request: ShotExportRequest.prepare(
            format: ShotExportFormat.csv,
            projectName: projectName,
            shotsByScene: shotsGrouped,
            options: options,
            columns: columns,
          ),
          deliver: (context, bytes) => shareExportBytes(
            context,
            bytes: bytes,
            filename: exportFilename(projectName, 'shot-list', 'csv'),
            subject: '$projectName — Shot List',
          ),
        );
        break;

      case _ExportFormat.json:
        await _runExport(
          context,
          request: ShotExportRequest.prepare(
            format: ShotExportFormat.json,
            projectName: projectName,
            shotsByScene: shotsGrouped,
            options: options,
          ),
          deliver: (context, bytes) => shareExportBytes(
            context,
            bytes: bytes,
            filename: exportFilename(projectName, 'shot-list', 'json'),
            subject: '$projectName — Shot List',
          ),
        );
        break;
    }
  }

  /// Builds [request] on a background isolate and hands the bytes to
  /// [deliver], keeping the window responsive throughout.
  ///
  /// A spinner snackbar appears only if the build outlasts
  /// [_exportProgressDelay] -- a small project's export finishes inside that
  /// window and shows nothing, while a 2,000-shot one gets an indicator
  /// instead of looking like a dead click.
  Future<void> _runExport(
    BuildContext context, {
    required ShotExportRequest request,
    required Future<void> Function(BuildContext context, Uint8List bytes)
        deliver,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final shots = request.shotCount;
    var finished = false;

    Future.delayed(_exportProgressDelay, () {
      if (finished) return;
      messenger.showSnackBar(
        SnackBar(
          // Long enough to outlast any real export; dismissed explicitly
          // when the build finishes.
          duration: const Duration(minutes: 10),
          content: Row(
            children: [
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text('Exporting $shots shot${shots == 1 ? '' : 's'}…'),
              ),
            ],
          ),
        ),
      );
    });

    try {
      final bytes = await buildShotExport(request);
      finished = true;
      messenger.hideCurrentSnackBar();
      if (!context.mounted) return;
      await deliver(context, bytes);
    } catch (error) {
      finished = true;
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(content: Text('Export failed: $error')),
      );
    }
  }

  /// Saves the shot list straight to a user-chosen location on disk, skipping
  /// the share menu entirely.
  ///
  /// This is the keyboard shortcut's path only -- the Download toolbar button
  /// is gone, and "Save to disk" now lives in the share menu next to the other
  /// destinations. Kept separate because the shortcut's whole point is to save
  /// without opening any menu, and because choosing the destination *before*
  /// the build lets a large export run while the user carries on.
  Future<void> _downloadShotsPdf(BuildContext context) async {
    final project = ref.read(projectProvider(widget.projectId));
    final shotsGrouped = ref.read(shotsBySceneProvider(widget.projectId));

    if (shotsGrouped.isEmpty) {
      showInfoSnackBar(context, 'No shots to download yet');
      return;
    }

    final projectName = project?.name ?? 'Project';
    final isGallery = _shotView == ShotView.gallery;
    final options = _optionLookups();
    final panelsByShotId = ref.read(panelsByShotIdProvider(widget.projectId));

    if (!isGallery) {
      final confirmed = await _pickPdfExportColumns(context);
      if (!confirmed || !context.mounted) return;
    }
    final request = ShotExportRequest.prepare(
      format:
          isGallery ? ShotExportFormat.galleryPdf : ShotExportFormat.tablePdf,
      projectName: projectName,
      shotsByScene: shotsGrouped,
      options: options,
      columns: _selectedPdfColumns.toOrderedList(),
      includeImage: _includePdfImage,
      linkedImagePathFor: (shot) =>
          _linkedPanelFor(shot, panelsByShotId)?.imagePath,
    );
    final filename = PdfExportService.safeFilename(
        projectName, isGallery ? 'shot-gallery' : 'shot-list');
    const extension = 'pdf';

    if (!context.mounted) return;

    // Desktop's save dialog just returns the chosen path, so the file can be
    // written after the background build finishes. Mobile/web have no such
    // path to write to -- there, FilePicker needs the finished bytes to hand
    // to the platform, so the build has to come first.
    final canPickFirst =
        !kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux);

    if (!canPickFirst) {
      await _runExport(
        context,
        request: request,
        deliver: (context, bytes) async {
          final savedPath = await FilePicker.saveFile(
            dialogTitle: 'Save shot list',
            fileName: filename,
            type: FileType.custom,
            allowedExtensions: [extension],
            bytes: bytes,
          );
          if (!context.mounted || savedPath == null) return;
          _showSavedSnackBar(context, savedPath);
        },
      );
      return;
    }

    final savedPath = await FilePicker.saveFile(
      dialogTitle: 'Save shot list',
      fileName: filename,
      type: FileType.custom,
      allowedExtensions: [extension],
    );
    if (!context.mounted || savedPath == null) return;

    await _runExport(
      context,
      request: request,
      deliver: (context, bytes) async {
        await File(savedPath).writeAsBytes(bytes, flush: true);
        if (!context.mounted) return;
        _showSavedSnackBar(context, savedPath);
      },
    );
  }

  void _showSavedSnackBar(BuildContext context, String savedPath) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Saved to $savedPath'),
        action: SnackBarAction(
          label: 'Open folder',
          onPressed: () => _openContainingFolder(savedPath),
        ),
      ),
    );
  }

  /// Reveals the downloaded file in the OS file explorer (Explorer/Finder/
  /// the default file manager), selecting it if the platform supports that.
  Future<void> _openContainingFolder(String filePath) async {
    try {
      if (Platform.isWindows) {
        await Process.run('explorer.exe', ['/select,$filePath']);
      } else if (Platform.isMacOS) {
        await Process.run('open', ['-R', filePath]);
      } else if (Platform.isLinux) {
        await Process.run('xdg-open', [p.dirname(filePath)]);
      }
    } catch (_) {
      // Best-effort: if the file manager can't be launched, the user still
      // has the saved path from the snackbar message.
    }
  }

  /// Lets the user choose which fields go into a CSV/Excel export or
  /// download, pre-checked with whatever was chosen last. Returns the chosen
  /// columns (in their fixed [ShotExportColumn] order), or null if the user
  /// cancelled.
  Future<List<ShotExportColumn>?> _pickExportColumns(
      BuildContext context) async {
    var selected = {..._selectedExportColumns};
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              title: const Text('Choose columns to export'),
              content: SizedBox(
                width: 320,
                height: MediaQuery.of(context).size.height * 0.6,
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final column in ShotExportColumn.values)
                      CheckboxListTile(
                        dense: true,
                        controlAffinity: ListTileControlAffinity.leading,
                        title: Text(column.label),
                        value: selected.contains(column),
                        onChanged: (checked) => setDialogState(() {
                          if (checked ?? false) {
                            selected.add(column);
                          } else {
                            selected.remove(column);
                          }
                        }),
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: selected.isEmpty
                      ? null
                      : () => Navigator.pop(dialogContext, true),
                  child: const Text('Continue'),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed != true) return null;
    _selectedExportColumns = selected;
    return ShotExportColumn.values.where(selected.contains).toList();
  }

  /// Lets the user choose which fields (and whether to include the IMAGE
  /// column) go into a PDF table export or download, pre-checked with
  /// whatever was chosen last. Updates [_selectedPdfColumns] and
  /// [_includePdfImage] directly; returns whether the user confirmed rather
  /// than cancelled.
  Future<bool> _pickPdfExportColumns(BuildContext context) async {
    var selected = {..._selectedPdfColumns};
    var includeImage = _includePdfImage;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              title: const Text('Choose columns to export'),
              content: SizedBox(
                width: 320,
                height: MediaQuery.of(context).size.height * 0.6,
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    CheckboxListTile(
                      dense: true,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: const Text('Image'),
                      value: includeImage,
                      onChanged: (checked) => setDialogState(
                          () => includeImage = checked ?? false),
                    ),
                    for (final column in ShotExportColumn.values)
                      CheckboxListTile(
                        dense: true,
                        controlAffinity: ListTileControlAffinity.leading,
                        title: Text(column.label),
                        value: selected.contains(column),
                        onChanged: (checked) => setDialogState(() {
                          if (checked ?? false) {
                            selected.add(column);
                          } else {
                            selected.remove(column);
                          }
                        }),
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: (selected.isEmpty && !includeImage)
                      ? null
                      : () => Navigator.pop(dialogContext, true),
                  child: const Text('Continue'),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed != true) return false;
    _selectedPdfColumns = selected;
    _includePdfImage = includeImage;
    return true;
  }

  /// Human-readable header for an on-screen group, depending on the current
  /// [GroupBy] selection.
  String _groupHeaderLabel(GroupBy groupBy, String groupKey) {
    switch (groupBy) {
      case GroupBy.none:
        return groupKey;
      case GroupBy.location:
        return 'Location: $groupKey';
      case GroupBy.cast:
        return 'Cast: $groupKey';
    }
  }

  /// The scrolling table body: one [CustomScrollView] for the whole list,
  /// where each group contributes a header sliver plus a [SliverList] of its
  /// rows.
  ///
  /// The rows have to be slivers for the list to virtualize. The previous
  /// shape -- a ListView of group Cards, each wrapping a `shrinkWrap: true`
  /// ListView -- could not: shrinkWrap measures itself by building every
  /// child, so a 2,069-shot project built all 2,069 rows before it could
  /// paint the first one, and again on every scroll frame. Sibling slivers
  /// build only what the viewport shows.
  ///
  /// The horizontal scroll wrapper also moved out here, from per-group to
  /// once for the whole table. Beyond matching what a spreadsheet does (all
  /// groups scroll together), it's what [_tableHScrollController] already
  /// assumed: one ScrollController cannot drive more than one attached
  /// scroll view, so a second group would have thrown.
  Widget _buildTableBody(
    BuildContext context,
    Map<String, List<Shot>> groupedShots,
    List<ShotColumn> visibleColumns,
    ShotColumnSettings columnSettings,
    Map<String, List<StoryboardPanel>> panelsByShotId,
    Map<String, int> serialNumbers,
    GroupBy groupBy,
  ) {
    final isDesktop =
        MediaQuery.of(context).size.width >= _kTableLayoutBreakpoint;

    return LayoutBuilder(
      builder: (context, constraints) {
        final customColumnCount = _visibleCustomCategories().length;
        final tableWidth =
            _tableContentWidth(visibleColumns, customColumnCount, columnSettings);
        // Once the visible columns no longer fit the available width, stop
        // stretching flexible columns to fill space and give the table a
        // horizontal scrollbar instead. Also kick in as soon as the user has
        // dragged any column's width -- otherwise a resized flexible column
        // would just get stretched back to fill the row, undoing the drag.
        final useFixedWidths = isDesktop &&
            (tableWidth + _groupChromeWidth > constraints.maxWidth ||
                columnSettings.widths.isNotEmpty);

        final scrollView = CustomScrollView(
          slivers: [
            // Inline editor for a shot added from the top-level FAB.
            if (_addGroupKey == _kNewGroupKey)
              SliverToBoxAdapter(
                child: _buildAddEditor(context, sceneNumber: '1'),
              ),
            for (final entry in groupedShots.entries)
              ..._buildGroupSlivers(
                context,
                entry.key,
                entry.value,
                isDesktop,
                visibleColumns,
                columnSettings,
                panelsByShotId,
                serialNumbers,
                groupBy,
                useFixedWidths: useFixedWidths,
              ),
          ],
        );

        if (!useFixedWidths) return scrollView;
        // No pointer-signal handler here on purpose. This used to wrap the
        // table in a Listener that turned a vertical wheel delta into
        // horizontal scroll, back when the table sat inside the page's
        // vertical ListView and had no vertical scroller of its own. The
        // table *is* the vertical scroller now, so doing that swallows every
        // trackpad and wheel scroll and the list won't move. Genuine
        // horizontal deltas (two-finger sideways, Shift+wheel) reach the
        // SingleChildScrollView on their own.
        return Scrollbar(
          controller: _tableHScrollController,
          thumbVisibility: true,
          trackVisibility: true,
          child: SingleChildScrollView(
            controller: _tableHScrollController,
            scrollDirection: Axis.horizontal,
            // Bottom padding keeps the scrollbar's track (an overlay, not
            // reserved layout space) from painting on top of the last row /
            // "Add shot" link.
            child: Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: SizedBox(
                width: tableWidth + _groupChromeWidth,
                child: scrollView,
              ),
            ),
          ),
        );
      },
    );
  }

  /// Slivers for one collapsible group of shots (all shots, or a
  /// location/cast bucket depending on the current [GroupBy] selection):
  /// its header, the column headers, its rows, and its "add shot" footer.
  ///
  /// Returned as separate slivers rather than one widget so the rows can be
  /// a [SliverList] -- see [_buildTableBody].
  List<Widget> _buildGroupSlivers(
    BuildContext context,
    String groupKey,
    List<Shot> shots,
    bool isDesktop,
    List<ShotColumn> visibleColumns,
    ShotColumnSettings columnSettings,
    Map<String, List<StoryboardPanel>> panelsByShotId,
    Map<String, int> serialNumbers,
    GroupBy groupBy, {
    required bool useFixedWidths,
  }) {
    final headerLabel = _groupHeaderLabel(groupBy, groupKey);
    final expanded = !_collapsedGroups.contains(groupKey);

    Widget rowFor(int index) {
      final shot = shots[index];
      if (!isDesktop) {
        // Edit in place on mobile too (stacked form).
        if (_editingIds.contains(shot.id) || _detailEditIds.contains(shot.id)) {
          return _buildEditEditor(context, shot);
        }
        return _buildShotTile(context, shot, panelsByShotId);
      }
      // Full stacked form for the non-grid columns.
      if (_detailEditIds.contains(shot.id)) {
        return _buildEditEditor(context, shot);
      }
      // Spreadsheet-style in-grid editing: only this row turns editable, the
      // rows above/below stay visible & aligned.
      if (_editingIds.contains(shot.id)) {
        return _buildRowEditor(context, shot, visibleColumns, columnSettings,
            serialNumbers[shot.id],
            useFixedWidths: useFixedWidths);
      }
      return _buildShotRow(context, shot, visibleColumns, columnSettings,
          panelsByShotId, serialNumbers[shot.id],
          useFixedWidths: useFixedWidths);
    }

    // Rows live in sibling slivers rather than this tile's children, so it
    // only draws the group header and the expand chevron.
    final header = ExpansionTile(
      key: ValueKey('shot-group-$groupKey'),
      initiallyExpanded: expanded,
      onExpansionChanged: (open) => setState(() {
        if (open) {
          _collapsedGroups.remove(groupKey);
        } else {
          _collapsedGroups.add(groupKey);
        }
      }),
      title: Row(
        children: [
          Flexible(
            child: Text(
              headerLabel,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.normal,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.blue.withOpacity(0.1),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              '${shots.length} shot${shots.length != 1 ? 's' : ''}',
              style: const TextStyle(
                fontSize: 12,
                color: Colors.blue,
              ),
            ),
          ),
        ],
      ),
      children: const [],
    );

    const contentPadding =
        EdgeInsets.symmetric(horizontal: _groupContentPadH);

    // Desktop only: each piece carries its own slice of the card, so no one
    // decoration ever spans the group. See [_cardSlice].
    Widget slice(Widget child, {bool top = false, bool bottom = false}) =>
        isDesktop
            ? _cardSlice(context, child, top: top, bottom: bottom)
            : child;

    final slivers = <Widget>[
      // Collapsed, the header is the whole card, so it closes off the bottom.
      SliverToBoxAdapter(
        child: slice(header, top: true, bottom: !expanded),
      ),
      if (expanded && isDesktop)
        SliverToBoxAdapter(
          child: slice(
            Padding(
              padding: contentPadding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildTableHeader(context, visibleColumns, columnSettings,
                      useFixedWidths: useFixedWidths),
                  Divider(
                    thickness: 1.5,
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withOpacity(0.3),
                  ),
                ],
              ),
            ),
          ),
        ),
      if (expanded)
        isDesktop
            ? SliverList.separated(
                itemCount: shots.length,
                separatorBuilder: (context, index) => slice(
                  const Padding(
                    padding: contentPadding,
                    child: Divider(height: 1, thickness: 0.5),
                  ),
                ),
                itemBuilder: (context, index) => slice(
                  Padding(padding: contentPadding, child: rowFor(index)),
                ),
              )
            : SliverList.builder(
                itemCount: shots.length,
                itemBuilder: (context, index) => rowFor(index),
              ),
      if (expanded)
        SliverToBoxAdapter(
          child: slice(
            Padding(
              padding: isDesktop
                  ? const EdgeInsets.fromLTRB(
                      _groupContentPadH, 0, _groupContentPadH, 12)
                  : EdgeInsets.zero,
              child: _buildGroupAddSection(context, groupKey, shots,
                  isDesktop: isDesktop,
                  visibleColumns: visibleColumns,
                  columnSettings: columnSettings,
                  useFixedWidths: useFixedWidths),
            ),
            bottom: true,
          ),
        ),
    ];

    if (!isDesktop) {
      return [SliverMainAxisGroup(slivers: slivers)];
    }

    return [
      SliverPadding(
        padding: const EdgeInsets.symmetric(
            horizontal: _groupCardMarginH, vertical: 8),
        sliver: SliverMainAxisGroup(slivers: slivers),
      ),
    ];
  }

  /// One horizontal slice of a group's card background: the flat card colour,
  /// the side borders, and the rounded corners only where the card actually
  /// ends ([top] / [bottom]).
  ///
  /// The group used to be a `Card`, and after the sliver refactor a single
  /// `DecoratedSliver` wrapping the whole group. Both are wrong here:
  /// `RenderSliverDecoration` sizes its decoration with `getMaxPaintRect()`,
  /// which spans the sliver's entire *scroll* extent rather than the visible
  /// slice — so a 2,069-row group handed the rasteriser a rounded rect with a
  /// border ~121,000px tall on every single frame, work that grows with the
  /// project exactly like the row building this refactor removed. Slicing the
  /// card per row keeps every painted rect viewport-sized, and looks the
  /// same because the theme's card is flat (elevation 0, so no shadow that
  /// would seam between slices).
  Widget _cardSlice(
    BuildContext context,
    Widget child, {
    bool top = false,
    bool bottom = false,
  }) {
    final cardTheme = Theme.of(context).cardTheme;
    final shape = cardTheme.shape;
    final side = shape is RoundedRectangleBorder ? shape.side : BorderSide.none;
    final radius =
        shape is RoundedRectangleBorder && shape.borderRadius is BorderRadius
            ? shape.borderRadius as BorderRadius
            : BorderRadius.circular(9);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: cardTheme.color ?? Theme.of(context).cardColor,
        border: Border(
          left: side,
          right: side,
          top: top ? side : BorderSide.none,
          bottom: bottom ? side : BorderSide.none,
        ),
        borderRadius: BorderRadius.only(
          topLeft: top ? radius.topLeft : Radius.zero,
          topRight: top ? radius.topRight : Radius.zero,
          bottomLeft: bottom ? radius.bottomLeft : Radius.zero,
          bottomRight: bottom ? radius.bottomRight : Radius.zero,
        ),
      ),
      // ListTile (and so ExpansionTile) walks up for the nearest Material and
      // complains if it finds an opaque box first, because its ink would
      // splash behind that colour instead of on top of it. A transparent
      // Material inside the decoration is the framework's own prescribed fix:
      // splashes land on this, which paints over the card colour.
      child: Material(type: MaterialType.transparency, child: child),
    );
  }

  /// The inline "add shot" area shown at the bottom of each group: either the
  /// open editor (when this group is the add target) or a subtle add button.
  /// On desktop the open editor is a spreadsheet-style in-grid row so it lines
  /// up under the column headers.
  Widget _buildGroupAddSection(
    BuildContext context,
    String groupKey,
    List<Shot> shots, {
    required bool isDesktop,
    required List<ShotColumn> visibleColumns,
    ShotColumnSettings? columnSettings,
    bool useFixedWidths = false,
  }) {
    if (_addGroupKey == groupKey) {
      return isDesktop
          ? _buildRowAddEditor(
              context, visibleColumns, columnSettings ?? ShotColumnSettings.defaults(),
              useFixedWidths: useFixedWidths)
          : _buildAddEditor(context, sceneNumber: '1');
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: () => _startAddToGroup(groupKey, shots),
        icon: const Icon(Icons.add, size: 12),
        label: const Text('Add shot'),
      ),
    );
  }

  /// Table/Gallery segmented toggle, mirroring the design handoff's view
  /// tabs above the Shots table.
  Widget _buildViewToggle(BuildContext context) {
    Widget segment(ShotView view, IconData icon, String label) {
      final selected = _shotView == view;
      return InkWell(
        onTap: () => setState(() => _shotView = view),
        borderRadius: BorderRadius.circular(6),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: selected
                ? Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.6)
                : null,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon,
                  size: 12,
                  color: selected
                      ? Theme.of(context).colorScheme.primary
                      : context.notion.muted),
              const SizedBox(width: 5),
              Text(label,
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: selected ? FontWeight.normal : FontWeight.w500)),
            ],
          ),
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        segment(ShotView.table, Icons.table_rows_outlined, 'Table'),
        segment(ShotView.gallery, Icons.grid_view_outlined, 'Gallery'),
      ],
    );
  }

  /// Gallery body: flattens the current grouping into a single card grid.
  /// Tapping a card switches to Table view with that shot's row already open
  /// for editing, since the gallery itself is read-only.
  Widget _buildGalleryBody(
      BuildContext context,
      Map<String, List<Shot>> groupedShots,
      Map<String, List<StoryboardPanel>> panelsByShotId) {
    final shots = groupedShots.values.expand((list) => list).toList();
    if (shots.isEmpty) return _buildEmptyState(context);
    return ShotGalleryView(
      shots: shots,
      linkedImagePathFor: (shot) => _linkedPanelFor(shot, panelsByShotId)?.imagePath,
      onTap: (shot) {
        if (widget.onShotTap != null) {
          widget.onShotTap!(shot);
          return;
        }
        setState(() {
          _shotView = ShotView.table;
          _editingIds.add(shot.id);
        });
      },
    );
  }

  /// Compact "Total shots / Completed" summary bar shown under the search
  /// field so users can see progress at a glance.
  Widget _buildStatsBar(BuildContext context, ShotCounts counts) {
    Widget stat(String label, int value, Color color) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          // Flexible, so a run that is still too wide for the Wrap's line
          // ellipsizes instead of overflowing it.
          Flexible(
            child: Text(
              '$label: $value',
              overflow: TextOverflow.ellipsis,
              style:
                  const TextStyle(fontSize: 12, fontWeight: FontWeight.normal),
            ),
          ),
        ],
      );
    }

    // Wrap (not Row) so "Completed" drops to its own line on narrow widths
    // instead of overflowing the bar.
    return Wrap(
      spacing: 16,
      runSpacing: 4,
      children: [
        stat('Total shots', counts.total, Colors.blue),
        stat('Completed', counts.completed, Colors.green),
      ],
    );
  }

  /// Spreadsheet-style in-grid editor for an existing shot (desktop).
  Widget _buildRowEditor(
    BuildContext context,
    Shot shot,
    List<ShotColumn> visibleColumns,
    ShotColumnSettings columnSettings,
    int? serialNumber, {
    bool useFixedWidths = false,
  }) {
    return InlineShotRowEditor(
      key: _rowEditorKey(shot.id),
      projectId: widget.projectId,
      shot: shot,
      serialNumber: serialNumber,
      columns: visibleColumns,
      columnWidths: columnSettings.widths,
      useFixedWidths: useFixedWidths,
      onCancel: () => _stopEditing(shot.id),
      onSaved: (saved) {
        _stopEditing(shot.id);
        _showMessage(context, 'Shot updated');
      },
    );
  }

  /// Spreadsheet-style in-grid "new row" editor for a group (desktop).
  Widget _buildRowAddEditor(
    BuildContext context,
    List<ShotColumn> visibleColumns,
    ShotColumnSettings columnSettings, {
    bool useFixedWidths = false,
  }) {
    return InlineShotRowEditor(
      key: _rowEditorKey('row-add-$_addGroupKey-$_addShotNumber'),
      projectId: widget.projectId,
      initialShotNumber: _addShotNumber,
      columns: visibleColumns,
      columnWidths: columnSettings.widths,
      useFixedWidths: useFixedWidths,
      onCancel: _closeAddEditor,
      onSaved: (saved) {
        _closeAddEditor();
        _showMessage(context, 'Shot added');
      },
    );
  }

  /// Full stacked-form editor for an existing shot (extra columns / mobile).
  Widget _buildEditEditor(BuildContext context, Shot shot) {
    return InlineShotEditor(
      key: _formEditorKey(shot.id),
      projectId: widget.projectId,
      shot: shot,
      onCancel: () => _stopEditing(shot.id),
      onSaved: (saved) {
        _stopEditing(shot.id);
        _showMessage(context, 'Shot updated');
      },
    );
  }

  /// Build individual shot tile
  Widget _buildShotTile(
    BuildContext context,
    Shot shot,
    Map<String, List<StoryboardPanel>> panelsByShotId,
  ) {
    final linkedPanel = _linkedPanelFor(shot, panelsByShotId);
    return ShotListTile(
      projectId: widget.projectId,
      shot: shot,
      onTap: () => widget.onShotTap != null
          ? widget.onShotTap!(shot)
          : _startEditing(shot),
      onAction: (action) => _handleShotAction(context, shot, action),
      displayImagePath: linkedPanel?.imagePath ?? shot.referenceImageUrl,
      onImageTap: () => _promptShotImageSource(context, shot, linkedPanel),
    );
  }

  /// The first storyboard panel linked to [shot], if any.
  StoryboardPanel? _linkedPanelFor(
    Shot shot,
    Map<String, List<StoryboardPanel>> panelsByShotId,
  ) {
    final panels = panelsByShotId[shot.id];
    return (panels == null || panels.isEmpty) ? null : panels.first;
  }

  /// Tapping a shot's image asks whether to attach a local file or create a
  /// linked panel in the Storyboard instead.
  Future<void> _promptShotImageSource(
    BuildContext context,
    Shot shot,
    StoryboardPanel? linkedPanel,
  ) async {
    final choice = await showDialog<_ImageSourceChoice>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Shot image'),
        children: [
          if (linkedPanel != null)
            SimpleDialogOption(
              onPressed: () =>
                  Navigator.pop(context, _ImageSourceChoice.viewStoryboard),
              child: const Row(
                children: [
                  Icon(Icons.dashboard_customize_outlined),
                  SizedBox(width: 12),
                  Text('View linked storyboard panel'),
                ],
              ),
            ),
          SimpleDialogOption(
            onPressed: () =>
                Navigator.pop(context, _ImageSourceChoice.localFile),
            child: const Row(
              children: [
                Icon(Icons.folder_open_outlined),
                SizedBox(width: 12),
                Text('Add image from computer'),
              ],
            ),
          ),
          SimpleDialogOption(
            onPressed: () =>
                Navigator.pop(context, _ImageSourceChoice.suggestions),
            child: const Row(
              children: [
                Icon(Icons.lightbulb_outline),
                SizedBox(width: 12),
                Text('Ideas from famous films'),
              ],
            ),
          ),
          SimpleDialogOption(
            onPressed: () =>
                Navigator.pop(context, _ImageSourceChoice.storyboard),
            child: Row(
              children: [
                const Icon(Icons.brush_outlined),
                const SizedBox(width: 12),
                Text(linkedPanel != null
                    ? 'Create another storyboard panel'
                    : 'Create in Storyboard'),
              ],
            ),
          ),
        ],
      ),
    );

    if (!mounted || choice == null) return;

    switch (choice) {
      case _ImageSourceChoice.viewStoryboard:
        widget.onNavigateToStoryboard?.call(shot.sceneNumber);
        break;
      case _ImageSourceChoice.localFile:
        await _pickLocalImageForShot(shot);
        break;
      case _ImageSourceChoice.suggestions:
        await _pickSuggestedImageForShot(shot);
        break;
      case _ImageSourceChoice.storyboard:
        final saved = await showPanelEditorSheet(
          context,
          projectId: widget.projectId,
          initialScene: shot.sceneNumber,
          initialShotId: shot.id,
        );
        if (saved == true && mounted) {
          widget.onNavigateToStoryboard?.call(shot.sceneNumber);
        }
        break;
    }
  }

  /// Imports images into the project's reference library, asking which
  /// shot-type category they belong to (Two Shot, Close-Up, ...).
  Future<void> _importReferenceImages(BuildContext context) async {
    final imported = await showShotImageLibraryImportDialog(
      context,
      projectId: widget.projectId,
      storage: ref.read(imageStorageProvider),
    );
    if (imported != null && imported > 0 && mounted) {
      _showMessage(
          context, 'Imported $imported image(s) into reference suggestions');
    }
  }

  /// Lets the user pick a famous-film reference still matching the shot's
  /// type and attaches the downloaded copy as its reference image.
  Future<void> _pickSuggestedImageForShot(Shot shot) async {
    final relativePath = await showShotImageSuggestionPicker(
      context,
      ref,
      projectId: widget.projectId,
      shotTypeKey: shot.shotType,
    );
    if (relativePath == null || !mounted) return;
    await ref
        .read(shotListRepositoryProvider)
        .updateShot(shot.copyWith(referenceImageUrl: relativePath));
  }

  /// Picks an image file from the local computer and attaches it directly to
  /// [shot] as its reference image.
  Future<void> _pickLocalImageForShot(Shot shot) async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 2048,
      maxHeight: 2048,
    );
    if (picked == null || !mounted) return;
    final relativePath =
        await ref.read(imageStorageProvider).importPicked(picked, widget.projectId);
    await ref
        .read(shotListRepositoryProvider)
        .updateShot(shot.copyWith(referenceImageUrl: relativePath));
  }

  /// Handle shot tile actions (edit, duplicate, delete)
  Future<void> _handleShotAction(
    BuildContext context,
    Shot shot,
    ShotAction action,
  ) async {
    switch (action) {
      case ShotAction.edit:
        _startEditing(shot);
        break;

      case ShotAction.editDetails:
        _startDetailEditing(shot);
        break;

      case ShotAction.duplicate:
        try {
          await ref.read(shotListRepositoryProvider).duplicateShot(shot);
          if (context.mounted) {
            _showMessage(context, 'Duplicated: ${shot.displayName}');
          }
        } catch (error) {
          if (context.mounted) {
            showErrorSnackBar(context, 'Failed to duplicate shot: $error');
          }
        }
        break;

      case ShotAction.delete:
        _showDeleteDialog(context, shot);
        break;
    }
  }

  /// Show delete confirmation dialog
  void _showDeleteDialog(BuildContext context, Shot shot) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Shot?'),
        content: Text('Delete ${shot.displayName}? This cannot be undone.'),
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
                    .read(shotListRepositoryProvider)
                    .deleteShot(widget.projectId, shot.id);
                if (context.mounted) {
                  _showMessage(context, 'Deleted: ${shot.displayName}');
                }
              } catch (error) {
                if (context.mounted) {
                  showErrorSnackBar(context, 'Failed to delete shot: $error');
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

  /// Show temporary message
  void _showMessage(BuildContext context, String message) {
    showTopRightNotification(context, message);
  }

  /// Build empty state
  Widget _buildEmptyState(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.movie_creation_outlined,
            size: 12,
            color: Colors.grey.withOpacity(0.5),
          ),
          const SizedBox(height: 16),
          const Text(
            'No shots yet',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.normal,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Add your first shot to get started',
            style: TextStyle(color: Colors.grey),
          ),
        ],
      ),
    );
  }

  void _showProjectSettingsDialog(BuildContext context, WidgetRef ref) {
    final project = ref.read(projectProvider(widget.projectId));
    if (project == null) return;

    final nameController = TextEditingController(text: project.name);
    final descriptionController = TextEditingController(text: project.description);
    final formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Project Settings'),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: nameController,
                  decoration: const InputDecoration(
                    labelText: 'Project Name',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Project name cannot be empty';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: descriptionController,
                  decoration: const InputDecoration(
                    labelText: 'Description',
                    border: OutlineInputBorder(),
                  ),
                  maxLines: 3,
                ),
              ],
            ),
          ),
          actions: [
            Row(
              children: [
                TextButton(
                  onPressed: () {
                    _showDeleteProjectConfirmDialog(
                        context, dialogContext, ref);
                  },
                  style: TextButton.styleFrom(foregroundColor: Colors.red),
                  child: const Text('Delete Project'),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () async {
                    if (formKey.currentState!.validate()) {
                      final updatedProject = project.copyWith(
                        name: nameController.text.trim(),
                        description: descriptionController.text.trim(),
                      );
                      await ref
                          .read(shotListRepositoryProvider)
                          .updateProject(updatedProject);
                      if (dialogContext.mounted) {
                        Navigator.pop(dialogContext);
                      }
                      if (context.mounted) {
                        _showMessage(context, 'Project settings updated');
                      }
                    }
                  },
                  child: const Text('Save'),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  void _showDeleteProjectConfirmDialog(
    BuildContext context,
    BuildContext settingsDialogContext,
    WidgetRef ref,
  ) {
    showDialog(
      context: context,
      builder: (confirmContext) {
        return AlertDialog(
          title: const Text('Delete Project?'),
          content: const Text(
            'Are you sure you want to delete this project and all its associated shots? This action is permanent and cannot be undone.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(confirmContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                Navigator.pop(confirmContext);
                Navigator.pop(settingsDialogContext);

                await ref
                    .read(shotListRepositoryProvider)
                    .deleteProject(widget.projectId);

                if (context.mounted) {
                  Navigator.popUntil(context, (route) => route.isFirst);
                  _showMessage(context, 'Project deleted');
                }
              },
              style: FilledButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
              ),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );
  }

  Widget _buildTableHeader(
    BuildContext context,
    List<ShotColumn> columns,
    ShotColumnSettings columnSettings, {
    bool useFixedWidths = false,
  }) {
    const headerStyle = TextStyle(
      fontWeight: FontWeight.normal,
      fontSize: 12,
      color: Colors.grey,
    );
    final customColumns = _visibleCustomCategories();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
      child: Row(
        children: [
          for (final column in columns)
            shotColumnCell(
              column,
              _resizableHeaderLabel(context, column, headerStyle),
              useFixedWidths: useFixedWidths,
              width: columnSettings.widths[column],
            ),
          for (final category in customColumns)
            shotCustomColumnCell(
              Text(category.name.toUpperCase(), style: headerStyle),
              useFixedWidths: useFixedWidths,
            ),
          const SizedBox(width: 40), // spacer for actions
        ],
      ),
    );
  }

  /// Header label for [column] with a draggable divider on its trailing edge
  /// so the user can resize the column. The new width is saved to
  /// [shotColumnSettingsProvider] on every drag update, so there's no
  /// separate "save" step -- the resize is auto-saved as it happens.
  Widget _resizableHeaderLabel(
      BuildContext context, ShotColumn column, TextStyle headerStyle) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Text(
            column.label,
            style: headerStyle,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        Positioned(
          right: -4,
          top: -6,
          bottom: -6,
          child: MouseRegion(
            cursor: SystemMouseCursors.resizeLeftRight,
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onHorizontalDragUpdate: (details) {
                final settings = ref.read(shotColumnSettingsProvider);
                final current = settings.widthOf(column);
                ref
                    .read(shotColumnSettingsProvider.notifier)
                    .setColumnWidth(column, current + details.delta.dx);
              },
              child: const SizedBox(width: 12),
            ),
          ),
        ),
      ],
    );
  }

  /// User-defined categories currently toggled on in the Columns tab, in
  /// their own display order. Rendered as extra columns after the fixed
  /// [ShotColumn] set.
  List<TagCategory> _visibleCustomCategories() {
    final all = ref.watch(customTagCategoriesProvider(widget.projectId));
    final visibleIds =
        ref.watch(shotColumnSettingsProvider).visibleCustomCategoryIds;
    return all.where((category) => visibleIds.contains(category.id)).toList();
  }

  /// Total pixel width of the desktop table row (fixed + minimum flexible
  /// column widths, custom columns, and the trailing actions cell). Used to
  /// decide whether the table needs to switch to fixed-width, horizontally
  /// scrollable columns.
  ///
  /// Must include [_rowHorizontalPadding] -- the header/row/row-editor all
  /// wrap their Row in `Padding(horizontal: 8)`, which eats into the space
  /// the Row itself has to lay out its fixed-width cells in. Leaving it out
  /// under-sizes the scrolling SizedBox and the Row overflows by exactly
  /// that padding.
  static const double _rowHorizontalPadding = 16.0;

  double _tableContentWidth(List<ShotColumn> columns, int customColumnCount,
      ShotColumnSettings columnSettings) {
    final columnsWidth = columns.fold<double>(
        0, (sum, column) => sum + columnSettings.widthOf(column));
    const actionsWidth = 40.0;
    return columnsWidth +
        (customColumnCount * kCustomColumnWidth) +
        actionsWidth +
        _rowHorizontalPadding;
  }

  Widget _buildShotRow(
    BuildContext context,
    Shot shot,
    List<ShotColumn> columns,
    ShotColumnSettings columnSettings,
    Map<String, List<StoryboardPanel>> panelsByShotId,
    int? serialNumber, {
    bool useFixedWidths = false,
  }) {
    final statusOptions = ref.watch(statusOptionsProvider(widget.projectId));
    final shotSizeOptions = ref.watch(shotSizeOptionsProvider(widget.projectId));
    final shotTypeOptions = ref.watch(shotTypeOptionsProvider(widget.projectId));
    final movementOptions = ref.watch(movementOptionsProvider(widget.projectId));
    final statusColor = Color(statusOptions.colorFor(shot.status));
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final onSurfaceMuted = onSurface.withOpacity(0.7);
    const cellStyle = TextStyle(fontSize: 12);
    final linkedPanel = _linkedPanelFor(shot, panelsByShotId);

    Widget cellFor(ShotColumn column) {
      switch (column) {
        case ShotColumn.serial:
          return Text(
            serialNumber != null ? '$serialNumber' : '',
            style: cellStyle.copyWith(color: onSurfaceMuted),
          );
        case ShotColumn.priority:
          return Text(
            shot.priority != null ? '${shot.priority}' : '',
            style: cellStyle.copyWith(color: onSurfaceMuted),
          );
        case ShotColumn.scene:
          return Text(
            shot.sceneNumber,
            style: const TextStyle(fontWeight: FontWeight.normal, fontSize: 12),
          );
        case ShotColumn.status:
          return Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: statusColor,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                statusOptions.labelFor(shot.status),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.normal,
                  color: Colors.white,
                ),
              ),
            ),
          );
        case ShotColumn.image:
          final displayImagePath =
              linkedPanel?.imagePath ?? shot.referenceImageUrl;
          final image = ShotReferenceImage(
            storedPath: displayImagePath,
            width: 84,
            height: 48,
          );
          return Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Tooltip(
              message: linkedPanel != null
                  ? 'Linked storyboard panel — tap for options'
                  : 'Tap to add an image',
              child: InkWell(
                borderRadius: BorderRadius.circular(4),
                onTap: () =>
                    _promptShotImageSource(context, shot, linkedPanel),
                child: image,
              ),
            ),
          );
        case ShotColumn.shot:
          return Text(
            '${shot.shotNumber}',
            style: const TextStyle(fontWeight: FontWeight.normal, fontSize: 12),
          );
        case ShotColumn.description:
          return Text(
            shot.description,
            style: cellStyle.copyWith(color: onSurface),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          );
        case ShotColumn.camera:
          return Text(_getCameraLabel(shot),
              style: cellStyle.copyWith(color: onSurfaceMuted));
        case ShotColumn.shotSize:
          return _chipCell(
            context,
            _getShotSizeAbbreviation(shot.shotType, shotSizeOptions),
            context.notion.chip,
            onSurface,
          );
        case ShotColumn.shotType:
          return Text(_getShotTypeLabel(shot, shotTypeOptions),
              style: cellStyle.copyWith(color: onSurfaceMuted));
        case ShotColumn.movement:
          return Text(movementOptions.labelFor(shot.cameraMovement),
              style: cellStyle.copyWith(color: onSurfaceMuted));
        case ShotColumn.sceneSetting:
          final isDark = Theme.of(context).brightness == Brightness.dark;
          return _chipCell(
            context,
            '${shot.intExt.label} ${shot.dayNight.label}',
            isDark ? AppColors.intExtTintDark : AppColors.intExtTintLight,
            isDark ? AppColors.intExtColorDark : AppColors.intExtColorLight,
          );
        case ShotColumn.sound:
          return Text(shot.soundRequired ? 'Yes' : 'No',
              style: cellStyle.copyWith(color: onSurfaceMuted));
        case ShotColumn.cast:
          return Text(
            shot.castDisplay,
            style: cellStyle.copyWith(color: onSurfaceMuted),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          );
        case ShotColumn.gear:
          return Text(
            shot.gearDisplay,
            style: cellStyle.copyWith(color: onSurfaceMuted),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          );
        case ShotColumn.setupTime:
          return Text(formatShotSeconds(shot.setupTimeTotalSeconds),
              style: cellStyle.copyWith(color: onSurfaceMuted));
        case ShotColumn.shootTime:
          return Text(formatShotSeconds(shot.shootTimeTotalSeconds),
              style: cellStyle.copyWith(color: onSurfaceMuted));
        case ShotColumn.totalTime:
          return Text(formatShotSeconds(shot.totalTimeSeconds),
              style: cellStyle.copyWith(color: onSurfaceMuted));
      }
    }

    final customColumns = _visibleCustomCategories();

    return InkWell(
      onTap: () => widget.onShotTap != null
          ? widget.onShotTap!(shot)
          : _startEditing(shot),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
        child: Row(
          children: [
            for (final column in columns)
              shotColumnCell(column, cellFor(column),
                  useFixedWidths: useFixedWidths,
                  width: columnSettings.widths[column]),
            for (final category in customColumns)
              shotCustomColumnCell(
                Text(
                  shot.customDisplayFor(category.id),
                  style: cellStyle.copyWith(color: onSurfaceMuted),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                useFixedWidths: useFixedWidths,
              ),

            // ACTIONS
            SizedBox(
              width: 40,
              child: PopupMenuButton<ShotAction>(
                onSelected: (action) => _handleShotAction(context, shot, action),
                itemBuilder: (BuildContext context) => [
                  const PopupMenuItem(
                    value: ShotAction.edit,
                    child: Text('Edit row'),
                  ),
                  const PopupMenuItem(
                    value: ShotAction.editDetails,
                    child: Text('More fields…'),
                  ),
                  const PopupMenuItem(
                    value: ShotAction.duplicate,
                    child: Text('Duplicate'),
                  ),
                  const PopupMenuDivider(),
                  const PopupMenuItem(
                    value: ShotAction.delete,
                    child: Text(
                      'Delete',
                      style: TextStyle(color: Colors.red),
                    ),
                  ),
                ],
                icon: const Icon(Icons.more_vert, size: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Small rounded pill used for the Shot size / Int-Ext table cells,
  /// matching the design handoff's chip styling.
  Widget _chipCell(BuildContext context, String label, Color bg, Color fg) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(4)),
        child: Text(
          label,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: fg),
        ),
      ),
    );
  }

  String _getCameraLabel(Shot shot) {
    for (final eq in shot.equipment) {
      final upper = eq.toUpperCase();
      if (upper.contains('CAM') || upper.contains('CAMERA')) {
        return eq;
      }
    }
    return 'CAM A';
  }

  /// Abbreviation for [key]'s Shot Size. Built-in values (matched by their
  /// original enum name) get their old fixed abbreviation; a user-added
  /// custom value falls back to its first letters.
  String _getShotSizeAbbreviation(String key, List<OptionValue> options) {
    switch (key) {
      case 'wideShot':
        return 'WS';
      case 'mediumShot':
        return 'MS';
      case 'closeUp':
        return 'CU';
      case 'extremeCloseUp':
        return 'ECU';
      case 'twoShot':
        return '2S';
      case 'overTheShoulder':
        return 'OTS';
      case 'pov':
        return 'POV';
      case 'establishing':
        return 'EST';
      case 'insert':
        return 'INS';
      case 'other':
        return 'OTH';
      default:
        final label = options.labelFor(key);
        return label.length <= 4 ? label.toUpperCase() : label.substring(0, 4).toUpperCase();
    }
  }

  String _getShotTypeLabel(Shot shot, List<OptionValue> shotTypeOptions) {
    final key = shot.shotType;
    if (key == 'twoShot') return '2-Shot';
    if (key == 'overTheShoulder') return 'OTS';
    if (key == 'pov') return 'POV';
    if (key == 'establishing') return 'Establishing';
    if (key == 'insert') return 'Insert';
    return shotTypeOptions.labelFor(shot.cameraAngle);
  }
}

enum _ImageSourceChoice { viewStoryboard, localFile, suggestions, storyboard }
