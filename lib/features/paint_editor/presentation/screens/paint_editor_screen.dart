import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:super_clipboard/super_clipboard.dart';

import '../../../../core/services/image_storage_provider.dart';
import '../../../../shared/models/shortcut_action.dart';
import '../../../../shared/providers/keyboard_shortcuts_provider.dart';
import '../../../../shared/utils/snackbar.dart';
import '../../data/drawable_codec.dart';
import '../../data/models/drawable.dart';
import '../../data/paint_renderer.dart';
import '../providers/paint_editor_provider.dart';
import '../widgets/color_stroke_picker.dart';
import '../widgets/composition_guide_picker.dart';
import '../widgets/layer_panel.dart';
import '../widgets/paint_canvas.dart';
import '../widgets/sticker_picker.dart';
import '../widgets/table_settings.dart';
import '../widgets/tool_bar.dart';

/// Full-screen paint editor.
///
/// Open with [imagePath] (a stored path as kept in the database) to
/// annotate an existing image, or with [blankCanvasSize] to draw from
/// scratch. Pops with the saved image's relative path (String), or null
/// when cancelled/unchanged.
class PaintEditorScreen extends ConsumerStatefulWidget {
  final String projectId;
  final String? imagePath;
  final Size blankCanvasSize;

  const PaintEditorScreen({
    Key? key,
    required this.projectId,
    this.imagePath,
    this.blankCanvasSize = const Size(1600, 900),
  }) : super(key: key);

  @override
  ConsumerState<PaintEditorScreen> createState() => _PaintEditorScreenState();
}

