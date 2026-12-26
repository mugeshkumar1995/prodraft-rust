import 'dart:ui';

/// Tools available in the paint editor.
enum PaintTool {
  brush,
  eraser,
  line,
  arrow,
  rectangle,
  ellipse,
  sticker,
  table,
  text,
  image,
  crop,
  pan,
}

extension PaintToolExtension on PaintTool {
  String get label {
    switch (this) {
      case PaintTool.brush:
        return 'Brush';
      case PaintTool.eraser:
        return 'Eraser';
      case PaintTool.line:
        return 'Line';
      case PaintTool.arrow:
        return 'Arrow';
      case PaintTool.rectangle:
        return 'Rectangle';
      case PaintTool.ellipse:
        return 'Ellipse';
      case PaintTool.sticker:
        return 'Stickers';
      case PaintTool.table:
        return 'Table';
      case PaintTool.text:
        return 'Text';
      case PaintTool.image:
        return 'Image';
      case PaintTool.crop:
        return 'Crop';
      case PaintTool.pan:
        return 'Pan / Zoom';
    }
  }
}

/// Built-in vector stamps that can be dropped onto the canvas: cartoon
/// characters and background elements for quick scene mockups, plus the
/// standard storyboard camera-notation marks (pan/tilt/push, eyeline,
/// perspective) used to annotate how a shot moves.
enum StampKind {
  maleCharacter,
  femaleCharacter,
  childCharacter,
  elderlyCharacter,
  seatedCharacter,
  walkingCharacter,
  characterFromBehind,
  headShot,
  crowdGroup,
  building,
  park,
  dialogueBubble,
  cameraPan,
  cameraTilt,
  cameraPush,
  cameraIcon,
  eyeline,
  vanishingPoint,
}

extension StampKindExtension on StampKind {
  String get label {
    switch (this) {
      case StampKind.maleCharacter:
        return 'Male Character';
      case StampKind.femaleCharacter:
        return 'Female Character';
      case StampKind.childCharacter:
        return 'Child';
      case StampKind.elderlyCharacter:
        return 'Elderly';
      case StampKind.seatedCharacter:
        return 'Seated';
      case StampKind.walkingCharacter:
        return 'Walking';
      case StampKind.characterFromBehind:
        return 'From behind (OTS)';
      case StampKind.headShot:
        return 'Head / bust (CU)';
      case StampKind.crowdGroup:
        return 'Crowd';
      case StampKind.building:
        return 'Building';
      case StampKind.park:
        return 'Park';
      case StampKind.dialogueBubble:
        return 'Dialogue';
      case StampKind.cameraPan:
        return 'Pan';
      case StampKind.cameraTilt:
        return 'Tilt';
      case StampKind.cameraPush:
        return 'Push in / zoom';
      case StampKind.cameraIcon:
        return 'Camera';
      case StampKind.eyeline:
        return 'Eyeline';
      case StampKind.vanishingPoint:
        return 'Horizon / vanishing point';
    }
  }

  /// Whether this stamp is camera-notation rather than scene content. The
  /// picker groups the two so the character stamps stay easy to find.
  bool get isCameraNotation {
    switch (this) {
      case StampKind.maleCharacter:
      case StampKind.femaleCharacter:
      case StampKind.childCharacter:
      case StampKind.elderlyCharacter:
      case StampKind.seatedCharacter:
      case StampKind.walkingCharacter:
      case StampKind.characterFromBehind:
      case StampKind.headShot:
      case StampKind.crowdGroup:
      case StampKind.building:
      case StampKind.park:
      case StampKind.dialogueBubble:
        return false;
      case StampKind.cameraPan:
      case StampKind.cameraTilt:
      case StampKind.cameraPush:
      case StampKind.cameraIcon:
      case StampKind.eyeline:
      case StampKind.vanishingPoint:
        return true;
    }
  }

