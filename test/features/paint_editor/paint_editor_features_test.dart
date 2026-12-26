import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prodraft/features/paint_editor/data/drawable_codec.dart';
import 'package:prodraft/features/paint_editor/data/guide_painter.dart';
import 'package:prodraft/features/paint_editor/data/models/canvas_format.dart';
import 'package:prodraft/features/paint_editor/data/models/composition_guide.dart';
import 'package:prodraft/features/paint_editor/data/models/drawable.dart';
import 'package:prodraft/features/paint_editor/data/paint_renderer.dart';

/// Solid-colour image used as a stand-in for a base image / placed image.
Future<ui.Image> _solidImage(int width, int height, Color color) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    Paint()..color = color,
  );
  return recorder.endRecording().toImage(width, height);
}

/// RGBA of the pixel at the centre of [image].
Future<List<int>> _centrePixel(ui.Image image) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  final bytes = data!.buffer.asUint8List();
  final x = image.width ~/ 2;
  final y = image.height ~/ 2;
  final offset = (y * image.width + x) * 4;
  return bytes.sublist(offset, offset + 4);
}

void main() {
  group('DrawableCodec', () {
    test('round-trips every drawable type with its layer metadata', () async {
      final placed = await _solidImage(8, 8, const Color(0xFF00FF00));
      final base = await _solidImage(40, 20, const Color(0xFF0000FF));

      final layers = <LayerEntry>[
        LayerEntry(
          drawable: const BrushStroke(
            points: [Offset(1, 2), Offset(3, 4)],
            color: Color(0xFF112233),
            strokeWidth: 5,
          ),
          name: 'my stroke',
          locked: true,
          opacity: 0.25,
        ),
        const LayerEntry(
          drawable: EraseStroke(points: [Offset(9, 9)], strokeWidth: 12),
          hidden: true,
        ),
        const LayerEntry(
          drawable: ShapeDrawable(
            kind: ShapeKind.arrow,
            start: Offset(0, 0),
            end: Offset(10, 10),
            color: Color(0xFFAABBCC),
            strokeWidth: 3,
          ),
        ),
        const LayerEntry(
          drawable: TextLabel(
            text: 'CUT TO:',
            position: Offset(6, 7),
            color: Color(0xFF445566),
            fontSize: 18,
          ),
        ),
        const LayerEntry(
          drawable: StampDrawable(
            kind: StampKind.cameraPush,
            position: Offset(2, 3),
            width: 120,
            flipX: true,
          ),
        ),
        const LayerEntry(
          drawable: TableDrawable(
            start: Offset(1, 1),
            end: Offset(9, 9),
            rows: 4,
            columns: 2,
            color: Color(0xFF778899),
            strokeWidth: 2,
          ),
        ),
        LayerEntry(
          drawable: ImageDrawable(
            image: placed,
            position: const Offset(11, 12),
            width: 30,
            height: 40,
          ),
        ),
      ];

      final encoded = await DrawableCodec.encodeSession(
        canvasSize: const Size(40, 20),
        baseImage: base,
        layers: layers,
      );
      final session = await DrawableCodec.decodeSession(encoded);

      expect(session, isNotNull);
      expect(session!.canvasSize, const Size(40, 20));
      expect(session.baseImage, isNotNull);
      expect(session.baseImage!.width, 40);
      expect(session.layers, hasLength(layers.length));

      final brush = session.layers[0];
      expect(brush.name, 'my stroke');
      expect(brush.locked, isTrue);
      expect(brush.opacity, closeTo(0.25, 1e-9));
      expect((brush.drawable as BrushStroke).points,
          [const Offset(1, 2), const Offset(3, 4)]);
      expect((brush.drawable as BrushStroke).color,
          const Color(0xFF112233));

      expect(session.layers[1].hidden, isTrue);
      expect(session.layers[1].drawable, isA<EraseStroke>());

      final shape = session.layers[2].drawable as ShapeDrawable;
      expect(shape.kind, ShapeKind.arrow);
      expect(shape.end, const Offset(10, 10));

      final text = session.layers[3].drawable as TextLabel;
      expect(text.text, 'CUT TO:');
      expect(text.fontSize, 18);

      final stamp = session.layers[4].drawable as StampDrawable;
      expect(stamp.kind, StampKind.cameraPush);
      expect(stamp.width, 120);
      expect(stamp.flipX, isTrue);

      final table = session.layers[5].drawable as TableDrawable;
      expect(table.rows, 4);
      expect(table.columns, 2);

      final image = session.layers[6].drawable as ImageDrawable;
      expect(image.position, const Offset(11, 12));
      expect(image.width, 30);
      expect(image.image.width, 8);
    });

    test('keeps the base image separate so re-saving does not compound',
        () async {
      // A blank-canvas drawing has no base; the layers must survive alone.
      final encoded = await DrawableCodec.encodeSession(
        canvasSize: const Size(100, 50),
        baseImage: null,
        layers: const [
          LayerEntry(
            drawable: BrushStroke(
              points: [Offset(0, 0)],
              color: Color(0xFFFF0000),
              strokeWidth: 1,
            ),
          ),
        ],
      );
      final session = await DrawableCodec.decodeSession(encoded);

      expect(session, isNotNull);
      expect(session!.baseImage, isNull);
      expect(session.layers, hasLength(1));
    });

    test('returns null for unreadable or future documents', () async {
      expect(await DrawableCodec.decodeSession('not json'), isNull);
      expect(await DrawableCodec.decodeSession('[]'), isNull);
      expect(
        await DrawableCodec.decodeSession(
            '{"version":999,"canvasWidth":10,"canvasHeight":10,"layers":[]}'),
        isNull,
      );
    });
  });

  group('layer opacity', () {
    test('a fully transparent layer leaves the base untouched', () async {
      const size = Size(20, 20);
      final red = LayerEntry(
        drawable: ShapeDrawable(
          kind: ShapeKind.rectangle,
          start: Offset.zero,
          end: Offset(size.width, size.height),
          color: const Color(0xFFFF0000),
          strokeWidth: 40,
        ),
        opacity: 0,
      );

      final image = await PaintRenderer.rasterize(
        size: size,
        drawables: [red],
      );
      // Base fill is white; an opacity-0 layer must not tint it.
      expect(await _centrePixel(image), [255, 255, 255, 255]);
    });

    test('a full-opacity layer paints over the base', () async {
      const size = Size(20, 20);
      final red = LayerEntry(
        drawable: ShapeDrawable(
          kind: ShapeKind.rectangle,
          start: Offset.zero,
          end: Offset(size.width, size.height),
          color: const Color(0xFFFF0000),
          strokeWidth: 40,
        ),
      );

      final image = await PaintRenderer.rasterize(
        size: size,
        drawables: [red],
      );
      final pixel = await _centrePixel(image);
      expect(pixel[0], greaterThan(200));
      expect(pixel[1], lessThan(60));
    });

    test('an erase stroke still cuts through despite the opacity wrapper',
        () async {
      const size = Size(20, 20);
      final image = await PaintRenderer.rasterize(
        size: size,
        drawables: [
          LayerEntry(
            drawable: ShapeDrawable(
              kind: ShapeKind.rectangle,
              start: Offset.zero,
              end: Offset(size.width, size.height),
              color: const Color(0xFFFF0000),
              strokeWidth: 40,
            ),
          ),
          const LayerEntry(
            drawable: EraseStroke(
              points: [Offset(0, 10), Offset(20, 10)],
              strokeWidth: 40,
            ),
          ),
        ],
      );
      // Erasing the whole drawables layer exposes the white base again.
      expect(await _centrePixel(image), [255, 255, 255, 255]);
    });
  });

  group('GuidePainter', () {
    test('every guide paints without throwing, at both extremes of opacity',
        () {
      for (final guide in CompositionGuide.values) {
        for (final opacity in [0.1, 1.0]) {
          for (final size in [
            const Size(1600, 900),
            const Size(1080, 1920),
            const Size(1, 1),
          ]) {
            final recorder = ui.PictureRecorder();
            final canvas = Canvas(recorder);
            expect(
              () => GuidePainter.paint(canvas, size, guide, opacity: opacity),
              returnsNormally,
              reason: '$guide at $opacity on $size',
            );
            recorder.endRecording();
          }
        }
      }
    });

    test('guides never reach the rasterized output', () async {
      const size = Size(20, 20);
      // PaintRenderer takes no guide parameter at all — the overlay lives
      // only in the on-screen painter, so a rendered canvas with no layers
      // is pure base fill regardless of the active guide.
      final image = await PaintRenderer.rasterize(size: size, drawables: const []);
      expect(await _centrePixel(image), [255, 255, 255, 255]);
    });
  });

  group('CanvasFormat', () {
    test('every format reports a positive size matching its label', () {
      expect(kDefaultCanvasFormat, CanvasFormat.hd);
      for (final format in CanvasFormat.values) {
        expect(format.size.width, greaterThan(0));
        expect(format.size.height, greaterThan(0));
        expect(format.label, isNotEmpty);
        expect(format.description, isNotEmpty);
      }
      final scope = CanvasFormat.anamorphic.size;
      expect(scope.width / scope.height, closeTo(2.39, 0.01));
      final vertical = CanvasFormat.vertical.size;
      expect(vertical.width / vertical.height, closeTo(9 / 16, 0.01));
    });
  });

  group('StampKind', () {
    test('camera notation is grouped and every kind is fully described', () {
      expect(
        StampKind.values.where((kind) => kind.isCameraNotation),
        hasLength(6),
      );
      for (final kind in StampKind.values) {
        expect(kind.label, isNotEmpty);
        expect(kind.aspectRatio, greaterThan(0));
        expect(kind.defaultWidth, greaterThan(0));
      }
    });

    test('flipping mirrors the pixels but leaves bounds unchanged', () async {
      // An asymmetric stamp: the elderly figure carries its cane on one side.
      const unflipped = StampDrawable(
        kind: StampKind.elderlyCharacter,
        position: Offset(10, 10),
        width: 120,
      );
      final flipped = unflipped.copyWith(flipX: true);

      // Bounds must match exactly — hit-testing and selection rely on it.
      expect(flipped.bounds, unflipped.bounds);
      expect(flipped.height, unflipped.height);

      Future<List<int>> render(StampDrawable stamp) async {
        final image = await PaintRenderer.rasterize(
          size: const Size(160, 260),
          drawables: [LayerEntry(drawable: stamp)],
        );
        final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        return data!.buffer.asUint8List().toList();
      }

      final a = await render(unflipped);
      final b = await render(flipped);
      // Same footprint, different pixels: the mirror actually happened.
      expect(a.length, b.length);
      expect(a, isNot(equals(b)));
    });

    test('flip survives a save/reopen round-trip', () async {
      final encoded = await DrawableCodec.encodeSession(
        canvasSize: const Size(200, 200),
        baseImage: null,
        layers: const [
          LayerEntry(
            drawable: StampDrawable(
              kind: StampKind.walkingCharacter,
              position: Offset(5, 5),
              width: 100,
              flipX: true,
            ),
          ),
        ],
      );
      final session = await DrawableCodec.decodeSession(encoded);
      expect((session!.layers.single.drawable as StampDrawable).flipX, isTrue);
    });

    test('documents written before flip existed decode as unflipped',
        () async {
      const legacy = '{"version":1,"canvasWidth":100,"canvasHeight":100,'
          '"layers":[{"opacity":1.0,"drawable":{"type":"stamp",'
          '"kind":"maleCharacter","position":[1,2],"width":90}}]}';
      final session = await DrawableCodec.decodeSession(legacy);
      expect(session, isNotNull);
      final stamp = session!.layers.single.drawable as StampDrawable;
      expect(stamp.flipX, isFalse);
      expect(stamp.width, 90);
    });

    test('every stamp paints without throwing, flipped and not', () {
      for (final kind in StampKind.values) {
        for (final flip in [false, true]) {
          final recorder = ui.PictureRecorder();
          final canvas = Canvas(recorder);
          expect(
            () => PaintRenderer.paintAll(
              canvas,
              const Size(400, 400),
              drawables: [
                LayerEntry(
                  drawable: StampDrawable(
                    kind: kind,
                    position: const Offset(20, 20),
                    width: kind.defaultWidth,
                    flipX: flip,
                  ),
                ),
              ],
            ),
            returnsNormally,
            reason: '$kind flipX=$flip',
          );
          recorder.endRecording();
        }
      }
    });

    test('every stamp paints without throwing', () {
      for (final kind in StampKind.values) {
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        expect(
          () => PaintRenderer.paintAll(
            canvas,
            const Size(400, 400),
            drawables: [
              LayerEntry(
                drawable: StampDrawable(
                  kind: kind,
                  position: const Offset(20, 20),
                  width: kind.defaultWidth,
                ),
              ),
            ],
          ),
          returnsNormally,
          reason: '$kind',
        );
        recorder.endRecording();
      }
    });
  });
}
