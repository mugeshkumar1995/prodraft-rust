import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/drawable.dart';
import '../providers/paint_editor_provider.dart';
import 'color_stroke_picker.dart';
import 'stamp_editor_sheet.dart';
import 'text_label_editor.dart';

/// Right-hand "Layers" panel: lists every drawable top-most first, lets the
/// user reorder them (drag), select one (highlighted on the canvas too),
/// re-edit it, rename it, lock/hide it, or delete it.
class LayerPanel extends ConsumerWidget {
  final PaintEditorArgs args;

  const LayerPanel({Key? key, required this.args}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(paintEditorProvider(args));
    final notifier = ref.read(paintEditorProvider(args).notifier);
    final theme = Theme.of(context);
    final entries = state.drawables;
    final count = entries.length;

    return Material(
      elevation: 2,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            color: theme.colorScheme.surfaceContainerHighest,
            child: Row(
              children: [
                const Icon(Icons.layers_outlined, size: 12),
                const SizedBox(width: 8),
                Text('Layers', style: theme.textTheme.titleSmall),
                const Spacer(),
                Text('$count', style: theme.textTheme.labelMedium),
              ],
            ),
          ),
          Expanded(
            child: count == 0
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        'No layers yet.\nDraw or add an image to start.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  )
                : ReorderableListView.builder(
                    buildDefaultDragHandles: false,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    itemCount: count,
                    onReorder: (oldDisplay, newDisplay) =>
                        _onReorder(notifier, count, oldDisplay, newDisplay),
                    itemBuilder: (context, displayPos) {
                      // Display top-most (last drawn) first.
                      final index = count - 1 - displayPos;
                      final entry = entries[index];
                      final drawable = entry.drawable;
                      return _LayerTile(
                        key: ValueKey(identityHashCode(entry)),
                        displayPos: displayPos,
                        selected: state.selectedIndex == index,
                        locked: entry.locked,
                        hidden: entry.hidden,
                        icon: _iconFor(drawable),
                        label: entry.name ?? _labelFor(drawable),
                        opacity: entry.opacity,
                        onTap: () => notifier.selectDrawable(index),
                        onOpacity: () =>
                            _editOpacity(context, notifier, index, entry),
                        onEdit: _canEdit(drawable) && !entry.locked
                            ? () => _editLayer(context, notifier, index, drawable)
                            : null,
                        onRename: () => _renameLayer(context, notifier, index, entry),
                        onToggleLock: () =>
                            notifier.setLayerLocked(index, !entry.locked),
                        onToggleHidden: () =>
                            notifier.setLayerHidden(index, !entry.hidden),
                        onDelete: () => notifier.removeDrawableAt(index),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  void _onReorder(
    PaintEditorNotifier notifier,
    int count,
    int oldDisplay,
    int newDisplay,
  ) {
    // Work in display space (top-most first), then translate back to the
    // drawables order (bottom-most first) for the notifier.
    final display = List<int>.generate(count, (i) => count - 1 - i);
    var target = newDisplay;
    if (target > oldDisplay) {
      target -= 1;
    }
    final moved = display.removeAt(oldDisplay);
    display.insert(target, moved);
    notifier.reorderToOrder(display.reversed.toList());
  }

  Future<void> _renameLayer(
    BuildContext context,
    PaintEditorNotifier notifier,
    int index,
    LayerEntry entry,
  ) async {
    final controller =
        TextEditingController(text: entry.name ?? _labelFor(entry.drawable));
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rename Layer'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Layer name'),
          onSubmitted: (value) => Navigator.pop(context, value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result != null) {
      notifier.renameLayer(index, result);
    }
  }

  /// Live opacity slider. Dropping a reference image or a ghosted panel to a
  /// low opacity is how you trace or check continuity against it.
  Future<void> _editOpacity(
    BuildContext context,
    PaintEditorNotifier notifier,
    int index,
    LayerEntry entry,
  ) async {
    final original = entry.opacity;
    var current = entry.opacity;
    final applied = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Layer Opacity'),
        content: StatefulBuilder(
          builder: (context, setDialogState) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Expanded(
                child: Slider(
                  value: current,
                  divisions: 20,
                  label: '${(current * 100).round()}%',
                  onChanged: (value) {
                    setDialogState(() => current = value);
                    // Apply as the user drags so the canvas previews it.
                    notifier.setLayerOpacity(index, value);
                  },
                ),
              ),
              SizedBox(
                width: 44,
                child: Text('${(current * 100).round()}%',
                    textAlign: TextAlign.end),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Done'),
          ),
        ],
      ),
    );
    if (applied != true) {
      notifier.setLayerOpacity(index, original);
    }
  }

  Future<void> _editLayer(
    BuildContext context,
    PaintEditorNotifier notifier,
    int index,
    Drawable drawable,
  ) async {
    switch (drawable) {
      case TextLabel():
        final result = await showTextLabelDialog(
          context,
          initialText: drawable.text,
        );
        if (result == null) {
          return;
        }
        if (result.deleted) {
          notifier.removeDrawableAt(index);
        } else {
          notifier.updateTextLabel(index, text: result.text);
        }
      case StampDrawable():
        final result = await showStampEditorSheet(
          context,
          initialWidth: drawable.width,
          initialFlipX: drawable.flipX,
        );
        if (result == null) {
          return;
        }
        if (result.deleted) {
          notifier.removeDrawableAt(index);
        } else {
          notifier.resizeStamp(index, result.width);
          if (result.flipX != null) {
            notifier.setStampFlipAt(index, result.flipX!);
          }
        }
      case ImageDrawable():
        final result = await showStampEditorSheet(
          context,
          initialWidth: drawable.width,
          title: 'Image',
        );
        if (result == null) {
          return;
        }
        if (result.deleted) {
          notifier.removeDrawableAt(index);
        } else {
          notifier.resizeImage(index, result.width);
        }
      case BrushStroke():
      case ShapeDrawable():
      case TableDrawable():
        final color = await _pickColor(context);
        if (color != null) {
          notifier.recolorDrawable(index, color);
        }
      case EraseStroke():
        break;
    }
  }

  Future<Color?> _pickColor(BuildContext context) {
    return showDialog<Color>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Color'),
        content: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final swatch in paintPalette)
              InkWell(
                onTap: () => Navigator.pop(context, swatch),
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: swatch,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.grey),
                  ),
                ),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }

  bool _canEdit(Drawable drawable) => drawable is! EraseStroke;

  IconData _iconFor(Drawable drawable) {
    return switch (drawable) {
      BrushStroke() => Icons.brush,
      EraseStroke() => Icons.cleaning_services_outlined,
      ShapeDrawable(:final kind) => switch (kind) {
          ShapeKind.line => Icons.horizontal_rule,
          ShapeKind.arrow => Icons.north_east,
          ShapeKind.rectangle => Icons.crop_square,
          ShapeKind.ellipse => Icons.circle_outlined,
        },
      TextLabel() => Icons.text_fields,
      StampDrawable() => Icons.emoji_people,
      ImageDrawable() => Icons.image_outlined,
      TableDrawable() => Icons.grid_on,
    };
  }

  String _labelFor(Drawable drawable) {
    return switch (drawable) {
      BrushStroke() => 'Brush',
      EraseStroke() => 'Eraser',
      ShapeDrawable(:final kind) => switch (kind) {
          ShapeKind.line => 'Line',
          ShapeKind.arrow => 'Arrow',
          ShapeKind.rectangle => 'Rectangle',
          ShapeKind.ellipse => 'Ellipse',
        },
      TextLabel(:final text) => _preview(text),
      StampDrawable(:final kind) => kind.label,
      ImageDrawable() => 'Image',
      TableDrawable(:final rows, :final columns) => 'Table $rows×$columns',
    };
  }

  String _preview(String text) {
    final single = text.replaceAll('\n', ' ').trim();
    if (single.isEmpty) {
      return 'Text';
    }
    return single.length <= 18 ? single : '${single.substring(0, 18)}…';
  }
}

