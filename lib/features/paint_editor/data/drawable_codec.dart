import 'dart:convert';
import 'dart:ui' as ui;

import '../../../core/native/engine_images.dart';
import 'models/drawable.dart';

/// Serializes the paint editor's layer stack so a drawing stays editable
/// after it is saved.
///
/// Saving only ever produced a flattened PNG before this existed, which
/// meant reopening a panel baked every stamp, arrow, and label into the
/// background pixels. The PNG is still written (it is what the storyboard
/// grid, PDF export, and thumbnails display); this sidecar document carries
/// the vector layers that rebuild the editable session.
///
/// Placed images are embedded as base64 PNG rather than written as separate
/// files so a document is always self-contained — no extra files to keep in
/// sync, back up, or accidentally sweep as orphans.
class DrawableCodec {
  /// Bumped when the on-disk shape changes incompatibly.
  static const currentVersion = 1;

  /// Encodes a full editing session to JSON text.
  ///
  /// [baseImage] is the *unflattened* background the layers sit on (null for
  /// a blank canvas). Keeping it separate from the layers is what stops a
  /// re-save from compounding: the background stays the background while the
  /// layers stay independently editable. It is embedded rather than
  /// referenced so a document is entirely self-contained — nothing else on
  /// disk has to stay alive for it to reopen.
  static Future<String> encodeSession({
    required ui.Size canvasSize,
    required ui.Image? baseImage,
    required List<LayerEntry> layers,
  }) async {
    final encodedLayers = <Map<String, Object?>>[];
    for (final entry in layers) {
      final drawable = await _encodeDrawable(entry.drawable);
      if (drawable == null) {
        continue;
      }
      encodedLayers.add({
        'name': entry.name,
        'locked': entry.locked,
        'hidden': entry.hidden,
        'opacity': entry.opacity,
        'drawable': drawable,
      });
    }
    return jsonEncode({
      'version': currentVersion,
      'canvasWidth': canvasSize.width,
      'canvasHeight': canvasSize.height,
      'baseImage': await _encodeImage(baseImage),
      'layers': encodedLayers,
    });
  }

  /// Decodes a sidecar document. Returns null when the text is not a
  /// document this build understands, so callers fall back to treating the
  /// PNG as a flat base image.
  static Future<PaintSession?> decodeSession(String jsonText) async {
    final Object? raw;
    try {
      raw = jsonDecode(jsonText);
    } catch (_) {
      return null;
    }
    if (raw is! Map<String, Object?>) {
      return null;
    }
    final version = raw['version'];
    if (version is! int || version > currentVersion) {
      return null;
    }
    final width = _toDouble(raw['canvasWidth']);
    final height = _toDouble(raw['canvasHeight']);
    if (width == null || height == null || width <= 0 || height <= 0) {
      return null;
    }

    final layers = <LayerEntry>[];
    final rawLayers = raw['layers'];
    if (rawLayers is List) {
      for (final rawLayer in rawLayers) {
        if (rawLayer is! Map<String, Object?>) {
          continue;
        }
        final drawable = await _decodeDrawable(rawLayer['drawable']);
        if (drawable == null) {
          continue;
        }
        layers.add(
          LayerEntry(
            drawable: drawable,
            name: rawLayer['name'] as String?,
            locked: rawLayer['locked'] == true,
            hidden: rawLayer['hidden'] == true,
            opacity: (_toDouble(rawLayer['opacity']) ?? 1).clamp(0.0, 1.0),
          ),
        );
      }
    }

    return PaintSession(
      canvasSize: ui.Size(width, height),
      baseImage: await _decodeImage(raw['baseImage']),
      layers: layers,
    );
  }

  // --- images ------------------------------------------------------------

  static Future<String?> _encodeImage(ui.Image? image) async {
    if (image == null) {
      return null;
    }
    final bytes = await encodePaintImage(image);
    if (bytes == null) {
      return null;
    }
    return base64Encode(bytes);
  }

  static Future<ui.Image?> _decodeImage(Object? raw) async {
    if (raw is! String || raw.isEmpty) {
      return null;
    }
    try {
      final codec = await ui.instantiateImageCodec(base64Decode(raw));
      final frame = await codec.getNextFrame();
      return frame.image;
    } catch (_) {
      return null;
    }
  }

  // --- drawables ---------------------------------------------------------

