import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../core/native/engine_images.dart';
import 'models/drawable.dart';

/// Shared drawing routines used by both the live canvas painter and the
/// save/crop rasterizer, so what you see is exactly what gets saved.
class PaintRenderer {
  /// Paints the base image (if any) and all drawables onto [canvas].
  ///
  /// Eraser strokes only affect drawables: everything above the base image
  /// is painted inside a saveLayer where erase strokes punch holes with
  /// BlendMode.clear.
  static void paintAll(
    ui.Canvas canvas,
    ui.Size size, {
    ui.Image? baseImage,
    required List<LayerEntry> drawables,
    Drawable? inProgress,
  }) {
    // Base fill: white for blank canvases and image letterboxing.
    canvas.drawRect(
      ui.Rect.fromLTWH(0, 0, size.width, size.height),
      ui.Paint()..color = const ui.Color(0xFFFFFFFF),
    );
    if (baseImage != null) {
      canvas.drawImage(baseImage, ui.Offset.zero, ui.Paint());
    }

    final layerBounds = ui.Rect.fromLTWH(0, 0, size.width, size.height);
    canvas.saveLayer(layerBounds, ui.Paint());
    for (final entry in drawables) {
      if (entry.hidden) {
        continue;
      }
      final opacity = entry.opacity.clamp(0.0, 1.0);
      if (opacity >= 1 || entry.drawable is EraseStroke) {
        // Erase strokes must stay in the shared layer: isolating them would
        // scope BlendMode.clear to their own layer and erase nothing.
        _paintDrawable(canvas, entry.drawable);
        continue;
      }
      if (opacity <= 0) {
        continue;
      }
      canvas.saveLayer(
        layerBounds,
        ui.Paint()..color = ui.Color.fromRGBO(0, 0, 0, opacity),
      );
      _paintDrawable(canvas, entry.drawable);
      canvas.restore();
    }
    if (inProgress != null) {
      _paintDrawable(canvas, inProgress);
    }
    canvas.restore();
  }

  static void _paintDrawable(ui.Canvas canvas, Drawable drawable) {
    switch (drawable) {
      case BrushStroke():
        _paintPolyline(
          canvas,
          drawable.points,
          ui.Paint()
            ..color = drawable.color
            ..strokeWidth = drawable.strokeWidth
            ..strokeCap = ui.StrokeCap.round
            ..strokeJoin = ui.StrokeJoin.round
            ..style = ui.PaintingStyle.stroke,
        );
      case EraseStroke():
        _paintPolyline(
          canvas,
          drawable.points,
          ui.Paint()
            ..blendMode = ui.BlendMode.clear
            ..strokeWidth = drawable.strokeWidth
            ..strokeCap = ui.StrokeCap.round
            ..strokeJoin = ui.StrokeJoin.round
            ..style = ui.PaintingStyle.stroke,
        );
      case ShapeDrawable():
        _paintShape(canvas, drawable);
      case TextLabel():
        _paintText(canvas, drawable);
      case StampDrawable():
        _paintStamp(canvas, drawable);
      case ImageDrawable():
        _paintImage(canvas, drawable);
      case TableDrawable():
        _paintTable(canvas, drawable);
    }
  }

