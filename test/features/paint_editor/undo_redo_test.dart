import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:prodraft/features/paint_editor/data/models/drawable.dart';
import 'package:prodraft/features/paint_editor/presentation/providers/paint_editor_provider.dart';

void main() {
  PaintEditorNotifier newEditor() =>
      PaintEditorNotifier(canvasSize: const Size(800, 600));

  void drawStroke(PaintEditorNotifier editor, Offset from, Offset to) {
    editor.beginAt(from);
    editor.extendTo(to);
    editor.end();
  }

  test('committing a stroke adds a drawable and an undo step', () {
    final editor = newEditor();
    expect(editor.state.canUndo, isFalse);

    drawStroke(editor, const Offset(10, 10), const Offset(50, 50));

    expect(editor.state.drawables, hasLength(1));
    expect(editor.state.drawables.single.drawable, isA<BrushStroke>());
    expect(editor.state.canUndo, isTrue);
    expect(editor.state.canRedo, isFalse);
  });

  test('undo removes the last drawable; redo restores it', () {
    final editor = newEditor();
    drawStroke(editor, const Offset(10, 10), const Offset(50, 50));
    drawStroke(editor, const Offset(60, 60), const Offset(80, 80));
    expect(editor.state.drawables, hasLength(2));

    editor.undo();
    expect(editor.state.drawables, hasLength(1));
    expect(editor.state.canRedo, isTrue);

    editor.undo();
    expect(editor.state.drawables, isEmpty);
    expect(editor.state.canUndo, isFalse);

    editor.redo();
    editor.redo();
    expect(editor.state.drawables, hasLength(2));
    expect(editor.state.canRedo, isFalse);
  });

  test('a new stroke after undo clears the redo stack', () {
    final editor = newEditor();
    drawStroke(editor, const Offset(10, 10), const Offset(50, 50));
    drawStroke(editor, const Offset(60, 60), const Offset(80, 80));
    editor.undo();
    expect(editor.state.canRedo, isTrue);

    drawStroke(editor, const Offset(1, 1), const Offset(2, 2));
    expect(editor.state.canRedo, isFalse);
    expect(editor.state.drawables, hasLength(2));
  });

  test('shape tools produce the matching shape kind', () {
    final editor = newEditor();
    for (final (tool, kind) in [
      (PaintTool.line, ShapeKind.line),
      (PaintTool.arrow, ShapeKind.arrow),
      (PaintTool.rectangle, ShapeKind.rectangle),
      (PaintTool.ellipse, ShapeKind.ellipse),
    ]) {
      editor.setTool(tool);
      drawStroke(editor, const Offset(0, 0), const Offset(100, 100));
      final shape = editor.state.drawables.last.drawable as ShapeDrawable;
      expect(shape.kind, kind);
      expect(shape.end, const Offset(100, 100));
    }
  });

  test('text labels: add, edit, move as one undo step, delete', () {
    final editor = newEditor();
    editor.addTextLabel('CAMERA HERE', const Offset(100, 100));
    expect(editor.state.drawables, hasLength(1));

    // Hit test inside the label bounds.
    expect(editor.textLabelIndexAt(const Offset(105, 105)), 0);
    expect(editor.textLabelIndexAt(const Offset(700, 500)), isNull);

    // Move: snapshot once, then many live updates = one undo step.
    editor.beginTextLabelMove();
    editor.moveTextLabel(0, const Offset(200, 200));
    editor.moveTextLabel(0, const Offset(300, 300));
    final moved = editor.state.drawables.single.drawable as TextLabel;
    expect(moved.position, const Offset(300, 300));

    editor.undo();
    final restored = editor.state.drawables.single.drawable as TextLabel;
    expect(restored.position, const Offset(100, 100));

    // Edit text.
    editor.updateTextLabel(0, text: 'DOLLY TRACK');
    expect(
      (editor.state.drawables.single.drawable as TextLabel).text,
      'DOLLY TRACK',
    );

    // Editing to empty deletes the label.
    editor.updateTextLabel(0, text: '   ');
    expect(editor.state.drawables, isEmpty);
  });

  test('eraser strokes are recorded with widened stroke width', () {
    final editor = newEditor();
    editor.setStrokeWidth(4);
    editor.setTool(PaintTool.eraser);
    drawStroke(editor, const Offset(10, 10), const Offset(20, 20));

    final erase = editor.state.drawables.single.drawable as EraseStroke;
    expect(erase.strokeWidth, 12); // 3x brush width
  });

  test('empty text is not added', () {
    final editor = newEditor();
    editor.addTextLabel('   ', const Offset(10, 10));
    expect(editor.state.drawables, isEmpty);
    expect(editor.state.canUndo, isFalse);
  });
}
