import 'dart:math' as math;
import 'dart:ui' as ui;

import 'models/composition_guide.dart';

/// Paints composition overlays (thirds, spiral, safe areas, …) on the live
/// canvas.
///
/// Deliberately separate from [PaintRenderer]: the save/crop rasterizer never
/// calls this, so guides can never be baked into the exported image.
class GuidePainter {
  /// Cyan reads clearly over both bright sketches and dark plates.
  static const _guideColor = ui.Color(0xFF29B6F6);

  static void paint(
    ui.Canvas canvas,
    ui.Size size,
    CompositionGuide guide, {
    double opacity = 0.6,
  }) {
    if (guide == CompositionGuide.none || size.isEmpty) {
      return;
    }
    // Keep guide lines a constant visual weight relative to the canvas
    // rather than a fixed pixel width, so they stay usable on both a
    // 1600x900 blank canvas and a small imported still.
    final strokeWidth = math.max(1.0, size.shortestSide / 500);
    final paint = ui.Paint()
      ..color = _guideColor.withValues(alpha: opacity.clamp(0.0, 1.0))
      ..strokeWidth = strokeWidth
      ..style = ui.PaintingStyle.stroke;
    final bounds = ui.Rect.fromLTWH(0, 0, size.width, size.height);

    switch (guide) {
      case CompositionGuide.none:
        return;
      case CompositionGuide.thirds:
        _paintGrid(canvas, bounds, paint, const [1 / 3, 2 / 3]);
      case CompositionGuide.center:
        _paintGrid(canvas, bounds, paint, const [0.5]);
      case CompositionGuide.diagonals:
        canvas.drawLine(bounds.topLeft, bounds.bottomRight, paint);
        canvas.drawLine(bounds.topRight, bounds.bottomLeft, paint);
      case CompositionGuide.goldenSpiral:
        _paintGrid(canvas, bounds, paint, const [0.382, 0.618]);
        _paintSpiral(canvas, bounds, paint);
      case CompositionGuide.goldenTriangles:
        _paintGoldenTriangles(canvas, bounds, paint);
      case CompositionGuide.safeAreas:
        _paintSafeAreas(canvas, bounds, paint);
    }
  }

  /// Vertical + horizontal lines at the given fractional positions.
  static void _paintGrid(
    ui.Canvas canvas,
    ui.Rect b,
    ui.Paint paint,
    List<double> fractions,
  ) {
    for (final fraction in fractions) {
      final x = b.left + b.width * fraction;
      final y = b.top + b.height * fraction;
      canvas.drawLine(ui.Offset(x, b.top), ui.Offset(x, b.bottom), paint);
      canvas.drawLine(ui.Offset(b.left, y), ui.Offset(b.right, y), paint);
    }
  }

  /// Fibonacci spiral built by repeatedly cutting a square off the remaining
  /// rectangle (left, top, right, bottom, repeating) and drawing the quarter
  /// arc inside it. Each arc's end point is the next arc's start point, so
  /// the result is one continuous curve.
  static void _paintSpiral(ui.Canvas canvas, ui.Rect b, ui.Paint paint) {
    const quarterTurn = math.pi / 2;
    // Start angle per cut direction, chosen so consecutive arcs chain.
    const startAngles = <double>[math.pi, math.pi * 1.5, 0, math.pi / 2];

    var rect = b;
    final path = ui.Path();
    for (var i = 0; i < 9; i++) {
      if (rect.width < 1 || rect.height < 1) {
        break;
      }
      final direction = i % 4;
      late final ui.Rect square;
      switch (direction) {
        case 0: // cut a full-height square off the left
          final s = rect.height;
          square = ui.Rect.fromLTWH(rect.left, rect.top, s, s);
          rect = ui.Rect.fromLTRB(rect.left + s, rect.top, rect.right, rect.bottom);
        case 1: // cut a full-width square off the top
          final s = rect.width;
          square = ui.Rect.fromLTWH(rect.left, rect.top, s, s);
          rect = ui.Rect.fromLTRB(rect.left, rect.top + s, rect.right, rect.bottom);
        case 2: // cut a full-height square off the right
          final s = rect.height;
          square = ui.Rect.fromLTWH(rect.right - s, rect.top, s, s);
          rect = ui.Rect.fromLTRB(rect.left, rect.top, rect.right - s, rect.bottom);
        default: // cut a full-width square off the bottom
          final s = rect.width;
          square = ui.Rect.fromLTWH(rect.left, rect.bottom - s, s, s);
          rect = ui.Rect.fromLTRB(rect.left, rect.top, rect.right, rect.bottom - s);
      }

      final radius = square.width;
      if (radius < 1) {
        break;
      }
      final center = switch (direction) {
        0 => square.bottomRight,
        1 => square.bottomLeft,
        2 => square.topLeft,
        _ => square.topRight,
      };
      path.arcTo(
        ui.Rect.fromCircle(center: center, radius: radius),
        startAngles[direction],
        quarterTurn,
        i == 0,
      );
    }
    canvas.drawPath(path, paint);
  }

  /// The main diagonal plus a perpendicular dropped to it from each of the
  /// two opposite corners.
  static void _paintGoldenTriangles(
      ui.Canvas canvas, ui.Rect b, ui.Paint paint) {
    final a = b.topLeft;
    final c = b.bottomRight;
    canvas.drawLine(a, c, paint);
    for (final corner in [b.topRight, b.bottomLeft]) {
      canvas.drawLine(corner, _footOfPerpendicular(a, c, corner), paint);
    }
  }

  /// Closest point to [p] on the infinite line through [a] and [b].
  static ui.Offset _footOfPerpendicular(ui.Offset a, ui.Offset b, ui.Offset p) {
    final d = b - a;
    final lengthSquared = d.dx * d.dx + d.dy * d.dy;
    if (lengthSquared == 0) {
      return a;
    }
    final t = ((p.dx - a.dx) * d.dx + (p.dy - a.dy) * d.dy) / lengthSquared;
    return a + ui.Offset(d.dx * t, d.dy * t);
  }

  /// Broadcast-style action safe (90%) and title safe (80%) boxes.
  static void _paintSafeAreas(ui.Canvas canvas, ui.Rect b, ui.Paint paint) {
    canvas.drawRect(_inset(b, 0.05), paint);
    _drawDashedRect(canvas, _inset(b, 0.10), paint);
  }

  static ui.Rect _inset(ui.Rect b, double fraction) {
    return ui.Rect.fromLTRB(
      b.left + b.width * fraction,
      b.top + b.height * fraction,
      b.right - b.width * fraction,
      b.bottom - b.height * fraction,
    );
  }

  static void _drawDashedRect(ui.Canvas canvas, ui.Rect r, ui.Paint paint) {
    final dash = math.max(4.0, r.width / 60);
    for (final (from, to) in [
      (r.topLeft, r.topRight),
      (r.bottomLeft, r.bottomRight),
      (r.topLeft, r.bottomLeft),
      (r.topRight, r.bottomRight),
    ]) {
      final delta = to - from;
      final length = delta.distance;
      if (length < 1) {
        continue;
      }
      final step = delta / length;
      for (var travelled = 0.0; travelled < length; travelled += dash * 2) {
        final end = math.min(travelled + dash, length);
        canvas.drawLine(
          from + step * travelled,
          from + step * end,
          paint,
        );
      }
    }
  }
}