  static void _paintPolyline(
      ui.Canvas canvas, List<ui.Offset> points, ui.Paint paint) {
    if (points.isEmpty) {
      return;
    }
    if (points.length == 1) {
      canvas.drawPoints(ui.PointMode.points, points, paint);
      return;
    }
    final path = ui.Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      path.lineTo(point.dx, point.dy);
    }
    canvas.drawPath(path, paint);
  }

  static void _paintShape(ui.Canvas canvas, ShapeDrawable shape) {
    final paint = ui.Paint()
      ..color = shape.color
      ..strokeWidth = shape.strokeWidth
      ..strokeCap = ui.StrokeCap.round
      ..style = ui.PaintingStyle.stroke;

    switch (shape.kind) {
      case ShapeKind.line:
        canvas.drawLine(shape.start, shape.end, paint);
      case ShapeKind.arrow:
        canvas.drawLine(shape.start, shape.end, paint);
        _paintArrowHead(canvas, shape, paint);
      case ShapeKind.rectangle:
        canvas.drawRect(ui.Rect.fromPoints(shape.start, shape.end), paint);
      case ShapeKind.ellipse:
        canvas.drawOval(ui.Rect.fromPoints(shape.start, shape.end), paint);
    }
  }

  static void _paintArrowHead(
      ui.Canvas canvas, ShapeDrawable shape, ui.Paint paint) {
    final direction = shape.end - shape.start;
    if (direction.distance < 1) {
      return;
    }
    final angle = math.atan2(direction.dy, direction.dx);
    final headLength = math.max(12.0, shape.strokeWidth * 4);
    const headAngle = math.pi / 7;

    final left = shape.end -
        ui.Offset(
          headLength * math.cos(angle - headAngle),
          headLength * math.sin(angle - headAngle),
        );
    final right = shape.end -
        ui.Offset(
          headLength * math.cos(angle + headAngle),
          headLength * math.sin(angle + headAngle),
        );
    canvas.drawLine(shape.end, left, paint);
    canvas.drawLine(shape.end, right, paint);
  }

  static void _paintText(ui.Canvas canvas, TextLabel label) {
    final painter = TextPainter(
      text: TextSpan(
        text: label.text,
        style: TextStyle(
          color: label.color,
          fontSize: label.fontSize,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, label.position);
  }

  static void _paintStamp(ui.Canvas canvas, StampDrawable stamp) {
    final bounds = stamp.bounds;
    if (!stamp.flipX) {
      _paintStampShape(canvas, stamp.kind, bounds);
      return;
    }
    // Mirror about the stamp's own centre so its bounds are unchanged.
    canvas.save();
    canvas.translate(bounds.center.dx, bounds.center.dy);
    canvas.scale(-1, 1);
    canvas.translate(-bounds.center.dx, -bounds.center.dy);
    _paintStampShape(canvas, stamp.kind, bounds);
    canvas.restore();
  }

  static void _paintStampShape(
      ui.Canvas canvas, StampKind kind, ui.Rect bounds) {
    switch (kind) {
      case StampKind.maleCharacter:
        _paintCharacter(canvas, bounds, isMale: true);
      case StampKind.femaleCharacter:
        _paintCharacter(canvas, bounds, isMale: false);
      case StampKind.childCharacter:
        _paintChild(canvas, bounds);
      case StampKind.elderlyCharacter:
        _paintElderly(canvas, bounds);
      case StampKind.seatedCharacter:
        _paintSeated(canvas, bounds);
      case StampKind.walkingCharacter:
        _paintWalking(canvas, bounds);
      case StampKind.characterFromBehind:
        _paintFromBehind(canvas, bounds);
      case StampKind.headShot:
        _paintHeadShot(canvas, bounds);
      case StampKind.crowdGroup:
        _paintCrowd(canvas, bounds);
      case StampKind.building:
        _paintBuilding(canvas, bounds);
      case StampKind.park:
        _paintPark(canvas, bounds);
      case StampKind.dialogueBubble:
        _paintDialogueBubble(canvas, bounds);
      case StampKind.cameraPan:
        _paintCameraPan(canvas, bounds);
      case StampKind.cameraTilt:
        _paintCameraTilt(canvas, bounds);
      case StampKind.cameraPush:
        _paintCameraPush(canvas, bounds);
      case StampKind.cameraIcon:
        _paintCameraIcon(canvas, bounds);
      case StampKind.eyeline:
        _paintEyeline(canvas, bounds);
      case StampKind.vanishingPoint:
        _paintVanishingPoint(canvas, bounds);
    }
  }

  // --- camera notation ---------------------------------------------------

  /// Camera marks are drawn in the conventional storyboard red so they read
  /// as direction rather than as part of the sketch.
  static const _notationColor = ui.Color(0xFFD32F2F);

  static ui.Paint _notationStroke(ui.Rect b, {double weight = 0.02}) {
    return ui.Paint()
      ..color = _notationColor
      ..strokeWidth = math.max(2.0, b.shortestSide * weight)
      ..strokeCap = ui.StrokeCap.round
      ..strokeJoin = ui.StrokeJoin.round
      ..style = ui.PaintingStyle.stroke;
  }

  /// Open arrowhead at [tip], opening back along [angle] (radians).
  static void _paintHead(
    ui.Canvas canvas,
    ui.Offset tip,
    double angle,
    double length,
    ui.Paint paint,
  ) {
    const spread = math.pi / 7;
    canvas.drawLine(
      tip,
      tip - ui.Offset(length * math.cos(angle - spread),
          length * math.sin(angle - spread)),
      paint,
    );
    canvas.drawLine(
      tip,
      tip - ui.Offset(length * math.cos(angle + spread),
          length * math.sin(angle + spread)),
      paint,
    );
  }

  static void _paintCameraPan(ui.Canvas canvas, ui.Rect b) {
    final paint = _notationStroke(b, weight: 0.06);
    final y = b.center.dy;
    final inset = b.width * 0.08;
    final left = ui.Offset(b.left + inset, y);
    final right = ui.Offset(b.right - inset, y);
    final head = math.max(10.0, b.height * 0.4);
    canvas.drawLine(left, right, paint);
    _paintHead(canvas, left, math.pi, head, paint);
    _paintHead(canvas, right, 0, head, paint);
  }

  static void _paintCameraTilt(ui.Canvas canvas, ui.Rect b) {
    final paint = _notationStroke(b, weight: 0.06);
    final x = b.center.dx;
    final inset = b.height * 0.08;
    final top = ui.Offset(x, b.top + inset);
    final bottom = ui.Offset(x, b.bottom - inset);
    final head = math.max(10.0, b.width * 0.4);
    canvas.drawLine(top, bottom, paint);
    _paintHead(canvas, top, -math.pi / 2, head, paint);
    _paintHead(canvas, bottom, math.pi / 2, head, paint);
  }

  /// Nested frames with inward corner arrows — the standard "push in" /
  /// zoom mark.
  static void _paintCameraPush(ui.Canvas canvas, ui.Rect b) {
    final paint = _notationStroke(b, weight: 0.02);
    final inner = ui.Rect.fromCenter(
      center: b.center,
      width: b.width * 0.46,
      height: b.height * 0.46,
    );
    canvas.drawRect(b, paint);
    canvas.drawRect(inner, paint);
    final head = math.max(8.0, b.shortestSide * 0.09);
    for (final (from, to) in [
      (b.topLeft, inner.topLeft),
      (b.topRight, inner.topRight),
      (b.bottomLeft, inner.bottomLeft),
      (b.bottomRight, inner.bottomRight),
    ]) {
      canvas.drawLine(from, to, paint);
      final delta = to - from;
      _paintHead(canvas, to, math.atan2(delta.dy, delta.dx), head, paint);
    }
  }

  static void _paintCameraIcon(ui.Canvas canvas, ui.Rect b) {
    final stroke = _notationStroke(b, weight: 0.035);
    final fill = ui.Paint()..color = _notationColor.withValues(alpha: 0.12);

    final body = ui.Rect.fromLTRB(
      b.left,
      b.top + b.height * 0.28,
      b.right - b.width * 0.22,
      b.bottom,
    );
    final rrect =
        ui.RRect.fromRectAndRadius(body, ui.Radius.circular(b.width * 0.04));
    canvas.drawRRect(rrect, fill);
    canvas.drawRRect(rrect, stroke);

    // Viewfinder bump.
    final bump = ui.Rect.fromLTRB(
      body.left + body.width * 0.18,
      b.top + b.height * 0.1,
      body.left + body.width * 0.48,
      body.top,
    );
    canvas.drawRect(bump, stroke);

    // Lens barrel projecting to the right.
    final lens = ui.Path()
      ..moveTo(body.right, body.top + body.height * 0.3)
      ..lineTo(b.right, body.top + body.height * 0.12)
      ..lineTo(b.right, body.bottom - body.height * 0.12)
      ..lineTo(body.right, body.bottom - body.height * 0.3)
      ..close();
    canvas.drawPath(lens, stroke);
  }

  /// A sight line from an eye to what the subject is looking at.
  static void _paintEyeline(ui.Canvas canvas, ui.Rect b) {
    final paint = _notationStroke(b, weight: 0.05);
    final eyeWidth = b.width * 0.16;
    final eyeCenter = ui.Offset(b.left + eyeWidth * 0.6, b.center.dy);

    final eye = ui.Path()
      ..moveTo(eyeCenter.dx - eyeWidth * 0.6, eyeCenter.dy)
      ..quadraticBezierTo(eyeCenter.dx, eyeCenter.dy - b.height * 0.45,
          eyeCenter.dx + eyeWidth * 0.6, eyeCenter.dy)
      ..quadraticBezierTo(eyeCenter.dx, eyeCenter.dy + b.height * 0.45,
          eyeCenter.dx - eyeWidth * 0.6, eyeCenter.dy)
      ..close();
    canvas.drawPath(eye, paint);
    canvas.drawCircle(
      eyeCenter,
      math.max(2.0, b.height * 0.12),
      ui.Paint()..color = _notationColor,
    );

    // Dashed sight line to the arrow tip.
    final startX = eyeCenter.dx + eyeWidth;
    final endX = b.right - b.width * 0.06;
    final dash = math.max(6.0, b.width * 0.04);
    for (var x = startX; x < endX; x += dash * 2) {
      canvas.drawLine(
        ui.Offset(x, b.center.dy),
        ui.Offset(math.min(x + dash, endX), b.center.dy),
        paint,
      );
    }
    _paintHead(canvas, ui.Offset(endX, b.center.dy), 0,
        math.max(10.0, b.height * 0.3), paint);
  }

  /// Horizon line with converging perspective lines through a marked
  /// vanishing point.
  static void _paintVanishingPoint(ui.Canvas canvas, ui.Rect b) {
    final paint = _notationStroke(b, weight: 0.015);
    final horizonY = b.top + b.height * 0.42;
    canvas.drawLine(
      ui.Offset(b.left, horizonY),
      ui.Offset(b.right, horizonY),
      paint,
    );

    final vanishing = ui.Offset(b.left + b.width * 0.62, horizonY);
    for (final target in [
      b.bottomLeft,
      b.bottomRight,
      ui.Offset(b.left, b.top + b.height * 0.08),
      ui.Offset(b.right, b.top + b.height * 0.08),
    ]) {
      canvas.drawLine(vanishing, target, paint);
    }
    canvas.drawCircle(
      vanishing,
      math.max(3.0, b.shortestSide * 0.05),
      ui.Paint()..color = _notationColor,
    );
  }

  static void _paintCharacter(ui.Canvas canvas, ui.Rect b,
      {required bool isMale}) {
    final skin = ui.Paint()..color = const ui.Color(0xFFF1C27D);
    final hair = ui.Paint()
      ..color = isMale ? const ui.Color(0xFF3E2723) : const ui.Color(0xFF4E342E);
    final outfit = ui.Paint()
      ..color = isMale ? const ui.Color(0xFF2196F3) : const ui.Color(0xFFE91E63);
    final legs = ui.Paint()
      ..color = isMale ? const ui.Color(0xFF37474F) : const ui.Color(0xFFE91E63);

    final headRadius = b.width * 0.24;
    final headCenter = ui.Offset(b.center.dx, b.top + headRadius + b.height * 0.02);

    // Body / outfit.
    if (isMale) {
      final torso = ui.Rect.fromLTRB(
        b.left + b.width * 0.18,
        headCenter.dy + headRadius * 0.7,
        b.right - b.width * 0.18,
        b.top + b.height * 0.72,
      );
      canvas.drawRRect(
        ui.RRect.fromRectAndRadius(torso, ui.Radius.circular(b.width * 0.08)),
        outfit,
      );
    } else {
      final skirt = ui.Path()
        ..moveTo(b.left + b.width * 0.28, headCenter.dy + headRadius * 0.7)
        ..lineTo(b.right - b.width * 0.28, headCenter.dy + headRadius * 0.7)
        ..lineTo(b.right - b.width * 0.08, b.top + b.height * 0.72)
        ..lineTo(b.left + b.width * 0.08, b.top + b.height * 0.72)
        ..close();
      canvas.drawPath(skirt, outfit);
    }

    // Legs.
    final legWidth = b.width * 0.16;
    final legTop = b.top + b.height * 0.72;
    canvas.drawRect(
      ui.Rect.fromLTWH(b.center.dx - legWidth - 2, legTop, legWidth, b.bottom - legTop),
      legs,
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(b.center.dx + 2, legTop, legWidth, b.bottom - legTop),
      legs,
    );

    // Head + hair.
    canvas.drawCircle(headCenter, headRadius, skin);
    if (isMale) {
      final hairPath = ui.Path()
        ..addArc(
          ui.Rect.fromCircle(center: headCenter, radius: headRadius * 1.05),
          math.pi,
          math.pi,
        );
      canvas.drawPath(hairPath, hair);
    } else {
      canvas.drawOval(
        ui.Rect.fromCenter(
          center: ui.Offset(headCenter.dx, headCenter.dy + headRadius * 0.3),
          width: headRadius * 2.5,
          height: headRadius * 2.6,
        ),
        hair,
      );
      canvas.drawCircle(headCenter, headRadius, skin);
    }

    // Simple face.
    final facePaint = ui.Paint()..color = const ui.Color(0xFF3E2723);
    canvas.drawCircle(
      headCenter + ui.Offset(-headRadius * 0.35, -headRadius * 0.1),
      headRadius * 0.08,
      facePaint,
    );
    canvas.drawCircle(
      headCenter + ui.Offset(headRadius * 0.35, -headRadius * 0.1),
      headRadius * 0.08,
      facePaint,
    );
  }

  // --- additional figures -------------------------------------------------

  static const _skin = ui.Color(0xFFF1C27D);
  static const _darkHair = ui.Color(0xFF3E2723);
  static const _greyHair = ui.Color(0xFF9E9E9E);
  static const _eyeInk = ui.Color(0xFF3E2723);

  /// Two dots for eyes, sized to the head.
  static void _paintEyes(
      ui.Canvas canvas, ui.Offset headCenter, double headRadius) {
    final paint = ui.Paint()..color = _eyeInk;
    for (final side in [-1.0, 1.0]) {
      canvas.drawCircle(
        headCenter + ui.Offset(headRadius * 0.35 * side, -headRadius * 0.1),
        headRadius * 0.08,
        paint,
      );
    }
  }

  /// Child: same construction as the adult but with a deliberately larger
  /// head-to-body ratio, which is what actually reads as "young" at
  /// storyboard scale rather than just being a smaller adult.
  static void _paintChild(ui.Canvas canvas, ui.Rect b) {
    final outfit = ui.Paint()..color = const ui.Color(0xFF43A047);
    final legs = ui.Paint()..color = const ui.Color(0xFF5D4037);

    final headRadius = b.width * 0.32;
    final headCenter =
        ui.Offset(b.center.dx, b.top + headRadius + b.height * 0.02);

    final torso = ui.Rect.fromLTRB(
      b.left + b.width * 0.2,
      headCenter.dy + headRadius * 0.75,
      b.right - b.width * 0.2,
      b.top + b.height * 0.7,
    );
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(torso, ui.Radius.circular(b.width * 0.1)),
      outfit,
    );

    final legWidth = b.width * 0.15;
    final legTop = torso.bottom;
    for (final side in [-1.0, 1.0]) {
      canvas.drawRect(
        ui.Rect.fromLTWH(
          b.center.dx + (side < 0 ? -legWidth - 2 : 2),
          legTop,
          legWidth,
          b.bottom - legTop,
        ),
        legs,
      );
    }

    canvas.drawCircle(headCenter, headRadius, ui.Paint()..color = _skin);
    final hair = ui.Path()
      ..addArc(
        ui.Rect.fromCircle(center: headCenter, radius: headRadius * 1.02),
        math.pi,
        math.pi,
      );
    canvas.drawPath(hair, ui.Paint()..color = _darkHair);
    _paintEyes(canvas, headCenter, headRadius);
  }

  /// Elderly: stooped torso and a walking cane.
  static void _paintElderly(ui.Canvas canvas, ui.Rect b) {
    final outfit = ui.Paint()..color = const ui.Color(0xFF6D4C41);
    final legs = ui.Paint()..color = const ui.Color(0xFF455A64);
    final cane = ui.Paint()
      ..color = const ui.Color(0xFF4E342E)
      ..strokeWidth = math.max(2, b.width * 0.045)
      ..strokeCap = ui.StrokeCap.round
      ..style = ui.PaintingStyle.stroke;

    final headRadius = b.width * 0.23;
    // Offset left of centre so the figure reads as leaning forward.
    final headCenter = ui.Offset(
      b.center.dx - b.width * 0.08,
      b.top + headRadius + b.height * 0.02,
    );

    final torso = ui.Path()
      ..moveTo(headCenter.dx - b.width * 0.2, headCenter.dy + headRadius * 0.7)
      ..lineTo(headCenter.dx + b.width * 0.22, headCenter.dy + headRadius * 0.8)
      ..lineTo(b.center.dx + b.width * 0.2, b.top + b.height * 0.7)
      ..lineTo(b.center.dx - b.width * 0.18, b.top + b.height * 0.7)
      ..close();
    canvas.drawPath(torso, outfit);

    final legWidth = b.width * 0.15;
    final legTop = b.top + b.height * 0.7;
    for (final side in [-1.0, 1.0]) {
      canvas.drawRect(
        ui.Rect.fromLTWH(
          b.center.dx + (side < 0 ? -legWidth - 2 : 2),
          legTop,
          legWidth,
          b.bottom - legTop,
        ),
        legs,
      );
    }

    canvas.drawLine(
      ui.Offset(b.right - b.width * 0.1, headCenter.dy + headRadius),
      ui.Offset(b.right - b.width * 0.1, b.bottom),
      cane,
    );

    canvas.drawCircle(headCenter, headRadius, ui.Paint()..color = _skin);
    final hair = ui.Path()
      ..addArc(
        ui.Rect.fromCircle(center: headCenter, radius: headRadius * 1.05),
        math.pi,
        math.pi,
      );
    canvas.drawPath(hair, ui.Paint()..color = _greyHair);
    _paintEyes(canvas, headCenter, headRadius);
  }

  /// Seated figure in profile — the staging for dialogue, tables, vehicles.
  static void _paintSeated(ui.Canvas canvas, ui.Rect b) {
    final outfit = ui.Paint()..color = const ui.Color(0xFF1E88E5);
    final legs = ui.Paint()..color = const ui.Color(0xFF37474F);
    final arm = ui.Paint()
      ..color = _skin
      ..strokeWidth = math.max(2.5, b.width * 0.07)
      ..strokeCap = ui.StrokeCap.round
      ..style = ui.PaintingStyle.stroke;

    final headRadius = b.width * 0.17;
    final headCenter = ui.Offset(
      b.left + b.width * 0.30,
      b.top + headRadius + b.height * 0.03,
    );

    final torso = ui.Rect.fromLTRB(
      headCenter.dx - b.width * 0.13,
      headCenter.dy + headRadius * 0.75,
      headCenter.dx + b.width * 0.15,
      b.top + b.height * 0.60,
    );
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(torso, ui.Radius.circular(b.width * 0.05)),
      outfit,
    );

    // Thigh forward, then shin down — the L that reads as "sitting". Kept
    // slimmer than the torso so the figure doesn't read as a solid block.
    final thigh = ui.Rect.fromLTRB(
      torso.left,
      torso.bottom,
      b.right - b.width * 0.14,
      torso.bottom + b.height * 0.13,
    );
    canvas.drawRect(thigh, legs);
    canvas.drawRect(
      ui.Rect.fromLTRB(
        thigh.right - b.width * 0.13,
        thigh.bottom,
        thigh.right,
        b.bottom,
      ),
      legs,
    );

    // Arm resting forward onto the thigh.
    canvas.drawLine(
      ui.Offset(torso.right, torso.top + torso.height * 0.25),
      ui.Offset(thigh.right - b.width * 0.08, thigh.top - b.height * 0.01),
      arm,
    );

    canvas.drawCircle(headCenter, headRadius, ui.Paint()..color = _skin);
    final hair = ui.Path()
      ..addArc(
        ui.Rect.fromCircle(center: headCenter, radius: headRadius * 1.05),
        math.pi,
        math.pi,
      );
    canvas.drawPath(hair, ui.Paint()..color = _darkHair);
    _paintEyes(canvas, headCenter, headRadius);
  }

  /// Mid-stride figure: splayed legs and swung arms imply travel direction.
  static void _paintWalking(ui.Canvas canvas, ui.Rect b) {
    final outfit = ui.Paint()..color = const ui.Color(0xFF7B1FA2);
    final limb = ui.Paint()
      ..color = const ui.Color(0xFF37474F)
      ..strokeWidth = math.max(3, b.width * 0.1)
      ..strokeCap = ui.StrokeCap.round
      ..style = ui.PaintingStyle.stroke;
    final arm = ui.Paint()
      ..color = _skin
      ..strokeWidth = math.max(2.5, b.width * 0.08)
      ..strokeCap = ui.StrokeCap.round
      ..style = ui.PaintingStyle.stroke;

    final headRadius = b.width * 0.16;
    final headCenter =
        ui.Offset(b.center.dx, b.top + headRadius + b.height * 0.02);

    final torsoTop = headCenter.dy + headRadius * 0.7;
    final hipY = b.top + b.height * 0.58;
    final torso = ui.Rect.fromLTRB(
      b.center.dx - b.width * 0.15,
      torsoTop,
      b.center.dx + b.width * 0.15,
      hipY,
    );
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(torso, ui.Radius.circular(b.width * 0.06)),
      outfit,
    );

    // Legs splayed forward/back from the hip.
    canvas.drawLine(ui.Offset(b.center.dx, hipY),
        ui.Offset(b.right - b.width * 0.12, b.bottom), limb);
    canvas.drawLine(ui.Offset(b.center.dx, hipY),
        ui.Offset(b.left + b.width * 0.12, b.bottom), limb);

    // Arms hang from the shoulder *edges*, not a shared centre point, and
    // swing by different amounts — symmetric arms off one origin read as
    // wings rather than as a walk cycle.
    final shoulderY = torsoTop + (hipY - torsoTop) * 0.15;
    canvas.drawLine(
      ui.Offset(torso.left, shoulderY),
      ui.Offset(b.left + b.width * 0.10, shoulderY + b.height * 0.22),
      arm,
    );
    canvas.drawLine(
      ui.Offset(torso.right, shoulderY),
      ui.Offset(b.right - b.width * 0.14, shoulderY + b.height * 0.14),
      arm,
    );

    canvas.drawCircle(headCenter, headRadius, ui.Paint()..color = _skin);
    final hair = ui.Path()
      ..addArc(
        ui.Rect.fromCircle(center: headCenter, radius: headRadius * 1.05),
        math.pi,
        math.pi,
      );
    canvas.drawPath(hair, ui.Paint()..color = _darkHair);
    _paintEyes(canvas, headCenter, headRadius);
  }

  /// Back of a head and shoulders — the near-camera figure in an
  /// over-the-shoulder setup. Deliberately faceless.
  static void _paintFromBehind(ui.Canvas canvas, ui.Rect b) {
    final hair = ui.Paint()..color = _darkHair;
    final coat = ui.Paint()..color = const ui.Color(0xFF546E7A);

    final headRadius = b.width * 0.26;
    final headCenter =
        ui.Offset(b.center.dx, b.top + headRadius + b.height * 0.03);

    // Shoulders as a wide dome filling the lower portion of the frame.
    final shoulders = ui.Rect.fromLTRB(
      b.left,
      headCenter.dy + headRadius * 0.5,
      b.right,
      b.bottom + b.height * 0.5,
    );
    canvas.drawArc(shoulders, math.pi, math.pi, true, coat);

    canvas.drawCircle(headCenter, headRadius, hair);
    // Neck.
    canvas.drawRect(
      ui.Rect.fromLTRB(
        headCenter.dx - headRadius * 0.35,
        headCenter.dy + headRadius * 0.7,
        headCenter.dx + headRadius * 0.35,
        headCenter.dy + headRadius * 1.3,
      ),
      ui.Paint()..color = _skin,
    );
  }

  /// Head and shoulders for close-up framing, where a full-body figure
  /// tells you nothing about the shot.
  static void _paintHeadShot(ui.Canvas canvas, ui.Rect b) {
    final coat = ui.Paint()..color = const ui.Color(0xFF00897B);

    final headRadius = b.width * 0.28;
    final headCenter =
        ui.Offset(b.center.dx, b.top + headRadius + b.height * 0.06);

    final shoulders = ui.Rect.fromLTRB(
      b.left + b.width * 0.04,
      headCenter.dy + headRadius * 0.85,
      b.right - b.width * 0.04,
      b.bottom + b.height * 0.7,
    );
    canvas.drawArc(shoulders, math.pi, math.pi, true, coat);

    canvas.drawRect(
      ui.Rect.fromLTRB(
        headCenter.dx - headRadius * 0.3,
        headCenter.dy + headRadius * 0.6,
        headCenter.dx + headRadius * 0.3,
        headCenter.dy + headRadius * 1.2,
      ),
      ui.Paint()..color = _skin,
    );
    canvas.drawCircle(headCenter, headRadius, ui.Paint()..color = _skin);
    final hair = ui.Path()
      ..addArc(
        ui.Rect.fromCircle(center: headCenter, radius: headRadius * 1.03),
        math.pi,
        math.pi,
      );
    canvas.drawPath(hair, ui.Paint()..color = _darkHair);
    _paintEyes(canvas, headCenter, headRadius);

    // Mouth line, so a close-up reads as a performing face.
    canvas.drawLine(
      headCenter + ui.Offset(-headRadius * 0.22, headRadius * 0.35),
      headCenter + ui.Offset(headRadius * 0.22, headRadius * 0.35),
      ui.Paint()
        ..color = _eyeInk
        ..strokeWidth = math.max(1, headRadius * 0.07)
        ..strokeCap = ui.StrokeCap.round,
    );
  }

  /// Background extras: flat silhouettes at staggered heights, kept
  /// desaturated so they read as depth rather than as principal cast.
  static void _paintCrowd(ui.Canvas canvas, ui.Rect b) {
    const tones = [
      ui.Color(0xFF90A4AE),
      ui.Color(0xFF78909C),
      ui.Color(0xFF607D8B),
      ui.Color(0xFF546E7A),
      ui.Color(0xFF78909C),
    ];
    // Fractional centre x and height multiplier per figure.
    const figures = [
      (0.12, 0.86),
      (0.31, 1.0),
      (0.5, 0.9),
      (0.69, 1.0),
      (0.88, 0.84),
    ];

    for (var i = 0; i < figures.length; i++) {
      final (fx, heightScale) = figures[i];
      final paint = ui.Paint()..color = tones[i];
      final centreX = b.left + b.width * fx;
      final figureHeight = b.height * heightScale;
      final top = b.bottom - figureHeight;
      final headRadius = b.width * 0.055;
      final headCenter = ui.Offset(centreX, top + headRadius);

      final body = ui.Rect.fromLTRB(
        centreX - b.width * 0.075,
        headCenter.dy + headRadius * 0.75,
        centreX + b.width * 0.075,
        b.bottom,
      );
      canvas.drawRRect(
        ui.RRect.fromRectAndRadius(body, ui.Radius.circular(b.width * 0.03)),
        paint,
      );
      canvas.drawCircle(headCenter, headRadius, paint);
    }
  }

  static void _paintImage(ui.Canvas canvas, ImageDrawable drawable) {
    final src = ui.Rect.fromLTWH(
      0,
      0,
      drawable.image.width.toDouble(),
      drawable.image.height.toDouble(),
    );
    canvas.drawImageRect(drawable.image, src, drawable.bounds, ui.Paint());
  }

  static void _paintBuilding(ui.Canvas canvas, ui.Rect b) {
    final wall = ui.Paint()..color = const ui.Color(0xFF90A4AE);
    final window = ui.Paint()..color = const ui.Color(0xFFFFF59D);
    final door = ui.Paint()..color = const ui.Color(0xFF5D4037);

    canvas.drawRect(b, wall);

    const cols = 3;
    const rows = 4;
    final margin = b.width * 0.12;
    final gridWidth = b.width - margin * 2;
    final gridHeight = b.height * 0.62;
    final cellW = gridWidth / cols;
    final cellH = gridHeight / rows;
    final winW = cellW * 0.6;
    final winH = cellH * 0.55;

    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final cx = b.left + margin + c * cellW + cellW / 2;
        final cy = b.top + b.height * 0.08 + r * cellH + cellH / 2;
        canvas.drawRect(
          ui.Rect.fromCenter(center: ui.Offset(cx, cy), width: winW, height: winH),
          window,
        );
      }
    }

    final doorRect = ui.Rect.fromLTWH(
      b.center.dx - b.width * 0.1,
      b.bottom - b.height * 0.18,
      b.width * 0.2,
      b.height * 0.18,
    );
    canvas.drawRect(doorRect, door);
  }

  static void _paintPark(ui.Canvas canvas, ui.Rect b) {
    final sky = ui.Paint()..color = const ui.Color(0xFFB3E5FC);
    final ground = ui.Paint()..color = const ui.Color(0xFF81C784);
    final trunk = ui.Paint()..color = const ui.Color(0xFF6D4C41);
    final foliage = ui.Paint()..color = const ui.Color(0xFF388E3C);
    final bench = ui.Paint()
      ..color = const ui.Color(0xFF8D6E63)
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = math.max(2, b.width * 0.015)
      ..strokeCap = ui.StrokeCap.round;

    canvas.drawRect(b, sky);
    final groundRect =
        ui.Rect.fromLTRB(b.left, b.top + b.height * 0.62, b.right, b.bottom);
    canvas.drawRect(groundRect, ground);

    // Tree.
    final trunkRect = ui.Rect.fromLTWH(
      b.left + b.width * 0.18,
      b.top + b.height * 0.32,
      b.width * 0.06,
      b.height * 0.36,
    );
    canvas.drawRect(trunkRect, trunk);
    canvas.drawCircle(
      ui.Offset(trunkRect.center.dx, b.top + b.height * 0.26),
      b.width * 0.14,
      foliage,
    );

    // Bench (two seat lines + four legs).
    final benchLeft = b.left + b.width * 0.55;
    final benchRight = b.right - b.width * 0.08;
    final seatY = b.top + b.height * 0.68;
    final backY = seatY - b.height * 0.12;
    canvas.drawLine(ui.Offset(benchLeft, seatY), ui.Offset(benchRight, seatY), bench);
    canvas.drawLine(ui.Offset(benchLeft, backY), ui.Offset(benchRight, backY), bench);
    for (final x in [benchLeft + 4, benchRight - 4]) {
      canvas.drawLine(ui.Offset(x, seatY), ui.Offset(x, b.bottom - 4), bench);
    }
  }

  static void _paintDialogueBubble(ui.Canvas canvas, ui.Rect b) {
    final fill = ui.Paint()..color = const ui.Color(0xFFFFFFFF);
    final stroke = ui.Paint()
      ..color = const ui.Color(0xFF37474F)
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = math.max(1.5, b.width * 0.015);

    final bubbleRect = ui.Rect.fromLTRB(
      b.left,
      b.top,
      b.right,
      b.bottom - b.height * 0.18,
    );
    final rrect =
        ui.RRect.fromRectAndRadius(bubbleRect, ui.Radius.circular(b.width * 0.12));
    final tail = ui.Path()
      ..moveTo(b.left + b.width * 0.18, bubbleRect.bottom)
      ..lineTo(b.left + b.width * 0.1, b.bottom)
      ..lineTo(b.left + b.width * 0.34, bubbleRect.bottom)
      ..close();

    final path = ui.Path()
      ..addRRect(rrect)
      ..addPath(tail, ui.Offset.zero);
    canvas.drawPath(path, fill);
    canvas.drawRRect(rrect, stroke);
    canvas.drawPath(tail, stroke);

    // Placeholder dots hinting this is a speech bubble; real dialogue is
    // added on top with the Text tool.
    final dotPaint = ui.Paint()..color = const ui.Color(0xFFB0BEC5);
    final dotRadius = b.width * 0.025;
    final dotY = bubbleRect.center.dy;
    for (final dx in [-0.12, 0.0, 0.12]) {
      canvas.drawCircle(
        ui.Offset(bubbleRect.center.dx + bubbleRect.width * dx, dotY),
        dotRadius,
        dotPaint,
      );
    }
  }

  static void _paintTable(ui.Canvas canvas, TableDrawable table) {
    final bounds = ui.Rect.fromPoints(table.start, table.end);
    if (bounds.width < 1 || bounds.height < 1) {
      return;
    }
    final paint = ui.Paint()
      ..color = table.color
      ..strokeWidth = table.strokeWidth
      ..style = ui.PaintingStyle.stroke;

    canvas.drawRect(bounds, paint);

    for (var r = 1; r < table.rows; r++) {
      final y = bounds.top + bounds.height * r / table.rows;
      canvas.drawLine(ui.Offset(bounds.left, y), ui.Offset(bounds.right, y), paint);
    }
    for (var c = 1; c < table.columns; c++) {
      final x = bounds.left + bounds.width * c / table.columns;
      canvas.drawLine(ui.Offset(x, bounds.top), ui.Offset(x, bounds.bottom), paint);
    }
  }

  /// Renders the full canvas (optionally clipped to [crop]) into a new
  /// image at image resolution.
  static Future<ui.Image> rasterize({
    ui.Image? baseImage,
    required ui.Size size,
    required List<LayerEntry> drawables,
    ui.Rect? crop,
  }) async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);

    if (crop != null) {
      canvas.translate(-crop.left, -crop.top);
    }
    paintAll(canvas, size, baseImage: baseImage, drawables: drawables);

    final picture = recorder.endRecording();
    final outWidth = (crop?.width ?? size.width).round();
    final outHeight = (crop?.height ?? size.height).round();
    return picture.toImage(math.max(1, outWidth), math.max(1, outHeight));
  }

  /// Rasterizes and encodes to PNG bytes.
  static Future<Uint8List> rasterizeToPng({
    ui.Image? baseImage,
    required ui.Size size,
    required List<LayerEntry> drawables,
    ui.Rect? crop,
  }) async {
    final image = await rasterize(
      baseImage: baseImage,
      size: size,
      drawables: drawables,
      crop: crop,
    );
    try {
      final bytes = await encodePaintImage(image);
      if (bytes == null) {
        throw StateError('Could not encode painting');
      }
      return bytes;
    } finally {
      image.dispose();
    }
  }
}
