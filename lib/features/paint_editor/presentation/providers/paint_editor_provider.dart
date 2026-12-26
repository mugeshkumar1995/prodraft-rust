import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/composition_guide.dart';
import '../../data/models/drawable.dart';
import '../../data/paint_renderer.dart';

/// A corner resize handle on a selected placed image.
enum ImageHandle { topLeft, topRight, bottomLeft, bottomRight }

/// Immutable state of the paint editor.
class PaintEditorState {
  final ui.Image? baseImage;
  final ui.Size canvasSize;
  final List<LayerEntry> drawables;
  final Drawable? inProgress;
  final List<List<LayerEntry>> undoStack;
  final List<List<LayerEntry>> redoStack;
  final PaintTool activeTool;
  final ui.Color color;
  final double strokeWidth;
  final double fontSize;
  final ui.Rect? cropRect;
  final bool dirty;
  final StampKind stampKind;
  final double stampWidth;

  /// Whether the *next* placed stamp is mirrored. Armed on the toolbar so a
  /// run of left-facing figures can be placed without editing each one.
  final bool stampFlipX;
  final int tableRows;
  final int tableColumns;

  /// Framing overlay drawn on the live canvas only — never exported.
  final CompositionGuide compositionGuide;
  final double guideOpacity;

  /// Index of the currently selected drawable in [drawables], or null.
  /// Shared between the canvas (selection outline / resize handles) and the
  /// layers panel so the two stay in sync.
  final int? selectedIndex;

  const PaintEditorState({
    this.baseImage,
    required this.canvasSize,
    this.drawables = const [],
    this.inProgress,
    this.undoStack = const [],
    this.redoStack = const [],
    this.activeTool = PaintTool.brush,
    this.color = const ui.Color(0xFFF44336),
    this.strokeWidth = 4,
    this.fontSize = 32,
    this.cropRect,
    this.dirty = false,
    this.stampKind = StampKind.maleCharacter,
    this.stampWidth = 90,
    this.stampFlipX = false,
    this.tableRows = 3,
    this.tableColumns = 3,
    this.compositionGuide = CompositionGuide.none,
    this.guideOpacity = 0.6,
    this.selectedIndex,
  });

  bool get canUndo => undoStack.isNotEmpty;
  bool get canRedo => redoStack.isNotEmpty;

  /// The selected layer entry, or null when nothing valid is selected.
  LayerEntry? get selectedEntry {
    final index = selectedIndex;
    if (index == null || index < 0 || index >= drawables.length) {
      return null;
    }
    return drawables[index];
  }

  /// The selected drawable, or null when nothing valid is selected.
  Drawable? get selected => selectedEntry?.drawable;

  PaintEditorState copyWith({
    ui.Image? baseImage,
    ui.Size? canvasSize,
    List<LayerEntry>? drawables,
    Drawable? inProgress,
    bool clearInProgress = false,
    List<List<LayerEntry>>? undoStack,
    List<List<LayerEntry>>? redoStack,
    PaintTool? activeTool,
    ui.Color? color,
    double? strokeWidth,
    double? fontSize,
    ui.Rect? cropRect,
    bool clearCropRect = false,
    bool? dirty,
    StampKind? stampKind,
    double? stampWidth,
    bool? stampFlipX,
    int? tableRows,
    int? tableColumns,
    CompositionGuide? compositionGuide,
    double? guideOpacity,
    int? selectedIndex,
    bool clearSelectedIndex = false,
  }) {
    return PaintEditorState(
      baseImage: baseImage ?? this.baseImage,
      canvasSize: canvasSize ?? this.canvasSize,
      drawables: drawables ?? this.drawables,
      inProgress: clearInProgress ? null : (inProgress ?? this.inProgress),
      undoStack: undoStack ?? this.undoStack,
      redoStack: redoStack ?? this.redoStack,
      activeTool: activeTool ?? this.activeTool,
      color: color ?? this.color,
      strokeWidth: strokeWidth ?? this.strokeWidth,
      fontSize: fontSize ?? this.fontSize,
      cropRect: clearCropRect ? null : (cropRect ?? this.cropRect),
      dirty: dirty ?? this.dirty,
      stampKind: stampKind ?? this.stampKind,
      stampWidth: stampWidth ?? this.stampWidth,
      stampFlipX: stampFlipX ?? this.stampFlipX,
      tableRows: tableRows ?? this.tableRows,
      tableColumns: tableColumns ?? this.tableColumns,
      compositionGuide: compositionGuide ?? this.compositionGuide,
      guideOpacity: guideOpacity ?? this.guideOpacity,
      selectedIndex:
          clearSelectedIndex ? null : (selectedIndex ?? this.selectedIndex),
    );
  }
}

