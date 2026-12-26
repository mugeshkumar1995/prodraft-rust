import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/guide_painter.dart';
import '../../data/models/drawable.dart';
import '../../data/paint_renderer.dart';
import '../providers/paint_editor_provider.dart';
import 'stamp_editor_sheet.dart';
import 'text_label_editor.dart';

/// The zoomable drawing surface.
///
/// The CustomPaint child is sized in image pixels and placed inside an
/// unconstrained InteractiveViewer, so gesture-local coordinates are
/// already image coordinates — no manual transform math.
class PaintCanvas extends ConsumerStatefulWidget {
  final PaintEditorArgs args;

  const PaintCanvas({Key? key, required this.args}) : super(key: key);

  @override
  ConsumerState<PaintCanvas> createState() => _PaintCanvasState();
}

/// Half-width (image-space pixels) of the hit area around each corner
/// resize handle of a selected image.
const double _kImageHandleHitRadius = 16;

class _PaintCanvasState extends ConsumerState<PaintCanvas> {
  final TransformationController _transformation = TransformationController();
  bool _fittedOnce = false;
  int? _draggingLabelIndex;
  int? _draggingStampIndex;
  int? _draggingImageIndex;
  ImageHandle? _draggingHandle;

  @override
  void dispose() {
    _transformation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(paintEditorProvider(widget.args));
    final notifier = ref.read(paintEditorProvider(widget.args).notifier);
    final isPanTool = state.activeTool == PaintTool.pan;

    return LayoutBuilder(
      builder: (context, constraints) {
        _fitToViewport(constraints.biggest, state.canvasSize);

        return InteractiveViewer(
          transformationController: _transformation,
          constrained: false,
          boundaryMargin: const EdgeInsets.all(double.infinity),
          minScale: 0.05,
          maxScale: 12,
          panEnabled: isPanTool,
          scaleEnabled: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: isPanTool ? null : (details) => _onTapUp(details, state, notifier),
            onPanStart:
                isPanTool ? null : (details) => _onPanStart(details, state, notifier),
            onPanUpdate:
                isPanTool ? null : (details) => _onPanUpdate(details, notifier),
            onPanEnd: isPanTool ? null : (details) => _onPanEnd(notifier),
            child: SizedBox(
              width: state.canvasSize.width,
              height: state.canvasSize.height,
              child: CustomPaint(
                painter: _CanvasPainter(state),
              ),
            ),
          ),
        );
      },
    );
  }

  /// Sets the initial zoom so the whole canvas fits the viewport.
  void _fitToViewport(Size viewport, Size canvasSize) {
    if (_fittedOnce || viewport.isEmpty || canvasSize.isEmpty) {
      return;
    }
    _fittedOnce = true;
    final scale = (viewport.width / canvasSize.width)
        .clamp(0.05, 1.0)
        .toDouble();
    final fitScale =
        scale.clamp(0.05, viewport.height / canvasSize.height).toDouble();
    final dx = (viewport.width - canvasSize.width * fitScale) / 2;
    final dy = (viewport.height - canvasSize.height * fitScale) / 2;
    _transformation.value = Matrix4.identity()
      ..translate(dx, dy)
      ..scale(fitScale);
  }

  void _onTapUp(
    TapUpDetails details,
    PaintEditorState state,
    PaintEditorNotifier notifier,
  ) {
    final point = details.localPosition;
    if (state.activeTool == PaintTool.sticker) {
      final hitIndex = notifier.stampIndexAt(point);
      if (hitIndex != null) {
        final stamp = state.drawables[hitIndex].drawable as StampDrawable;
        showStampEditorSheet(
          context,
          initialWidth: stamp.width,
          initialFlipX: stamp.flipX,
        ).then((result) {
          if (result == null) {
            return;
          }
          if (result.deleted) {
            notifier.removeDrawableAt(hitIndex);
          } else {
            notifier.resizeStamp(hitIndex, result.width);
            if (result.flipX != null) {
              notifier.setStampFlipAt(hitIndex, result.flipX!);
            }
          }
        });
      } else {
        notifier.addStamp(point);
      }
      return;
    }
    if (state.activeTool == PaintTool.image) {
      final hitIndex = notifier.imageIndexAt(point);
      if (hitIndex == null) {
        notifier.selectDrawable(null);
        return;
      }
      if (state.selectedIndex == hitIndex) {
        // Second tap on an already-selected image: open the precise
        // resize/delete dialog (drag-resize handles cover the common case).
        final image = state.drawables[hitIndex].drawable as ImageDrawable;
        showStampEditorSheet(
          context,
          initialWidth: image.width,
          title: 'Image',
        ).then((result) {
          if (result == null) {
            return;
          }
          if (result.deleted) {
            notifier.removeDrawableAt(hitIndex);
          } else {
            notifier.resizeImage(hitIndex, result.width);
          }
        });
      } else {
        notifier.selectDrawable(hitIndex);
      }
      return;
    }
    if (state.activeTool != PaintTool.text) {
      return;
    }
    final hitIndex = notifier.textLabelIndexAt(point);
    if (hitIndex != null) {
      final label = state.drawables[hitIndex].drawable as TextLabel;
      showTextLabelDialog(context, initialText: label.text).then((result) {
        if (result == null) {
          return;
        }
        if (result.deleted) {
          notifier.removeDrawableAt(hitIndex);
        } else {
          notifier.updateTextLabel(hitIndex, text: result.text);
        }
      });
    } else {
      showTextLabelDialog(context).then((result) {
        if (result != null && !result.deleted) {
          notifier.addTextLabel(result.text, point);
        }
      });
    }
  }

  void _onPanStart(
    DragStartDetails details,
    PaintEditorState state,
    PaintEditorNotifier notifier,
  ) {
    final point = details.localPosition;
    if (state.activeTool == PaintTool.sticker) {
      final hitIndex = notifier.stampIndexAt(point);
      if (hitIndex != null) {
        _draggingStampIndex = hitIndex;
        notifier.beginStampMove();
      }
      return;
    }
    if (state.activeTool == PaintTool.text) {
      final hitIndex = notifier.textLabelIndexAt(point);
      if (hitIndex != null) {
        _draggingLabelIndex = hitIndex;
        notifier.beginTextLabelMove();
      }
      return;
    }
    if (state.activeTool == PaintTool.image) {
      final selected = state.selectedIndex;
      if (selected != null &&
          selected < state.drawables.length &&
          state.drawables[selected].drawable is ImageDrawable &&
          !state.drawables[selected].locked) {
        final handle = _handleAt(
          (state.drawables[selected].drawable as ImageDrawable).bounds,
          point,
        );
        if (handle != null) {
          _draggingImageIndex = selected;
          _draggingHandle = handle;
          notifier.beginImageResize();
          return;
        }
      }
      final hitIndex = notifier.imageIndexAt(point);
      if (hitIndex != null) {
        notifier.selectDrawable(hitIndex);
        _draggingImageIndex = hitIndex;
        notifier.beginImageMove();
      }
      return;
    }
    notifier.beginAt(point);
  }

  void _onPanUpdate(DragUpdateDetails details, PaintEditorNotifier notifier) {
    final point = details.localPosition;
    final draggingStamp = _draggingStampIndex;
    if (draggingStamp != null) {
      notifier.moveStamp(draggingStamp, point);
      return;
    }
    final draggingIndex = _draggingLabelIndex;
    if (draggingIndex != null) {
      notifier.moveTextLabel(draggingIndex, point);
      return;
    }
    final draggingImage = _draggingImageIndex;
    if (draggingImage != null) {
      final handle = _draggingHandle;
      if (handle != null) {
        notifier.resizeImageFromHandle(draggingImage, handle, point);
      } else {
        notifier.moveImage(draggingImage, point);
      }
      return;
    }
    notifier.extendTo(point);
  }

  void _onPanEnd(PaintEditorNotifier notifier) {
    if (_draggingStampIndex != null) {
      _draggingStampIndex = null;
      return;
    }
    if (_draggingLabelIndex != null) {
      _draggingLabelIndex = null;
      return;
    }
    if (_draggingImageIndex != null) {
      _draggingImageIndex = null;
      _draggingHandle = null;
      return;
    }
    notifier.end();
  }

  /// Returns the handle at [point] (image-space) for [bounds], or null.
  ImageHandle? _handleAt(Rect bounds, Offset point) {
    const r = _kImageHandleHitRadius;
    if ((point - bounds.topLeft).distance <= r) return ImageHandle.topLeft;
    if ((point - bounds.topRight).distance <= r) return ImageHandle.topRight;
    if ((point - bounds.bottomLeft).distance <= r) {
      return ImageHandle.bottomLeft;
    }
    if ((point - bounds.bottomRight).distance <= r) {
      return ImageHandle.bottomRight;
    }
    return null;
  }
}

