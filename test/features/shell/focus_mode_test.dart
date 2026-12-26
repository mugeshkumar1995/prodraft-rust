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
import 'package:prodraft/shared/providers/focus_mode_provider.dart';

/// Serves canned elements and swallows writes -- same stub the other
/// screenplay editor tests use, so no real database is opened.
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

/// Mirrors `AppShell`'s chrome layout: bars above and below the content,
/// both hidden by Focus Mode. The point of the test is that hiding them must
/// not disturb the content element between them -- the editor's `dispose()`
/// turns Focus Mode back off, so a torn-down content subtree makes the
/// toggle undo itself. Keep this in sync with
/// `lib/features/shell/presentation/screens/app_shell.dart`.
class _ShellHarness extends ConsumerWidget {
  final Widget content;

  const _ShellHarness({required this.content});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final focusMode = ref.watch(focusModeProvider);
    return Scaffold(
      body: Column(
        children: [
          Visibility(
            visible: !focusMode,
            child: const SizedBox(height: 32, child: Text('menu bar')),
          ),
          Expanded(child: content),
          Visibility(
            visible: !focusMode,
            child: const SizedBox(height: 24, child: Text('status bar')),
          ),
        ],
      ),
    );
  }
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

  late List<Override> overrides;

  Future<void> pumpShell(WidgetTester tester) async {
    overrides = [
      screenplayRepositoryProvider.overrideWithValue(
        _StubScreenplayRepository([
          element(0, ScreenplayElementType.sceneHeading,
              'INT. COFFEE SHOP - DAY'),
          element(1, ScreenplayElementType.action, 'She waits.'),
        ]),
      ),
    ];
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: _ShellHarness(content: ScreenplayEditor(document: document)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tearDownShell(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: const MaterialApp(home: SizedBox()),
      ),
    );
    await tester.pump();
  }

  testWidgets(
      'the Focus Mode toggle stays on and keeps the editor mounted, '
      'instead of tearing the content down and switching itself back off',
      (tester) async {
    await pumpShell(tester);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(_ShellHarness)),
      listen: false,
    );
    expect(container.read(focusModeProvider), isFalse);
    expect(find.text('menu bar'), findsOneWidget);

    final editorState = tester.state(find.byType(ScreenplayEditor));

    await tester.tap(find.byIcon(Icons.fullscreen));
    await tester.pumpAndSettle();

    // The chrome is gone...
    expect(find.text('menu bar'), findsNothing);
    expect(find.text('status bar'), findsNothing);
    // ...Focus Mode stayed on rather than being reset by a disposed editor...
    expect(container.read(focusModeProvider), isTrue);
    expect(find.byIcon(Icons.fullscreen_exit), findsOneWidget);
    // ...and it is the same editor, not a remounted one that reloaded the
    // document and dropped whatever was in flight.
    expect(tester.state(find.byType(ScreenplayEditor)), same(editorState));

    // Toggling back restores the chrome, again without a remount.
    await tester.tap(find.byIcon(Icons.fullscreen_exit));
    await tester.pumpAndSettle();
    expect(find.text('menu bar'), findsOneWidget);
    expect(container.read(focusModeProvider), isFalse);
    expect(tester.state(find.byType(ScreenplayEditor)), same(editorState));

    await tearDownShell(tester);
  });
}