class _PaintEditorScreenState extends ConsumerState<PaintEditorScreen> {
  final FocusNode _focusNode = FocusNode();
  PaintEditorArgs? _args;
  String? _loadError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadBaseImage();
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _loadBaseImage() async {
    final path = widget.imagePath;
    if (path == null || path.isEmpty) {
      setState(() {
        _args = PaintEditorArgs(
          canvasSize: widget.blankCanvasSize,
          sessionKey: UniqueKey(),
        );
      });
      return;
    }
    try {
      final storage = ref.read(imageStorageProvider);

      // Prefer the sidecar: it restores the editable layer stack instead of
      // reopening the previous save's flattened pixels as a background.
      final sidecar = await storage.readSidecar(path);
      if (sidecar != null) {
        final session = await DrawableCodec.decodeSession(sidecar);
        if (session != null) {
          if (!mounted) {
            return;
          }
          setState(() {
            _args = PaintEditorArgs(
              baseImage: session.baseImage,
              canvasSize: session.canvasSize,
              initialLayers: session.layers,
              sessionKey: UniqueKey(),
            );
          });
          return;
        }
      }

      // Legacy drawing, or an imported photo: the file itself is the base.
      final resolved = storage.resolve(path);
      final bytes = await File(resolved).readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      if (!mounted) {
        return;
      }
      setState(() {
        _args = PaintEditorArgs(
          baseImage: frame.image,
          canvasSize: Size(
            frame.image.width.toDouble(),
            frame.image.height.toDouble(),
          ),
          sessionKey: UniqueKey(),
        );
      });
    } catch (error) {
      if (mounted) {
        setState(() => _loadError = '$error');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loadError != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Image Editor')),
        body: Center(child: Text('Could not load image: $_loadError')),
      );
    }
    final args = _args;
    if (args == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Image Editor')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    final state = ref.watch(paintEditorProvider(args));
    final notifier = ref.read(paintEditorProvider(args).notifier);

    return KeyboardListener(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: (event) => _handleKey(event, state, notifier),
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Image Editor'),
          actions: [
            IconButton(
              icon: const Icon(Icons.undo),
              tooltip: 'Undo (Ctrl+Z)',
              onPressed: state.canUndo ? notifier.undo : null,
            ),
            IconButton(
              icon: const Icon(Icons.redo),
              tooltip: 'Redo (Ctrl+Y)',
              onPressed: state.canRedo ? notifier.redo : null,
            ),
            IconButton(
              icon: const Icon(Icons.add_photo_alternate_outlined),
              tooltip: 'Add Image',
              onPressed: () => _addImageFromFile(notifier),
            ),
            IconButton(
              icon: const Icon(Icons.content_paste),
              tooltip: 'Paste Image (Ctrl+V)',
              onPressed: () => _pasteImage(notifier),
            ),
            if (state.activeTool == PaintTool.crop && state.cropRect != null)
              TextButton.icon(
                onPressed: () => notifier.applyCrop(),
                icon: const Icon(Icons.check),
                label: const Text('Apply Crop'),
              ),
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: _saving ? null : () => _save(state),
              icon: _saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save),
              label: const Text('Save'),
            ),
            const SizedBox(width: 12),
          ],
        ),
        body: Column(
          children: [
            // Tool + color/stroke toolbar
            Material(
              elevation: 1,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 16,
                  children: [
                    PaintToolBar(
                      activeTool: state.activeTool,
                      onToolSelected: notifier.setTool,
                    ),
                    if (state.activeTool == PaintTool.sticker)
                      StickerPicker(
                        selected: state.stampKind,
                        flipX: state.stampFlipX,
                        onSelected: notifier.setStampKind,
                        onFlipChanged: notifier.setStampFlipX,
                      )
                    else ...[
                      ColorStrokePicker(
                        color: state.color,
                        strokeWidth: state.strokeWidth,
                        onColorChanged: notifier.setColor,
                        onStrokeWidthChanged: notifier.setStrokeWidth,
                      ),
                      if (state.activeTool == PaintTool.table)
                        TableSettings(
                          rows: state.tableRows,
                          columns: state.tableColumns,
                          onRowsChanged: notifier.setTableRows,
                          onColumnsChanged: notifier.setTableColumns,
                        ),
                    ],
                    CompositionGuidePicker(
                      guide: state.compositionGuide,
                      opacity: state.guideOpacity,
                      onGuideChanged: notifier.setCompositionGuide,
                      onOpacityChanged: notifier.setGuideOpacity,
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      color: Colors.grey.shade800,
                      child: PaintCanvas(args: args),
                    ),
                  ),
                  const VerticalDivider(width: 1),
                  SizedBox(
                    width: 300,
                    child: LayerPanel(args: args),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _handleKey(
    KeyEvent event,
    PaintEditorState state,
    PaintEditorNotifier notifier,
  ) {
    if (event is! KeyDownEvent) {
      return;
    }
    final ctrl = HardwareKeyboard.instance.isControlPressed;
    // Ctrl+Shift+Z always redoes regardless of how Undo/Redo are remapped --
    // it's the universal desktop convention layered on top of Ctrl+Z.
    if (ctrl &&
        HardwareKeyboard.instance.isShiftPressed &&
        event.logicalKey == LogicalKeyboardKey.keyZ) {
      notifier.redo();
      return;
    }
    final shortcuts = ref.read(keyboardShortcutsProvider);
    bool bound(ShortcutAction action) =>
        shortcuts[action]?.matches(event, ctrlPressed: ctrl) ?? false;

    if (bound(ShortcutAction.paintUndo)) {
      notifier.undo();
      return;
    }
    if (bound(ShortcutAction.paintRedo)) {
      notifier.redo();
      return;
    }
    if (bound(ShortcutAction.paintSave)) {
      _save(state);
      return;
    }
    if (bound(ShortcutAction.paintPasteImage)) {
      final notifier = ref.read(paintEditorProvider(_args!).notifier);
      _pasteImage(notifier);
      return;
    }
    if (ctrl) {
      return;
    }
    // Single-letter tool shortcuts (desktop convenience), remappable via
    // the Keyboard Shortcuts settings screen.
    const toolActions = {
      ShortcutAction.paintToolBrush: PaintTool.brush,
      ShortcutAction.paintToolEraser: PaintTool.eraser,
      ShortcutAction.paintToolLine: PaintTool.line,
      ShortcutAction.paintToolArrow: PaintTool.arrow,
      ShortcutAction.paintToolRectangle: PaintTool.rectangle,
      ShortcutAction.paintToolEllipse: PaintTool.ellipse,
      ShortcutAction.paintToolSticker: PaintTool.sticker,
      ShortcutAction.paintToolTable: PaintTool.table,
      ShortcutAction.paintToolText: PaintTool.text,
      ShortcutAction.paintToolImage: PaintTool.image,
      ShortcutAction.paintToolCrop: PaintTool.crop,
      ShortcutAction.paintToolPan: PaintTool.pan,
    };
    for (final entry in toolActions.entries) {
      if (bound(entry.key)) {
        notifier.setTool(entry.value);
        return;
      }
    }
  }

  Future<void> _addImageFromFile(PaintEditorNotifier notifier) async {
    try {
      final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (picked == null) {
        return;
      }
      final bytes = await picked.readAsBytes();
      await _decodeAndAddImage(bytes, notifier);
    } catch (error) {
      if (mounted) {
        showErrorSnackBar(context, 'Failed to add image: $error');
      }
    }
  }

  Future<void> _pasteImage(PaintEditorNotifier notifier) async {
    try {
      final clipboard = SystemClipboard.instance;
      if (clipboard == null) {
        if (mounted) {
          showErrorSnackBar(context, 'Clipboard access is not available.');
        }
        return;
      }
      final reader = await clipboard.read();
      const formats = [Formats.png, Formats.jpeg, Formats.gif, Formats.webp];
      final format = formats.firstWhere(
        (format) => reader.canProvide(format),
        orElse: () => Formats.png,
      );
      if (!reader.canProvide(format)) {
        if (mounted) {
          showErrorSnackBar(context, 'No image found on the clipboard.');
        }
        return;
      }
      final completer = Completer<Uint8List?>();
      reader.getFile(format, (file) async {
        completer.complete(await file.readAll());
      }, onError: (error) => completer.complete(null));
      final bytes = await completer.future;
      if (bytes == null || bytes.isEmpty) {
        if (mounted) {
          showErrorSnackBar(context, 'No image found on the clipboard.');
        }
        return;
      }
      await _decodeAndAddImage(bytes, notifier);
    } catch (error) {
      if (mounted) {
        showErrorSnackBar(context, 'Failed to paste image: $error');
      }
    }
  }

  Future<void> _decodeAndAddImage(
    Uint8List bytes,
    PaintEditorNotifier notifier,
  ) async {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    notifier.addImage(frame.image);
  }

  Future<void> _save(PaintEditorState state) async {
    // Nothing changed on an existing image: return it unchanged.
    if (!state.dirty && widget.imagePath != null) {
      Navigator.pop(context, widget.imagePath);
      return;
    }
    setState(() => _saving = true);
    try {
      final storage = ref.read(imageStorageProvider);
      final bytes = await PaintRenderer.rasterizeToPng(
        baseImage: state.baseImage,
        size: state.canvasSize,
        drawables: state.drawables,
      );
      final relativePath = await storage.savePng(bytes, widget.projectId);

      // The PNG above is the flat render everything else displays; this
      // sidecar is what makes the drawing re-editable next time.
      final session = await DrawableCodec.encodeSession(
        canvasSize: state.canvasSize,
        baseImage: state.baseImage,
        layers: state.drawables,
      );
      await storage.saveSidecar(relativePath, session);

      if (mounted) {
        Navigator.pop(context, relativePath);
      }
    } catch (error) {
      if (mounted) {
        setState(() => _saving = false);
        showErrorSnackBar(context, 'Failed to save image: $error');
      }
    }
  }
}
