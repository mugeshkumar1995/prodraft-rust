import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prodraft/config/app_theme.dart';
import 'package:prodraft/core/database/app_database.dart';
import 'package:prodraft/features/screenplay/data/models/screenplay_document.dart';
import 'package:prodraft/features/screenplay/data/models/screenplay_element.dart';
import 'package:prodraft/features/screenplay/data/repository.dart';
import 'package:prodraft/features/screenplay/presentation/providers/screenplay_provider.dart';
import 'package:prodraft/features/screenplay/presentation/screens/screenplay_editor.dart';

/// Serves canned elements and swallows writes; the editor never touches a
/// real database in these tests (the inherited AppDatabase stays unopened
/// because every method that would open it is overridden).
class _StubScreenplayRepository extends ScreenplayRepository {
  final List<ScreenplayElement> elements;

  _StubScreenplayRepository(this.elements)
      : super(appDatabase: AppDatabase());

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

  ScreenplayElement element(int order, ScreenplayElementType type, String text) {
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

  // Shared across pump and teardown: a ProviderScope's override list must
  // keep the same length across rebuilds, so the teardown pump reuses the
  // exact overrides the editor was pumped with.
  late List<Override> overrides;

  Future<void> pumpEditor(
    WidgetTester tester,
    List<ScreenplayElement> elements,
  ) async {
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1;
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

  /// Flushes the editor's debounce timers (typing burst 700ms, autosave
  /// 900ms), then swaps the editor out while its ProviderScope survives so
  /// dispose runs against a live container, leaving no pending timers.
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

  TextField blockField(WidgetTester tester, String text) {
    return tester
        .widgetList<TextField>(find.byType(TextField))
        .firstWhere((f) => f.controller?.text == text);
  }

  Future<void> clickWithMouse(WidgetTester tester, Finder finder) async {
    await tester.tap(finder, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
  }

  testWidgets(
      'mouse-clicking suggestions builds a whole scene heading, '
      'replacing each typed fragment instead of appending', (tester) async {
    // The editor runs on desktop, where a mouse click outside a TextField's
    // tap region unfocuses it -- the exact condition the popup's
    // TextFieldTapRegion fix exists for.
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await pumpEditor(tester, [
        element(0, ScreenplayElementType.sceneHeading, 'INT. COFFEE SHOP - DAY'),
        element(1, ScreenplayElementType.sceneHeading, ''),
      ]);

      // Unfocused blocks are static text. An empty TextField here would
      // select the author on the title page instead of the screenplay row.
      await clickWithMouse(tester, find.text('INT. LOCATION - DAY').last);

      // Focus alone opens the prefix suggestions.
      expect(find.text('INT./EXT.'), findsOneWidget);

      await clickWithMouse(tester, find.text('INT.'));
      expect(blockField(tester, 'INT. '), isNotNull);

      // Accepting the prefix re-opens with locations mined from the other
      // heading block.
      await clickWithMouse(tester, find.text('COFFEE SHOP'));
      expect(blockField(tester, 'INT. COFFEE SHOP - '), isNotNull);

      // ...and the location pick re-opens with time-of-day options.
      await clickWithMouse(tester, find.text('DAY'));
      expect(blockField(tester, 'INT. COFFEE SHOP - DAY'), isNotNull);

      await tearDownEditor(tester);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets(
      'typing filters character names and accepting one replaces the '
      'typed fragment', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await pumpEditor(tester, [
        element(0, ScreenplayElementType.character, 'ALICE'),
        element(1, ScreenplayElementType.dialogue, 'Hello.'),
        element(2, ScreenplayElementType.character, 'BOB'),
        element(3, ScreenplayElementType.dialogue, 'Hi.'),
        element(4, ScreenplayElementType.character, ''),
      ]);

      await clickWithMouse(tester, find.text('CHARACTER NAME').last);

      // With BOB the most recent speaker, ping-pong ranking puts ALICE
      // first: her name shows once as an existing block and once in the
      // popup, while CHARLIE-free BOB also appears twice.
      expect(find.text('ALICE'), findsNWidgets(2));

      await tester.enterText(
        find.byWidgetPredicate((widget) =>
            widget is TextField && widget.focusNode?.hasFocus == true),
        'AL',
      );
      await tester.pump();

      // Popup filtered to ALICE only; accept must *replace* "AL", not
      // append to it ("ALALICE").
      await clickWithMouse(tester, find.text('ALICE').last);
      expect(blockField(tester, 'ALICE'), isNotNull);
      expect(
        tester
            .widgetList<TextField>(find.byType(TextField))
            .where((f) => f.controller?.text == 'ALALICE'),
        isEmpty,
      );

      await tearDownEditor(tester);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
