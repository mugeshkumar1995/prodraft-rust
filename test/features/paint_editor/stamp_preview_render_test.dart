@Tags(['preview'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prodraft/features/paint_editor/data/models/drawable.dart';
import 'package:prodraft/features/paint_editor/data/paint_renderer.dart';

/// Renders every stamp into a labelled contact sheet so the hand-coded
/// vector art can be eyeballed. Not an assertion test — run it and look at
/// the PNG when changing stamp drawing code.
///
/// Output path comes from the STAMP_PREVIEW_OUT environment variable:
///   flutter test --dart-define=... is not used here; set it via
///   `STAMP_PREVIEW_OUT=<path> flutter test <this file>`.
void main() {
  test('render stamp contact sheet', () async {
    // Opt-in only: a plain `flutter test` run must not depend on an env var
    // or write files into the developer's filesystem.
    final out = Platform.environment['STAMP_PREVIEW_OUT'];
    if (out == null || out.isEmpty) {
      markTestSkipped('set STAMP_PREVIEW_OUT=<path> to write the sheet');
      return;
    }

    const cell = Size(260, 300);
    const columns = 5;
    final kinds = StampKind.values;
    final rows = (kinds.length / columns).ceil();
    final sheet = Size(cell.width * columns, cell.height * rows);

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    // paintAll opens by filling the whole surface with opaque white, so it
    // must be called exactly once for the entire sheet — calling it per
    // stamp would erase every stamp drawn before it.
    final layers = <LayerEntry>[];
    for (var i = 0; i < kinds.length; i++) {
      final kind = kinds[i];
      final origin = Offset(
        (i % columns) * cell.width,
        (i ~/ columns) * cell.height,
      );
      final width = kind.defaultWidth;
      final height = width / kind.aspectRatio;
      layers.add(
        LayerEntry(
          drawable: StampDrawable(
            kind: kind,
            position: Offset(
              origin.dx + (cell.width - width) / 2,
              origin.dy + (cell.height - height) / 2,
            ),
            width: width,
            flipX: Platform.environment['STAMP_PREVIEW_FLIP'] == '1',
          ),
        ),
      );
    }
    PaintRenderer.paintAll(canvas, sheet, drawables: layers);

    // Cell borders go on top, after the single fill.
    for (var i = 0; i < kinds.length; i++) {
      canvas.drawRect(
        Rect.fromLTWH(
          (i % columns) * cell.width,
          (i ~/ columns) * cell.height,
          cell.width,
          cell.height,
        ),
        Paint()
          ..color = const Color(0xFFCCCCCC)
          ..style = PaintingStyle.stroke,
      );
    }

    final image = await recorder
        .endRecording()
        .toImage(sheet.width.round(), sheet.height.round());
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);

    await File(out).writeAsBytes(bytes!.buffer.asUint8List());
    expect(File(out).existsSync(), isTrue);
  });
}