/// Controller for the paint editor: tool state machine, drawing gestures,
/// snapshot-based undo/redo, and crop application.
class PaintEditorNotifier extends StateNotifier<PaintEditorState> {
  PaintEditorNotifier({
    ui.Image? baseImage,
    required ui.Size canvasSize,
    List<LayerEntry> initialLayers = const [],
  }) : super(PaintEditorState(
          baseImage: baseImage,
          canvasSize: canvasSize,
          drawables: initialLayers,
        ));

  // --- tool settings ---------------------------------------------------

  void setTool(PaintTool tool) {
    state = state.copyWith(
      activeTool: tool,
      clearCropRect: tool != PaintTool.crop,
    );
  }

  void setColor(ui.Color color) => state = state.copyWith(color: color);

  void setStrokeWidth(double width) =>
      state = state.copyWith(strokeWidth: width);

  void setCompositionGuide(CompositionGuide guide) =>
      state = state.copyWith(compositionGuide: guide);

  void setGuideOpacity(double opacity) =>
      state = state.copyWith(guideOpacity: opacity.clamp(0.0, 1.0));

  // --- gesture flow ----------------------------------------------------

  /// Begins a drawable at [point] (image coordinates) for the active tool.
  void beginAt(ui.Offset point) {
    switch (state.activeTool) {
      case PaintTool.brush:
        state = state.copyWith(
          inProgress: BrushStroke(
            points: [point],
            color: state.color,
            strokeWidth: state.strokeWidth,
          ),
        );
      case PaintTool.eraser:
        state = state.copyWith(
          inProgress: EraseStroke(
            points: [point],
            strokeWidth: state.strokeWidth * 3,
          ),
        );
      case PaintTool.line:
      case PaintTool.arrow:
      case PaintTool.rectangle:
      case PaintTool.ellipse:
        state = state.copyWith(
          inProgress: ShapeDrawable(
            kind: _shapeKindFor(state.activeTool),
            start: point,
            end: point,
            color: state.color,
            strokeWidth: state.strokeWidth,
          ),
        );
      case PaintTool.table:
        state = state.copyWith(
          inProgress: TableDrawable(
            start: point,
            end: point,
            rows: state.tableRows,
            columns: state.tableColumns,
            color: state.color,
            strokeWidth: state.strokeWidth,
          ),
        );
      case PaintTool.crop:
        state = state.copyWith(
          cropRect: ui.Rect.fromPoints(point, point),
        );
      case PaintTool.sticker:
      case PaintTool.text:
      case PaintTool.image:
      case PaintTool.pan:
        break; // handled by the widget layer
    }
  }

  /// Extends the in-progress drawable to [point].
  void extendTo(ui.Offset point) {
    final current = state.inProgress;
    switch (current) {
      case BrushStroke():
        state = state.copyWith(
          inProgress: current.copyWith(points: [...current.points, point]),
        );
      case EraseStroke():
        state = state.copyWith(
          inProgress: current.copyWith(points: [...current.points, point]),
        );
      case ShapeDrawable():
        state = state.copyWith(inProgress: current.copyWith(end: point));
      case TableDrawable():
        state = state.copyWith(inProgress: current.copyWith(end: point));
      default:
        if (state.activeTool == PaintTool.crop && state.cropRect != null) {
          state = state.copyWith(
            cropRect: ui.Rect.fromPoints(state.cropRect!.topLeft, point),
          );
        }
    }
  }

  /// Commits the in-progress drawable.
  void end() {
    final current = state.inProgress;
    if (current == null) {
      return;
    }
    _commit([...state.drawables, LayerEntry(drawable: current)]);
  }

  // --- text labels -----------------------------------------------------

  /// Returns the index of the text label hit by [point], or null. Skips
  /// hidden/locked layers.
  int? textLabelIndexAt(ui.Offset point) {
    for (var i = state.drawables.length - 1; i >= 0; i--) {
      final entry = state.drawables[i];
      if (entry.hidden || entry.locked) {
        continue;
      }
      final drawable = entry.drawable;
      if (drawable is TextLabel && drawable.bounds.inflate(8).contains(point)) {
        return i;
      }
    }
    return null;
  }

