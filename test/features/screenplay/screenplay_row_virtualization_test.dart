@Timeout(Duration(minutes: 10))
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
    title: 'Heights',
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

  Future<void> pumpEditor(
    WidgetTester tester,
    List<ScreenplayElement> elements,
  ) async {
    tester.view.physicalSize = const Size(1400, 1000);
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

  final sample = [
    element(0, ScreenplayElementType.sceneHeading, 'INT. COFFEE SHOP - DAY'),
    element(1, ScreenplayElementType.action,
        'She sets the cup down and does not look up, because looking up '
        'would mean admitting the whole thing had gone exactly as he said '
        'it would, and she is not ready to give him that.'),
    element(2, ScreenplayElementType.character, 'ANJU'),
    element(3, ScreenplayElementType.parenthetical, '(quietly)'),
    element(4, ScreenplayElementType.dialogue,
        'You said the same thing last monsoon and I believed you then too.'),
    element(5, ScreenplayElementType.transition, 'CUT TO:'),
  ];

  testWidgets('only the focused block is a text field', (tester) async {
    await pumpEditor(tester, sample);

    // Six blocks, but the document renders at most one editable field
    // (plus the title-page fields, which live above the script).
    final scriptFields = find.descendant(
      of: find.byType(ListView),
      matching: find.byType(TextField),
    );
    final before = tester.widgetList<TextField>(scriptFields).length;
    expect(before, lessThanOrEqualTo(4),
        reason: 'unfocused blocks should not build EditableText; '
            'found $before fields for 6 blocks + title page');

    // The dialogue line renders as static text.
    expect(
      find.text('You said the same thing last monsoon and I believed you '
          'then too.'),
      findsOneWidget,
    );

    await tearDownEditor(tester);
  });

  testWidgets('a row keeps its height when it gains focus', (tester) async {
    await pumpEditor(tester, sample);

    for (final probe in [
      'INT. COFFEE SHOP - DAY',
      'ANJU',
      '(quietly)',
      'CUT TO:',
      'You said the same thing last monsoon and I believed you then too.',
    ]) {
      final finder = find.text(probe);
      expect(finder, findsWidgets, reason: 'missing block: $probe');
      await tester.ensureVisible(finder.first);
      await tester.pumpAndSettle();
      final unfocused = tester.getSize(finder.first).height;
      final topBefore = tester.getTopLeft(finder.first).dy;

      await tester.tap(finder.first);
      await tester.pumpAndSettle();

      // After focusing, the same text is inside a TextField.
      final focusedFinder = find.text(probe);
      final focused = tester.getSize(focusedFinder.first).height;
      final topAfter = tester.getTopLeft(focusedFinder.first).dy;

      expect((focused - unfocused).abs(), lessThan(1.0),
          reason: 'focusing "$probe" changed its height '
              '($unfocused -> $focused)');
      expect((topAfter - topBefore).abs(), lessThan(1.0),
          reason: 'focusing "$probe" shifted the row '
              '($topBefore -> $topAfter)');
    }

    await tearDownEditor(tester);
  });

  testWidgets('clicking a block places the caret near the click',
      (tester) async {
    await pumpEditor(tester, sample);

    final dialogue = find.text(
        'You said the same thing last monsoon and I believed you then too.');
    final box = tester.getRect(dialogue.first);
    // Click roughly a third of the way along the first line.
    await tester.tapAt(Offset(box.left + box.width / 3, box.top + 6));
    await tester.pumpAndSettle();

    final field = tester
        .widgetList<TextField>(find.byType(TextField))
        .firstWhere((f) =>
            f.controller?.text ==
            'You said the same thing last monsoon and I believed you then '
                'too.');
    final selection = field.controller!.selection;
    // ignore: avoid_print
    print('caret offset after click: ${selection.baseOffset}');
    expect(selection.isValid, isTrue);
    expect(selection.baseOffset, greaterThan(0),
        reason: 'caret should land where the click did, not at the start');
    expect(selection.baseOffset, lessThan(field.controller!.text.length),
        reason: 'caret should not fall through to the end of the block');

    await tearDownEditor(tester);
  });

  testWidgets('typing still works after clicking into a block',
      (tester) async {
    await pumpEditor(tester, sample);

    await tester.tap(find.text('ANJU'));
    await tester.pumpAndSettle();

    final field = tester
        .widgetList<TextField>(find.byType(TextField))
        .firstWhere((f) => f.controller?.text == 'ANJU');
    field.controller!.text = 'ANJU RAO';
    await tester.pumpAndSettle();

    expect(find.text('ANJU RAO'), findsWidgets);

    await tearDownEditor(tester);
  });
}