  /// width / height ratio, used to derive height from a chosen width so
  /// stamps resize without distorting.
  double get aspectRatio {
    switch (this) {
      case StampKind.maleCharacter:
      case StampKind.femaleCharacter:
        return 0.5;
      case StampKind.childCharacter:
        return 0.52;
      case StampKind.elderlyCharacter:
        return 0.52;
      case StampKind.seatedCharacter:
        return 0.75;
      case StampKind.walkingCharacter:
        return 0.6;
      case StampKind.characterFromBehind:
        return 0.62;
      case StampKind.headShot:
        return 0.85;
      case StampKind.crowdGroup:
        return 1.7;
      case StampKind.building:
        return 0.8;
      case StampKind.park:
        return 1.5;
      case StampKind.dialogueBubble:
        return 1.6;
      case StampKind.cameraPan:
        return 3.0;
      case StampKind.cameraTilt:
        return 0.4;
      case StampKind.cameraPush:
        return 1.6;
      case StampKind.cameraIcon:
        return 1.5;
      case StampKind.eyeline:
        return 2.6;
      case StampKind.vanishingPoint:
        return 1.6;
    }
  }

  double get defaultWidth {
    switch (this) {
      case StampKind.maleCharacter:
      case StampKind.femaleCharacter:
        return 90;
      // Sized so a child reads as shorter than an adult at default scale
      // (65/0.52 = 125 tall vs the adult's 180) without needing a resize.
      case StampKind.childCharacter:
        return 65;
      case StampKind.elderlyCharacter:
        return 88;
      case StampKind.seatedCharacter:
        return 95;
      case StampKind.walkingCharacter:
        return 100;
      case StampKind.characterFromBehind:
        return 110;
      case StampKind.headShot:
        return 130;
      case StampKind.crowdGroup:
        return 240;
      case StampKind.building:
        return 160;
      case StampKind.park:
        return 220;
      case StampKind.dialogueBubble:
        return 180;
      case StampKind.cameraPan:
        return 240;
      case StampKind.cameraTilt:
        return 80;
      case StampKind.cameraPush:
        return 220;
      case StampKind.cameraIcon:
        return 120;
      case StampKind.eyeline:
        return 220;
      case StampKind.vanishingPoint:
        return 240;
    }
  }
}

/// Shape variants drawn by the shape tools.
enum ShapeKind { line, arrow, rectangle, ellipse }

/// A single drawn element on the paint canvas.
///
/// All coordinates are in *image* space (pixels of the base image), never
/// screen space, so zooming and window resizing are lossless.
sealed class Drawable {
  const Drawable();
}

/// Freehand brush stroke.
class BrushStroke extends Drawable {
  final List<Offset> points;
  final Color color;
  final double strokeWidth;

  const BrushStroke({
    required this.points,
    required this.color,
    required this.strokeWidth,
  });

  BrushStroke copyWith({List<Offset>? points}) {
    return BrushStroke(
      points: points ?? this.points,
      color: color,
      strokeWidth: strokeWidth,
    );
  }
}

/// Freehand eraser stroke. Erases previously drawn elements (not the
/// base image) via BlendMode.clear inside the drawables layer.
class EraseStroke extends Drawable {
  final List<Offset> points;
  final double strokeWidth;

  const EraseStroke({
    required this.points,
    required this.strokeWidth,
  });

  EraseStroke copyWith({List<Offset>? points}) {
    return EraseStroke(
      points: points ?? this.points,
      strokeWidth: strokeWidth,
    );
  }
}

/// Two-point shape: line, arrow, rectangle, or ellipse.
class ShapeDrawable extends Drawable {
  final ShapeKind kind;
  final Offset start;
  final Offset end;
  final Color color;
  final double strokeWidth;

  const ShapeDrawable({
    required this.kind,
    required this.start,
    required this.end,
    required this.color,
    required this.strokeWidth,
  });

  ShapeDrawable copyWith({Offset? start, Offset? end}) {
    return ShapeDrawable(
      kind: kind,
      start: start ?? this.start,
      end: end ?? this.end,
      color: color,
      strokeWidth: strokeWidth,
    );
  }
}

/// A positioned text label.
class TextLabel extends Drawable {
  final String text;
  final Offset position;
  final Color color;
  final double fontSize;

  const TextLabel({
    required this.text,
    required this.position,
    required this.color,
    required this.fontSize,
  });

  TextLabel copyWith({
    String? text,
    Offset? position,
    Color? color,
    double? fontSize,
  }) {
    return TextLabel(
      text: text ?? this.text,
      position: position ?? this.position,
      color: color ?? this.color,
      fontSize: fontSize ?? this.fontSize,
    );
  }

