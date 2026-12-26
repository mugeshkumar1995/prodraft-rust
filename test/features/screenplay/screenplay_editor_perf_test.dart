@Timeout(Duration(minutes: 20))
library;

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
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import 'screenplay_300_page_stress_test.dart' show generateScreenplay;

/// Records how often the editor asks to save, and how big each save is.
class _CountingRepository extends ScreenplayRepository {
  _CountingRepository(this.elements) : super(appDatabase: AppDatabase());

  final List<ScreenplayElement> elements;
  int saveCalls = 0;
  int rowsWritten = 0;

  @override
  Future<List<ScreenplayElement>> fetchElements(String documentId) async =>
      List.of(elements);

  @override
  Future<void> saveElements({
    required ScreenplayDocument document,
    required List<ScreenplayElement> elements,
  }) async {
    saveCalls++;
    rowsWritten += elements.length;
  }
}

String _ms(int micros) => '${(micros / 1000).toStringAsFixed(1)} ms';

void main() {
  final document = ScreenplayDocument(
    id: 'doc-1',
    projectId: 'project-1',
    title: 'The Three Hundred',
    author: 'Mugesh Kumar',
    copyrightYear: 2026,
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  );

  late List<Override> overrides;
  late _CountingRepository repository;

  Future<void> pumpEditor(WidgetTester tester, int sceneCount) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    repository = _CountingRepository(generateScreenplay(
      sceneCount: sceneCount,
      documentId: document.id,
      projectId: document.projectId,
    ));
    overrides = [
      screenplayRepositoryProvider.overrideWithValue(repository),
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

  /// The document list. ScrollablePositionedList addresses items by
  /// index, so scrolling is driven by dragging rather than by offset.
  Finder documentList() => find.byType(ScrollablePositionedList);

  testWidgets('editor hot paths on a 300-page script', (tester) async {
    final open = Stopwatch()..start();
    await pumpEditor(tester, 462);
    open.stop();

    // Steady-state reading: small drags, the way a wheel or trackpad
    // moves the document.
    final smooth = Stopwatch()..start();
    for (var i = 1; i <= 120; i++) {
      await tester.drag(documentList(), const Offset(0, -40));
      await tester.pump();
    }
    smooth.stop();

    // Long drags, which pull a fresh screenful of rows into range.
    final scroll = Stopwatch()..start();
    for (var i = 1; i <= 120; i++) {
      await tester.drag(documentList(), const Offset(0, -900));
      await tester.pump();
    }
    scroll.stop();
    // ignore: avoid_print
    print('120 smooth scrolls:         ${_ms(smooth.elapsedMicroseconds)}'
        '  (${_ms(smooth.elapsedMicroseconds ~/ 120)} each)');

    // A rebuild of the toolbar/page, which recomputes the page badge.
    final rebuild = Stopwatch()..start();
    for (var i = 0; i < 30; i++) {
      await tester.pump();
    }
    rebuild.stop();

    // Typing: focus a block, then a burst of edits. Only the focused
    // block is a real field now, so it has to be selected first.
    await tester.tap(find.byType(ScrollablePositionedList));
    await tester.pumpAndSettle();
    final field = find.byType(TextField).last;
    final typing = Stopwatch()..start();
    for (var i = 0; i < 10; i++) {
      await tester.enterText(field, 'PERFORMANCE PROBE $i');
      await tester.pump();
    }
    typing.stop();

    final before = repository.saveCalls;
    await tester.pump(const Duration(milliseconds: 1200));
    final autosave = repository.saveCalls - before;

    // ignore: avoid_print
    print('\n=== EDITOR PERFORMANCE (462 scenes / 5226 blocks) ===');
    // ignore: avoid_print
    print('open (load + first layout): ${_ms(open.elapsedMicroseconds)}');
    // ignore: avoid_print
    print('120 long drags:             ${_ms(scroll.elapsedMicroseconds)}'
        '  (${_ms(scroll.elapsedMicroseconds ~/ 120)} each)');
    // ignore: avoid_print
    print('30 idle rebuilds:           ${_ms(rebuild.elapsedMicroseconds)}'
        '  (${_ms(rebuild.elapsedMicroseconds ~/ 30)} each)');
    // ignore: avoid_print
    print('10 typed edits:             ${_ms(typing.elapsedMicroseconds)}'
        '  (${_ms(typing.elapsedMicroseconds ~/ 10)} each)');
    // ignore: avoid_print
    print('autosaves fired:            $autosave '
        '(${repository.rowsWritten} rows written)');
    // ignore: avoid_print
    print('====================================================\n');

    await tearDownEditor(tester);
  });

  testWidgets('go-to-page jump latency', (tester) async {
    await pumpEditor(tester, 462);

    Future<(int, int)> jump(String entry) async {
      await tester.tap(find.textContaining('462 scenes'));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(TextField),
          ),
          entry);
      await tester.pumpAndSettle();
      final sw = Stopwatch()..start();
      await tester.tap(find.text('Go'));
      final frames = await tester.pumpAndSettle(const Duration(seconds: 5));
      sw.stop();
      return (sw.elapsedMicroseconds, frames);
    }

    final fromTop = await jump('150');
    final deep = await jump('260');
    final backwards = await jump('150');

    // ignore: avoid_print
    print('\n=== JUMP LATENCY ===');
    // ignore: avoid_print
    print('top -> page 150:      ${_ms(fromTop.$1)}  (${fromTop.$2} frames)');
    // ignore: avoid_print
    print('150 -> page 260:      ${_ms(deep.$1)}  (${deep.$2} frames)');
    // ignore: avoid_print
    print('260 -> page 150:      ${_ms(backwards.$1)}  '
        '(${backwards.$2} frames)');
    // ignore: avoid_print
    print('====================\n');

    await tearDownEditor(tester);
  });

  testWidgets('navigator open cost on a 300-page script', (tester) async {
    await pumpEditor(tester, 462);

    final open = Stopwatch()..start();
    await tester.tap(find.byIcon(Icons.list_alt_outlined));
    await tester.pumpAndSettle();
    open.stop();

    final scroll = Stopwatch()..start();
    for (var i = 1; i <= 60; i++) {
      await tester.drag(documentList(), const Offset(0, -900));
      await tester.pump();
    }
    scroll.stop();

    final filter = Stopwatch()..start();
    await tester.enterText(find.byType(TextField).first, 'boat jetty');
    await tester.pumpAndSettle();
    filter.stop();

    // ignore: avoid_print
    print('\n=== SCENE NAVIGATOR (462 scenes) ===');
    // ignore: avoid_print
    print('open panel:      ${_ms(open.elapsedMicroseconds)}');
    // ignore: avoid_print
    print('60 scrolls open: ${_ms(scroll.elapsedMicroseconds)}'
        '  (${_ms(scroll.elapsedMicroseconds ~/ 60)} each)');
    // ignore: avoid_print
    print('filter typing:   ${_ms(filter.elapsedMicroseconds)}');
    // ignore: avoid_print
    print('=====================================\n');

    await tearDownEditor(tester);
  });
}
