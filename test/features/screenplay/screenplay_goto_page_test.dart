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

import 'screenplay_300_page_stress_test.dart' show generateScreenplay;

/// Serves canned elements and swallows writes -- same stub shape the
/// autocomplete tests use, so no database is opened.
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
    title: 'The Three Hundred',
    author: 'Mugesh Kumar',
    copyrightYear: 2026,
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  );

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

  /// Where the editor says it is -- the same readout the status bar shows.
  ScreenplayPosition? position(WidgetTester tester) {
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ScreenplayEditor)),
    );
    return container.read(screenplayPositionProvider);
  }

  Future<void> openDialog(WidgetTester tester, String badgeText) async {
    await tester.tap(find.textContaining(badgeText));
    await tester.pumpAndSettle();
    expect(find.text('Go to page'), findsOneWidget);
  }

  Finder dialogField() => find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      );

  /// Runs a jump through the dialog and returns where it landed.
  Future<ScreenplayPosition?> jump(
    WidgetTester tester,
    String badge,
    String entry,
  ) async {
    await openDialog(tester, badge);
    await tester.enterText(dialogField(), entry);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle(const Duration(seconds: 3));
    return position(tester);
  }

  testWidgets('jumping to a page lands on that page', (tester) async {
    await pumpEditor(
      tester,
      generateScreenplay(
        sceneCount: 462,
        documentId: document.id,
        projectId: document.projectId,
      ),
    );

    expect(find.textContaining('462 scenes'), findsOneWidget);
    expect(position(tester)?.page, 1, reason: 'editor opens on page 1');

    await openDialog(tester, '462 scenes');
    await tester.enterText(dialogField(), '150');
    await tester.pumpAndSettle();
    expect(find.text('Lands on'), findsOneWidget);
    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle(const Duration(seconds: 3));

    final landed = position(tester);
    // ignore: avoid_print
    print('go to page 150 -> page ${landed?.page} scene ${landed?.scene}');
    expect(landed, isNotNull);
    expect(landed!.page, closeTo(150, 2));

    await tearDownEditor(tester);
  });

  testWidgets('later pages land further into the script', (tester) async {
    await pumpEditor(
      tester,
      generateScreenplay(
        sceneCount: 200,
        documentId: document.id,
        projectId: document.projectId,
      ),
    );

    final pages = <int, int>{};
    for (final page in [10, 60, 120]) {
      final landed = await jump(tester, '200 scenes', '$page');
      pages[page] = landed!.page;
    }

    // ignore: avoid_print
    print('requested -> landed: $pages');
    expect(pages[10]!, lessThan(pages[60]!));
    expect(pages[60]!, lessThan(pages[120]!));
    for (final entry in pages.entries) {
      expect(entry.value, closeTo(entry.key, 2),
          reason: 'page ${entry.key} landed on ${entry.value}');
    }

    await tearDownEditor(tester);
  });

  testWidgets('the same page lands identically from any starting position',
      (tester) async {
    await pumpEditor(
      tester,
      generateScreenplay(
        sceneCount: 462,
        documentId: document.id,
        projectId: document.projectId,
      ),
    );

    final fromTop = await jump(tester, '462 scenes', '150');
    await jump(tester, '462 scenes', '260');
    final fromAhead = await jump(tester, '462 scenes', '150');
    await jump(tester, '462 scenes', '30');
    final fromBehind = await jump(tester, '462 scenes', '150');

    // ignore: avoid_print
    print('page 150 from top: ${fromTop!.page}/${fromTop.scene}  '
        'from ahead: ${fromAhead!.page}/${fromAhead.scene}  '
        'from behind: ${fromBehind!.page}/${fromBehind.scene}');
    expect(fromAhead.page, fromTop.page,
        reason: 'approaching from later in the script must land the same');
    expect(fromBehind.page, fromTop.page,
        reason: 'approaching from earlier in the script must land the same');
    expect(fromAhead.scene, fromTop.scene);
    expect(fromBehind.scene, fromTop.scene);

    await tearDownEditor(tester);
  });

  testWidgets('s12 previews and jumps to the twelfth scene', (tester) async {
    final elements = generateScreenplay(
      sceneCount: 40,
      documentId: document.id,
      projectId: document.projectId,
    );
    await pumpEditor(tester, elements);

    await openDialog(tester, '40 scenes');
    await tester.enterText(dialogField(), 's12');
    await tester.pumpAndSettle();

    final headings = elements
        .where((e) => e.type == ScreenplayElementType.sceneHeading)
        .toList();
    expect(find.text('12.  ${headings[11].content.toUpperCase()}'),
        findsOneWidget,
        reason: 'preview names the scene it will land on');

    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle(const Duration(seconds: 3));

    final landed = position(tester);
    // ignore: avoid_print
    print('scene jump s12 -> scene ${landed?.scene}');
    expect(landed?.scene, 12);

    await tearDownEditor(tester);
  });

  testWidgets('an out-of-range page clamps instead of throwing',
      (tester) async {
    await pumpEditor(
      tester,
      generateScreenplay(
        sceneCount: 10,
        documentId: document.id,
        projectId: document.projectId,
      ),
    );

    await openDialog(tester, '10 scenes');
    await tester.enterText(dialogField(), '9999');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle(const Duration(seconds: 3));

    expect(tester.takeException(), isNull);
    final landed = position(tester);
    expect(landed!.page, lessThanOrEqualTo(landed.totalPages));

    await tearDownEditor(tester);
  });

  testWidgets('scene navigator lists, filters, and jumps', (tester) async {
    final elements = generateScreenplay(
      sceneCount: 462,
      documentId: document.id,
      projectId: document.projectId,
    );
    await pumpEditor(tester, elements);

    expect(find.text('Filter scenes'), findsNothing);
    await tester.tap(find.byIcon(Icons.list_alt_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Filter scenes'), findsOneWidget);

    final headings = elements
        .where((e) => e.type == ScreenplayElementType.sceneHeading)
        .toList();
    expect(find.text(headings.first.content.toUpperCase()), findsWidgets);

    await tester.enterText(find.byType(TextField).first, '117');
    await tester.pumpAndSettle();
    final target = headings[116].content.toUpperCase();
    expect(find.text(target), findsWidgets,
        reason: 'filtering by number should surface scene 117');

    await tester.tap(find.text(target).first);
    await tester.pumpAndSettle(const Duration(seconds: 3));

    final landed = position(tester);
    // ignore: avoid_print
    print('navigator jump to scene 117 -> scene ${landed?.scene}');
    expect(landed?.scene, 117);

    await tearDownEditor(tester);
  });

  testWidgets('status bar readout clears when the editor closes',
      (tester) async {
    await pumpEditor(
      tester,
      generateScreenplay(
        sceneCount: 200,
        documentId: document.id,
        projectId: document.projectId,
      ),
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ScreenplayEditor)),
    );

    final landed = await jump(tester, '200 scenes', '60');
    expect(landed!.page, closeTo(60, 2));
    expect(landed.scene, greaterThan(0));

    await tearDownEditor(tester);
    await tester.pump(const Duration(milliseconds: 50));
    expect(container.read(screenplayPositionProvider), isNull,
        reason: 'closing the editor clears the status bar readout');
  });

  testWidgets('a non-numeric entry leaves Go disabled', (tester) async {
    await pumpEditor(
      tester,
      generateScreenplay(
        sceneCount: 10,
        documentId: document.id,
        projectId: document.projectId,
      ),
    );

    await openDialog(tester, '10 scenes');
    await tester.enterText(dialogField(), 'abc');
    await tester.pumpAndSettle();

    final go = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Go'),
        matching: find.byType(FilledButton),
      ),
    );
    expect(go.onPressed, isNull, reason: 'Go stays disabled on bad input');

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tearDownEditor(tester);
  });
}