class _CanvasPainter extends CustomPainter {
  final PaintEditorState state;

  _CanvasPainter(this.state);

  @override
  void paint(Canvas canvas, Size size) {
    PaintRenderer.paintAll(
      canvas,
      state.canvasSize,
      baseImage: state.baseImage,
      drawables: state.drawables,
      inProgress: state.inProgress,
    );
    // Guides sit above the artwork but outside PaintRenderer, so the
    // save/crop rasterizer never sees them.
    GuidePainter.paint(
      canvas,
      state.canvasSize,
      state.compositionGuide,
      opacity: state.guideOpacity,
    );
    _paintCropOverlay(canvas);
    _paintSelection(canvas);
  }

  /// Draws a highlight around the selected drawable. Images get corner
  /// resize handles (when the Image tool is active); everything else gets a
  /// simple outline so panel selection is visible on the canvas too.
  void _paintSelection(Canvas canvas) {
    final index = state.selectedIndex;
    if (index == null || index < 0 || index >= state.drawables.length) {
      return;
    }
    final entry = state.drawables[index];
    if (entry.hidden) {
      return;
    }
    final drawable = entry.drawable;
    final bounds = _boundsOf(drawable);
    if (bounds == null) {
      return;
    }

    final borderPaint = Paint()
      ..color = const Color(0xFF2196F3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawRect(bounds.inflate(2), borderPaint);

    final isImage = drawable is ImageDrawable;
    if (!isImage || state.activeTool != PaintTool.image) {
      return;
    }

    final handleFill = Paint()..color = const Color(0xFFFFFFFF);
    final handleStroke = Paint()
      ..color = const Color(0xFF2196F3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    const handleSize = 10.0;
    for (final corner in [
      bounds.topLeft,
      bounds.topRight,
      bounds.bottomLeft,
      bounds.bottomRight,
    ]) {
      final handleRect =
          Rect.fromCenter(center: corner, width: handleSize, height: handleSize);
      canvas.drawRect(handleRect, handleFill);
      canvas.drawRect(handleRect, handleStroke);
    }
  }

  /// Axis-aligned bounds of a drawable for the selection outline, or null
  /// for free-form strokes that have no meaningful box.
  Rect? _boundsOf(Drawable drawable) {
    switch (drawable) {
      case ImageDrawable():
        return drawable.bounds;
      case StampDrawable():
        return drawable.bounds;
      case TextLabel():
        return drawable.bounds;
      case ShapeDrawable():
        return Rect.fromPoints(drawable.start, drawable.end);
      case TableDrawable():
        return Rect.fromPoints(drawable.start, drawable.end);
      case BrushStroke():
      case EraseStroke():
        return null;
    }
  }

  void _paintCropOverlay(Canvas canvas) {
    final crop = state.cropRect;
    if (crop == null || state.activeTool != PaintTool.crop) {
      return;
    }
    final full = Rect.fromLTWH(
        0, 0, state.canvasSize.width, state.canvasSize.height);

    // Dim everything outside the crop selection.
    final dimPath = Path()
      ..addRect(full)
      ..addRect(crop)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(
      dimPath,
      Paint()..color = const Color(0x88000000),
    );

    final borderPaint = Paint()
      ..color = const Color(0xFFFFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawRect(crop, borderPaint);

    final handlePaint = Paint()..color = const Color(0xFFFFFFFF);
    for (final corner in [
      crop.topLeft,
      crop.topRight,
      crop.bottomLeft,
      crop.bottomRight,
    ]) {
      canvas.drawCircle(corner, 6, handlePaint);
    }
  }

  @override
  bool shouldRepaint(_CanvasPainter oldDelegate) => oldDelegate.state != state;
}