  void addTextLabel(String text, ui.Offset position) {
    if (text.trim().isEmpty) {
      return;
    }
    _commit([
      ...state.drawables,
      LayerEntry(
        drawable: TextLabel(
          text: text,
          position: position,
          color: state.color,
          fontSize: state.fontSize,
        ),
      ),
    ]);
  }

  void updateTextLabel(int index, {String? text, ui.Color? color}) {
    final drawable = state.drawables[index].drawable;
    if (drawable is! TextLabel) {
      return;
    }
    if (text != null && text.trim().isEmpty) {
      removeDrawableAt(index);
      return;
    }
    final updated = [...state.drawables];
    updated[index] = updated[index]
        .copyWith(drawable: drawable.copyWith(text: text, color: color));
    _commit(updated, selectedIndex: index);
  }

  /// Live-moves a label while dragging (no undo snapshot per frame).
  void moveTextLabel(int index, ui.Offset position) {
    final entry = state.drawables[index];
    final drawable = entry.drawable;
    if (drawable is! TextLabel || entry.locked) {
      return;
    }
    final updated = [...state.drawables];
    updated[index] = entry.copyWith(drawable: drawable.copyWith(position: position));
    state = state.copyWith(drawables: updated, dirty: true);
  }

  /// Snapshots the pre-drag positions so a completed drag is one undo step.
  void beginTextLabelMove() {
    state = state.copyWith(
      undoStack: [...state.undoStack, state.drawables],
      redoStack: const [],
    );
  }

  void removeDrawableAt(int index) {
    final updated = [...state.drawables]..removeAt(index);
    _commit(updated, clearSelection: true);
  }

  // --- layers / selection ------------------------------------------------

  /// Selects the drawable at [index], or clears selection when null.
  void selectDrawable(int? index) {
    if (index == null) {
      state = state.copyWith(clearSelectedIndex: true);
    } else {
      state = state.copyWith(selectedIndex: index);
    }
  }

  /// Rebuilds the drawables list into the given [order] — a permutation of
  /// the current indices, bottom-most first (later paints on top). Used by
  /// the layers panel's drag-to-reorder. One undo step; keeps the currently
  /// selected drawable selected at its new position.
  void reorderToOrder(List<int> order) {
    if (order.length != state.drawables.length) {
      return;
    }
    final newDrawables = [for (final i in order) state.drawables[i]];
    int? newSelected;
    final selected = state.selectedIndex;
    if (selected != null) {
      final pos = order.indexOf(selected);
      newSelected = pos < 0 ? null : pos;
    }
    state = state.copyWith(
      drawables: newDrawables,
      undoStack: [...state.undoStack, state.drawables],
      redoStack: const [],
      selectedIndex: newSelected,
      clearSelectedIndex: newSelected == null,
      clearInProgress: true,
      dirty: true,
    );
  }

  /// Recolors the drawable at [index] if it carries a color (brush, shape,
  /// text, table). No-op for images/stamps/erasers.
  void recolorDrawable(int index, ui.Color color) {
    if (index < 0 || index >= state.drawables.length) {
      return;
    }
    final drawable = state.drawables[index].drawable;
    final Drawable? updatedDrawable = switch (drawable) {
      BrushStroke() => BrushStroke(
          points: drawable.points,
          color: color,
          strokeWidth: drawable.strokeWidth,
        ),
      ShapeDrawable() => ShapeDrawable(
          kind: drawable.kind,
          start: drawable.start,
          end: drawable.end,
          color: color,
          strokeWidth: drawable.strokeWidth,
        ),
      TextLabel() => drawable.copyWith(color: color),
      TableDrawable() => TableDrawable(
          start: drawable.start,
          end: drawable.end,
          rows: drawable.rows,
          columns: drawable.columns,
          color: color,
          strokeWidth: drawable.strokeWidth,
        ),
      _ => null,
    };
    if (updatedDrawable == null) {
      return;
    }
    final updated = [...state.drawables];
    updated[index] = updated[index].copyWith(drawable: updatedDrawable);
    _commit(updated, selectedIndex: index);
  }

  /// Locks/unlocks the layer at [index]. Locked layers can't be moved,
  /// resized, or edited from the canvas (they're skipped by hit-testing),
  /// but can still be unlocked, renamed, or deleted from the layers panel.
  /// Not an undo step — visibility/lock state is UI chrome, not content.
  void setLayerLocked(int index, bool locked) {
    if (index < 0 || index >= state.drawables.length) {
      return;
    }
    final updated = [...state.drawables];
    updated[index] = updated[index].copyWith(locked: locked);
    state = state.copyWith(drawables: updated);
  }