class _LayerTile extends StatelessWidget {
  final int displayPos;
  final bool selected;
  final bool locked;
  final bool hidden;
  final IconData icon;
  final String label;
  final double opacity;
  final VoidCallback onTap;
  final VoidCallback? onEdit;
  final VoidCallback onRename;
  final VoidCallback onToggleLock;
  final VoidCallback onToggleHidden;
  final VoidCallback onOpacity;
  final VoidCallback onDelete;

  const _LayerTile({
    required Key key,
    required this.displayPos,
    required this.selected,
    required this.locked,
    required this.hidden,
    required this.icon,
    required this.label,
    required this.opacity,
    required this.onTap,
    required this.onEdit,
    required this.onRename,
    required this.onToggleLock,
    required this.onToggleHidden,
    required this.onOpacity,
    required this.onDelete,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: selected
          ? theme.colorScheme.primaryContainer
          : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        onDoubleTap: onRename,
        child: Opacity(
          opacity: hidden ? 0.5 : 1,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            child: Row(
              children: [
                ReorderableDragStartListener(
                  index: displayPos,
                  child: const Padding(
                    padding: EdgeInsets.all(6),
                    child: Icon(Icons.drag_indicator, size: 12),
                  ),
                ),
                Icon(icon, size: 12),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
                if (opacity < 1)
                  Padding(
                    padding: const EdgeInsets.only(right: 2),
                    child: Text(
                      '${(opacity * 100).round()}%',
                      style: theme.textTheme.labelSmall,
                    ),
                  ),
                IconButton(
                  icon: const Icon(Icons.opacity, size: 12),
                  tooltip: 'Opacity',
                  visualDensity: VisualDensity.compact,
                  onPressed: onOpacity,
                ),
                IconButton(
                  icon: Icon(
                    hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                    size: 12,
                  ),
                  tooltip: hidden ? 'Show' : 'Hide',
                  visualDensity: VisualDensity.compact,
                  onPressed: onToggleHidden,
                ),
                IconButton(
                  icon: Icon(
                    locked ? Icons.lock_outline : Icons.lock_open_outlined,
                    size: 12,
                  ),
                  tooltip: locked ? 'Unlock' : 'Lock',
                  visualDensity: VisualDensity.compact,
                  onPressed: onToggleLock,
                ),
                if (onEdit != null)
                  IconButton(
                    icon: const Icon(Icons.edit_outlined, size: 12),
                    tooltip: 'Edit',
                    visualDensity: VisualDensity.compact,
                    onPressed: onEdit,
                  ),
                IconButton(
                  icon: const Icon(Icons.delete_outline, size: 12),
                  tooltip: 'Delete',
                  visualDensity: VisualDensity.compact,
                  onPressed: onDelete,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
