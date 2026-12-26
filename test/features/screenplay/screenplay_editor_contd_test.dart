import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prodraft/config/app_theme.dart';
import 'package:prodraft/core/database/app_database.dart';
import 'package:prodraft/features/screenplay/data/models/screenplay_document.dart';
import 'package:prodraft/features/screenplay/data/models/screenplay_element.dart';
import 'package:prodraft/features/screenplay/data/repository.dart';
import 'package:prodraft/features/screenplay/presentation/providers/screenplay_provider.dart';
import 'package:prodraft/features/screenplay/presentation/screens/screenplay_editor.dart';

/// Serves canned elements and swallows writes -- see the identical stub in
/// `screenplay_editor_autocomplete_test.dart`.
class _StubScreenplayRepository extends ScreenplayRepository {
  final List<ScreenplayElement> elements;

  _StubScreenplayRepository(this.elements) : super(appDatabase: AppDatabase());

  @override
  Future<List<ScreenplayElement>> fetchElements(String documentId) async =>
      List.of(elements);

  @override
  Future<void> saveElements({
    required ScreenplayDocument document,
    required List<ScreenplayElement> elements,
  }) async {}
}

void main() {
  final document = ScreenplayDocument(
    id: 'doc-1',
    projectId: 'project-1',
    title: 'Test Screenplay',
    copyrightYear: 2026,
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  );

  ScreenplayElement element(
      int order, ScreenplayElementType type, String text) {
    return ScreenplayElement(
      id: 'el-$order',
      documentId: document.id,
      projectId: document.projectId,
      type: type,
      content: text,
      orderIndex: order,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
  }

  late List<Override> overrides;

  Future<void> pumpEditor(
    WidgetTester tester,
    List<ScreenplayElement> elements,
  ) async {
    // A desktop-sized view: the editor is responsive, and the phone layout
    // lays the script out differently. See the note on tester.view sizing --
    // setSurfaceSize never reaches MediaQuery.
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    overrides = [
      screenplayRepositoryProvider
          .overrideWithValue(_StubScreenplayRepository(elements)),
    ];
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: ScreenplayEditor(document: document),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tearDownEditor(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: const MaterialApp(home: SizedBox()),
      ),
    );
    await tester.pump();
  }

  /// The block row that currently holds the caret. Only that one row is a
  /// real [TextField] -- every other block draws as static text.
  TextField editingField(WidgetTester tester) {
    return tester
        .widgetList<TextField>(find.byType(TextField))
        .firstWhere((f) => f.focusNode?.hasFocus ?? false);
  }

  testWidgets("typing a repeat cue and moving on marks it (CONT'D)",
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await pumpEditor(tester, [
        element(0, ScreenplayElementType.sceneHeading, 'INT. ROOM - DAY'),
        element(1, ScreenplayElementType.character, 'HERO 1'),
        element(2, ScreenplayElementType.dialogue, 'dialogue'),
        element(3, ScreenplayElementType.action, 'He crosses the room.'),
        element(4, ScreenplayElementType.character, ''),
      ]);

      // The empty cue at the end draws its placeholder; clicking it hands
      // the row over to the real field.
      await tester.tap(find.text('CHARACTER NAME'),
          kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();

      await tester.enterText(find.byWidget(editingField(tester)), 'HERO 1');
      await tester.pumpAndSettle();

      // Still bare while the caret is in it -- rewriting text under the
      // writer's fingers is exactly what the editor refuses to do.
      expect(editingField(tester).controller?.text, 'HERO 1');
      expect(find.textContaining("CONT'D"), findsNothing);

      // Enter starts the dialogue block, and the cue left behind settles.
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(find.text("HERO 1 (CONT'D)"), findsOneWidget);

      await tearDownEditor(tester);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('an existing script picks up its marks on load', (tester) async {
    await pumpEditor(tester, [
      element(0, ScreenplayElementType.sceneHeading, 'INT. ROOM - DAY'),
      element(1, ScreenplayElementType.character, 'HERO 1'),
      element(2, ScreenplayElementType.dialogue, 'dialogue'),
      element(3, ScreenplayElementType.action, 'He crosses the room.'),
      element(4, ScreenplayElementType.character, 'HERO 1'),
      element(5, ScreenplayElementType.dialogue, 'More dialogue.'),
    ]);

    expect(find.text('HERO 1'), findsOneWidget);
    expect(find.text("HERO 1 (CONT'D)"), findsOneWidget);

    await tearDownEditor(tester);
  });

  testWidgets('a mark another speaker has invalidated is dropped on load',
      (tester) async {
    await pumpEditor(tester, [
      element(0, ScreenplayElementType.character, 'HERO 1'),
      element(1, ScreenplayElementType.dialogue, 'dialogue'),
      element(2, ScreenplayElementType.character, 'SARAH'),
      element(3, ScreenplayElementType.dialogue, 'reply'),
      element(4, ScreenplayElementType.character, "HERO 1 (CONT'D)"),
      element(5, ScreenplayElementType.dialogue, 'More dialogue.'),
    ]);

    expect(find.textContaining("CONT'D"), findsNothing);
    expect(find.text('HERO 1'), findsNWidgets(2));

    await tearDownEditor(tester);
  });
}