  /// Shows/hides the layer at [index]. Hidden layers are skipped when
  /// rendering (canvas and save) and when hit-testing. Not an undo step.
  void setLayerHidden(int index, bool hidden) {
    if (index < 0 || index >= state.drawables.length) {
      return;
    }
    final updated = [...state.drawables];
    updated[index] = updated[index].copyWith(hidden: hidden);
    state = state.copyWith(drawables: updated, dirty: true);
  }

  /// Sets the layer's 0..1 opacity — used to trace over a reference image or
  /// ghost a neighbouring panel. Counts as a content change (it affects the
  /// exported render) but is not an undo step, matching lock/hide.
  void setLayerOpacity(int index, double opacity) {
    if (index < 0 || index >= state.drawables.length) {
      return;
    }
    final updated = [...state.drawables];
    updated[index] =
        updated[index].copyWith(opacity: opacity.clamp(0.0, 1.0));
    state = state.copyWith(drawables: updated, dirty: true);
  }

  /// Renames the layer at [index]. Pass null/empty to clear the custom name
  /// (falls back to the default type label in the panel). Not an undo step.
  void renameLayer(int index, String? name) {
    if (index < 0 || index >= state.drawables.length) {
      return;
    }
    final trimmed = name?.trim();
    final updated = [...state.drawables];
    updated[index] = updated[index].copyWith(
      name: (trimmed == null || trimmed.isEmpty) ? null : trimmed,
      clearName: trimmed == null || trimmed.isEmpty,
    );
    state = state.copyWith(drawables: updated);
  }

  // --- stickers ----------------------------------------------------------

  void setStampKind(StampKind kind) {
    state = state.copyWith(stampKind: kind, stampWidth: kind.defaultWidth);
  }

  /// Arms the mirror for subsequently placed stamps.
  void setStampFlipX(bool flipX) =>
      state = state.copyWith(stampFlipX: flipX);

  /// Mirrors an already-placed stamp.
  void setStampFlipAt(int index, bool flipX) {
    if (index < 0 || index >= state.drawables.length) {
      return;
    }
    final entry = state.drawables[index];
    final drawable = entry.drawable;
    if (drawable is! StampDrawable || entry.locked) {
      return;
    }
    final updated = [...state.drawables];
    updated[index] =
        entry.copyWith(drawable: drawable.copyWith(flipX: flipX));
    _commit(updated, selectedIndex: index);
  }

  /// Returns the index of the stamp hit by [point], or null. Skips
  /// hidden/locked layers.
  int? stampIndexAt(ui.Offset point) {
    for (var i = state.drawables.length - 1; i >= 0; i--) {
      final entry = state.drawables[i];
      if (entry.hidden || entry.locked) {
        continue;
      }
      final drawable = entry.drawable;
      if (drawable is StampDrawable && drawable.bounds.contains(point)) {
        return i;
      }
    }
    return null;
  }

  void addStamp(ui.Offset center) {
    final width = state.stampWidth;
    final height = width / state.stampKind.aspectRatio;
    _commit([
      ...state.drawables,
      LayerEntry(
        drawable: StampDrawable(
          kind: state.stampKind,
          position: center - ui.Offset(width / 2, height / 2),
          width: width,
          flipX: state.stampFlipX,
        ),
      ),
    ]);
  }

  void resizeStamp(int index, double width) {
    final drawable = state.drawables[index].drawable;
    if (drawable is! StampDrawable) {
      return;
    }
    final updated = [...state.drawables];
    updated[index] =
        updated[index].copyWith(drawable: drawable.copyWith(width: width));
    _commit(updated, selectedIndex: index);
  }

  /// Live-moves a stamp while dragging (no undo snapshot per frame).
  void moveStamp(int index, ui.Offset position) {
    final entry = state.drawables[index];
    final drawable = entry.drawable;
    if (drawable is! StampDrawable || entry.locked) {
      return;
    }
    final updated = [...state.drawables];
    updated[index] = entry.copyWith(drawable: drawable.copyWith(position: position));
    state = state.copyWith(drawables: updated, dirty: true);
  }

  /// Snapshots the pre-drag positions so a completed drag is one undo step.
  void beginStampMove() {
    state = state.copyWith(
      undoStack: [...state.undoStack, state.drawables],
      redoStack: const [],
    );
  }