  static Future<Map<String, Object?>?> _encodeDrawable(
      Drawable drawable) async {
    switch (drawable) {
      case BrushStroke():
        return {
          'type': 'brush',
          'points': _encodePoints(drawable.points),
          'color': drawable.color.toARGB32(),
          'strokeWidth': drawable.strokeWidth,
        };
      case EraseStroke():
        return {
          'type': 'erase',
          'points': _encodePoints(drawable.points),
          'strokeWidth': drawable.strokeWidth,
        };
      case ShapeDrawable():
        return {
          'type': 'shape',
          'kind': drawable.kind.name,
          'start': _encodeOffset(drawable.start),
          'end': _encodeOffset(drawable.end),
          'color': drawable.color.toARGB32(),
          'strokeWidth': drawable.strokeWidth,
        };
      case TextLabel():
        return {
          'type': 'text',
          'text': drawable.text,
          'position': _encodeOffset(drawable.position),
          'color': drawable.color.toARGB32(),
          'fontSize': drawable.fontSize,
        };
      case StampDrawable():
        return {
          'type': 'stamp',
          'kind': drawable.kind.name,
          'position': _encodeOffset(drawable.position),
          'width': drawable.width,
          'flipX': drawable.flipX,
        };
      case TableDrawable():
        return {
          'type': 'table',
          'start': _encodeOffset(drawable.start),
          'end': _encodeOffset(drawable.end),
          'rows': drawable.rows,
          'columns': drawable.columns,
          'color': drawable.color.toARGB32(),
          'strokeWidth': drawable.strokeWidth,
        };
      case ImageDrawable():
        final png = await _encodeImage(drawable.image);
        if (png == null) {
          return null;
        }
        return {
          'type': 'image',
          'png': png,
          'position': _encodeOffset(drawable.position),
          'width': drawable.width,
          'height': drawable.height,
        };
    }
  }

  static Future<Drawable?> _decodeDrawable(Object? raw) async {
    if (raw is! Map<String, Object?>) {
      return null;
    }
    switch (raw['type']) {
      case 'brush':
        return BrushStroke(
          points: _decodePoints(raw['points']),
          color: _decodeColor(raw['color']),
          strokeWidth: _toDouble(raw['strokeWidth']) ?? 4,
        );
      case 'erase':
        return EraseStroke(
          points: _decodePoints(raw['points']),
          strokeWidth: _toDouble(raw['strokeWidth']) ?? 12,
        );
      case 'shape':
        final kind = _enumByName(ShapeKind.values, raw['kind']);
        if (kind == null) {
          return null;
        }
        return ShapeDrawable(
          kind: kind,
          start: _decodeOffset(raw['start']),
          end: _decodeOffset(raw['end']),
          color: _decodeColor(raw['color']),
          strokeWidth: _toDouble(raw['strokeWidth']) ?? 4,
        );
      case 'text':
        return TextLabel(
          text: (raw['text'] as String?) ?? '',
          position: _decodeOffset(raw['position']),
          color: _decodeColor(raw['color']),
          fontSize: _toDouble(raw['fontSize']) ?? 32,
        );
      case 'stamp':
        final kind = _enumByName(StampKind.values, raw['kind']);
        if (kind == null) {
          return null;
        }
        return StampDrawable(
          kind: kind,
          position: _decodeOffset(raw['position']),
          width: _toDouble(raw['width']) ?? kind.defaultWidth,
          // Absent in documents written before flip existed — those stamps
          // were all unflipped, so the default is correct.
          flipX: raw['flipX'] == true,
        );
      case 'table':
        return TableDrawable(
          start: _decodeOffset(raw['start']),
          end: _decodeOffset(raw['end']),
          rows: (raw['rows'] as int?) ?? 3,
          columns: (raw['columns'] as int?) ?? 3,
          color: _decodeColor(raw['color']),
          strokeWidth: _toDouble(raw['strokeWidth']) ?? 4,
        );
      case 'image':
        final image = await _decodeImage(raw['png']);
        if (image == null) {
          return null;
        }
        return ImageDrawable(
          image: image,
          position: _decodeOffset(raw['position']),
          width: _toDouble(raw['width']) ?? image.width.toDouble(),
          height: _toDouble(raw['height']) ?? image.height.toDouble(),
        );
      default:
        return null;
    }
  }

  // --- primitives --------------------------------------------------------

  static List<List<double>> _encodePoints(List<ui.Offset> points) =>
      [for (final point in points) [point.dx, point.dy]];

  static List<ui.Offset> _decodePoints(Object? raw) {
    if (raw is! List) {
      return const [];
    }
    final points = <ui.Offset>[];
    for (final entry in raw) {
      if (entry is List && entry.length >= 2) {
        final dx = _toDouble(entry[0]);
        final dy = _toDouble(entry[1]);
        if (dx != null && dy != null) {
          points.add(ui.Offset(dx, dy));
        }
      }
    }
    return points;
  }

  static List<double> _encodeOffset(ui.Offset offset) => [offset.dx, offset.dy];

  static ui.Offset _decodeOffset(Object? raw) {
    if (raw is List && raw.length >= 2) {
      return ui.Offset(_toDouble(raw[0]) ?? 0, _toDouble(raw[1]) ?? 0);
    }
    return ui.Offset.zero;
  }

  static ui.Color _decodeColor(Object? raw) =>
      ui.Color(raw is int ? raw : 0xFFF44336);

  static double? _toDouble(Object? raw) {
    if (raw is num) {
      return raw.toDouble();
    }
    return null;
  }

  static T? _enumByName<T extends Enum>(List<T> values, Object? name) {
    if (name is! String) {
      return null;
    }
    for (final value in values) {
      if (value.name == name) {
        return value;
      }
    }
    return null;
  }
}

/// A decoded editing session: the canvas size, the original (unflattened)
/// background, and the editable layers.
class PaintSession {
  final ui.Size canvasSize;
  final ui.Image? baseImage;
  final List<LayerEntry> layers;

  const PaintSession({
    required this.canvasSize,
    required this.baseImage,
    required this.layers,
  });
}