  /// Approximate bounding box used for hit-testing (move/edit gestures).
  Rect get bounds {
    final lines = text.split('\n');
    var maxChars = 0;
    for (final line in lines) {
      if (line.length > maxChars) {
        maxChars = line.length;
      }
    }
    final width = maxChars * fontSize * 0.62;
    final height = lines.length * fontSize * 1.25;
    return Rect.fromLTWH(position.dx, position.dy, width, height);
  }
}

/// A placed vector stamp (cartoon character or scene element). [position]
/// is the top-left corner in image space; [width] drives both size and
/// hit-testing, with height derived from [StampKindExtension.aspectRatio].
class StampDrawable extends Drawable {
  final StampKind kind;
  final Offset position;
  final double width;

  /// Mirrors the stamp horizontally about its own centre. Screen direction
  /// is the whole point of staging a shot — which way a character faces or
  /// an eyeline points decides whether a cut respects the 180-degree line.
  ///
  /// Because the mirror is about the centre, [bounds] is unaffected, so
  /// hit-testing and selection need no special handling.
  final bool flipX;

  const StampDrawable({
    required this.kind,
    required this.position,
    required this.width,
    this.flipX = false,
  });

  double get height => width / kind.aspectRatio;

  Rect get bounds => Rect.fromLTWH(position.dx, position.dy, width, height);

  StampDrawable copyWith({Offset? position, double? width, bool? flipX}) {
    return StampDrawable(
      kind: kind,
      position: position ?? this.position,
      width: width ?? this.width,
      flipX: flipX ?? this.flipX,
    );
  }
}

/// A placed raster image (pasted from clipboard or picked from disk).
/// [position] is the top-left corner in image space; [width]/[height]
/// drive both size and hit-testing.
class ImageDrawable extends Drawable {
  final Image image;
  final Offset position;
  final double width;
  final double height;

  const ImageDrawable({
    required this.image,
    required this.position,
    required this.width,
    required this.height,
  });

  Rect get bounds => Rect.fromLTWH(position.dx, position.dy, width, height);

  ImageDrawable copyWith({Offset? position, double? width, double? height}) {
    return ImageDrawable(
      image: image,
      position: position ?? this.position,
      width: width ?? this.width,
      height: height ?? this.height,
    );
  }
}

/// Wraps a [Drawable] with layer metadata: an optional display name,
/// lock/visibility flags, and an opacity, as shown in the layers panel.
/// Undo/redo snapshot this alongside the drawable so metadata changes stay
/// in sync with the stacking order.
class LayerEntry {
  final Drawable drawable;
  final String? name;
  final bool locked;
  final bool hidden;

  /// 0..1 alpha applied to this layer when painting. Used for tracing over
  /// a reference image and for onion-skinning a neighbouring panel.
  final double opacity;

  const LayerEntry({
    required this.drawable,
    this.name,
    this.locked = false,
    this.hidden = false,
    this.opacity = 1,
  });

  LayerEntry copyWith({
    Drawable? drawable,
    String? name,
    bool clearName = false,
    bool? locked,
    bool? hidden,
    double? opacity,
  }) {
    return LayerEntry(
      drawable: drawable ?? this.drawable,
      name: clearName ? null : (name ?? this.name),
      locked: locked ?? this.locked,
      hidden: hidden ?? this.hidden,
      opacity: opacity ?? this.opacity,
    );
  }
}

/// A drawn table/grid: an outer rectangle subdivided into [rows] x
/// [columns] cells, defined by two drag points like the other shape tools.
class TableDrawable extends Drawable {
  final Offset start;
  final Offset end;
  final int rows;
  final int columns;
  final Color color;
  final double strokeWidth;

  const TableDrawable({
    required this.start,
    required this.end,
    required this.rows,
    required this.columns,
    required this.color,
    required this.strokeWidth,
  });

  TableDrawable copyWith({Offset? start, Offset? end}) {
    return TableDrawable(
      start: start ?? this.start,
      end: end ?? this.end,
      rows: rows,
      columns: columns,
      color: color,
      strokeWidth: strokeWidth,
    );
  }
}