  // --- images ------------------------------------------------------------

  /// Returns the index of the image hit by [point], or null. Skips
  /// hidden/locked layers.
  int? imageIndexAt(ui.Offset point) {
    for (var i = state.drawables.length - 1; i >= 0; i--) {
      final entry = state.drawables[i];
      if (entry.hidden || entry.locked) {
        continue;
      }
      final drawable = entry.drawable;
      if (drawable is ImageDrawable && drawable.bounds.contains(point)) {
        return i;
      }
    }
    return null;
  }

  /// Places [image] centered at [center] (image-space coordinates),
  /// defaulting to the canvas center. The image is scaled down to fit
  /// within the canvas if it's larger, preserving aspect ratio.
  void addImage(ui.Image image, {ui.Offset? center}) {
    final maxWidth = state.canvasSize.width * 0.6;
    final maxHeight = state.canvasSize.height * 0.6;
    var width = image.width.toDouble();
    var height = image.height.toDouble();
    final scale = math.min(1.0, math.min(maxWidth / width, maxHeight / height));
    width *= scale;
    height *= scale;
    final target = center ??
        ui.Offset(state.canvasSize.width / 2, state.canvasSize.height / 2);
    final next = [
      ...state.drawables,
      LayerEntry(
        drawable: ImageDrawable(
          image: image,
          position: target - ui.Offset(width / 2, height / 2),
          width: width,
          height: height,
        ),
      ),
    ];
    _commit(next, selectedIndex: next.length - 1);
    setTool(PaintTool.image);
  }

  void resizeImage(int index, double width) {
    final drawable = state.drawables[index].drawable;
    if (drawable is! ImageDrawable) {
      return;
    }
    final height = width / (drawable.width / drawable.height);
    final updated = [...state.drawables];
    updated[index] = updated[index]
        .copyWith(drawable: drawable.copyWith(width: width, height: height));
    _commit(updated, selectedIndex: index);
  }

  /// Live-moves an image while dragging (no undo snapshot per frame).
  void moveImage(int index, ui.Offset position) {
    final entry = state.drawables[index];
    final drawable = entry.drawable;
    if (drawable is! ImageDrawable || entry.locked) {
      return;
    }
    final updated = [...state.drawables];
    updated[index] = entry.copyWith(drawable: drawable.copyWith(position: position));
    state = state.copyWith(drawables: updated, dirty: true);
  }

  /// Snapshots the pre-drag positions so a completed drag is one undo step.
  void beginImageMove() {
    state = state.copyWith(
      undoStack: [...state.undoStack, state.drawables],
      redoStack: const [],
    );
  }

  /// Live-resizes an image by dragging one of its corner handles to
  /// [point] (image-space), keeping the opposite corner fixed and
  /// preserving the image's aspect ratio. No undo snapshot per frame.
  void resizeImageFromHandle(int index, ImageHandle handle, ui.Offset point) {
    final entry = state.drawables[index];
    final drawable = entry.drawable;
    if (drawable is! ImageDrawable || entry.locked) {
      return;
    }
    final aspect = drawable.width / drawable.height;
    final bounds = drawable.bounds;
    final ui.Offset anchor = switch (handle) {
      ImageHandle.topLeft => bounds.bottomRight,
      ImageHandle.topRight => bounds.bottomLeft,
      ImageHandle.bottomLeft => bounds.topRight,
      ImageHandle.bottomRight => bounds.topLeft,
    };

    var width = (point.dx - anchor.dx).abs();
    var height = (point.dy - anchor.dy).abs();
    if (width / aspect > height) {
      height = width / aspect;
    } else {
      width = height * aspect;
    }
    width = math.max(20.0, width);
    height = width / aspect;

    double left;
    double top;
    switch (handle) {
      case ImageHandle.topLeft:
        left = anchor.dx - width;
        top = anchor.dy - height;
      case ImageHandle.topRight:
        left = anchor.dx;
        top = anchor.dy - height;
      case ImageHandle.bottomLeft:
        left = anchor.dx - width;
        top = anchor.dy;
      case ImageHandle.bottomRight:
        left = anchor.dx;
        top = anchor.dy;
    }

    final updated = [...state.drawables];
    updated[index] = entry.copyWith(
      drawable: drawable.copyWith(
        position: ui.Offset(left, top),
        width: width,
        height: height,
      ),
    );
    state = state.copyWith(drawables: updated, dirty: true);
  }

  /// Snapshots state before a resize-handle drag so it becomes one undo step.
  void beginImageResize() {
    state = state.copyWith(
      undoStack: [...state.undoStack, state.drawables],
      redoStack: const [],
    );
  }

  // --- table ---------------------------------------------------------------

  void setTableRows(int rows) =>
      state = state.copyWith(tableRows: rows.clamp(1, 12));

  void setTableColumns(int columns) =>
      state = state.copyWith(tableColumns: columns.clamp(1, 12));

  // --- undo / redo -----------------------------------------------------

  void undo() {
    if (!state.canUndo) {
      return;
    }
    final undoStack = [...state.undoStack];
    final previous = undoStack.removeLast();
    state = state.copyWith(
      drawables: previous,
      undoStack: undoStack,
      redoStack: [...state.redoStack, state.drawables],
      clearInProgress: true,
      clearSelectedIndex: true,
      dirty: true,
    );
  }

  void redo() {
    if (!state.canRedo) {
      return;
    }
    final redoStack = [...state.redoStack];
    final next = redoStack.removeLast();
    state = state.copyWith(
      drawables: next,
      redoStack: redoStack,
      undoStack: [...state.undoStack, state.drawables],
      clearInProgress: true,
      clearSelectedIndex: true,
      dirty: true,
    );
  }

  // --- crop ------------------------------------------------------------

  void setCropRect(ui.Rect? rect) {
    state = state.copyWith(cropRect: rect, clearCropRect: rect == null);
  }

  /// Rasterizes the current canvas clipped to the crop rect; the result
  /// becomes the new base image and the undo history resets (standard
  /// paint-app crop behavior).
  Future<void> applyCrop() async {
    final crop = state.cropRect;
    if (crop == null || crop.width < 2 || crop.height < 2) {
      return;
    }
    final bounded = crop.intersect(
      ui.Rect.fromLTWH(0, 0, state.canvasSize.width, state.canvasSize.height),
    );
    final newBase = await PaintRenderer.rasterize(
      baseImage: state.baseImage,
      size: state.canvasSize,
      drawables: state.drawables,
      crop: bounded,
    );
    state.baseImage?.dispose();
    state = PaintEditorState(
      baseImage: newBase,
      canvasSize: ui.Size(
        bounded.width.roundToDouble(),
        bounded.height.roundToDouble(),
      ),
      activeTool: PaintTool.brush,
      color: state.color,
      strokeWidth: state.strokeWidth,
      fontSize: state.fontSize,
      compositionGuide: state.compositionGuide,
      guideOpacity: state.guideOpacity,
      dirty: true,
    );
  }

  // --- helpers ---------------------------------------------------------

  void _commit(
    List<LayerEntry> next, {
    int? selectedIndex,
    bool clearSelection = false,
  }) {
    state = state.copyWith(
      drawables: next,
      undoStack: [...state.undoStack, state.drawables],
      redoStack: const [],
      clearInProgress: true,
      dirty: true,
      selectedIndex: selectedIndex,
      clearSelectedIndex: clearSelection,
    );
  }

  ShapeKind _shapeKindFor(PaintTool tool) {
    switch (tool) {
      case PaintTool.line:
        return ShapeKind.line;
      case PaintTool.arrow:
        return ShapeKind.arrow;
      case PaintTool.rectangle:
        return ShapeKind.rectangle;
      case PaintTool.ellipse:
        return ShapeKind.ellipse;
      default:
        throw ArgumentError('Not a shape tool: $tool');
    }
  }
}

/// Family provider so each editor screen instance gets isolated state.
final paintEditorProvider = StateNotifierProvider.autoDispose
    .family<PaintEditorNotifier, PaintEditorState, PaintEditorArgs>(
  (ref, args) => PaintEditorNotifier(
    baseImage: args.baseImage,
    canvasSize: args.canvasSize,
    initialLayers: args.initialLayers,
  ),
);

/// Arguments identifying one paint editor session.
class PaintEditorArgs {
  final ui.Image? baseImage;
  final ui.Size canvasSize;

  /// Layers restored from a sidecar document, empty for a fresh session.
  final List<LayerEntry> initialLayers;

  final Object sessionKey;

  const PaintEditorArgs({
    this.baseImage,
    required this.canvasSize,
    this.initialLayers = const [],
    required this.sessionKey,
  });

  @override
  bool operator ==(Object other) =>
      other is PaintEditorArgs && other.sessionKey == sessionKey;

  @override
  int get hashCode => sessionKey.hashCode;
}
