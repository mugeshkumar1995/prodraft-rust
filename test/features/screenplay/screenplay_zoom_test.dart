import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import 'package:prodraft/config/app_scroll_behavior.dart';
import 'package:prodraft/config/app_theme.dart';
import 'package:prodraft/core/database/app_database.dart';
import 'package:prodraft/features/screenplay/data/models/screenplay_document.dart';
import 'package:prodraft/features/screenplay/data/models/screenplay_element.dart';
import 'package:prodraft/features/screenplay/data/repository.dart';
import 'package:prodraft/features/screenplay/presentation/providers/screenplay_provider.dart';
import 'package:prodraft/features/screenplay/presentation/providers/script_zoom_provider.dart';
import 'package:prodraft/features/screenplay/presentation/screens/screenplay_editor.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Serves canned elements and swallows writes, so the editor never opens a
/// real database. Mirrors the stub in the autocomplete test.
class _StubScreenplayRepository extends ScreenplayRepository {
  _StubScreenplayRepository(this.elements) : super(appDatabase: AppDatabase());

  final List<ScreenplayElement> elements;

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
  const projectId = 'project-1';

  final document = ScreenplayDocument(
    id: 'doc-1',
    projectId: projectId,
    title: 'Test Screenplay',
    copyrightYear: 2026,
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  );

  ScreenplayElement element(int order, ScreenplayElementType type, String text) {
    return ScreenplayElement(
      id: 'el-$order',
      documentId: document.id,
      projectId: projectId,
      type: type,
      content: text,
      orderIndex: order,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
  }

  final script = [
    element(0, ScreenplayElementType.sceneHeading, 'INT. HALLWAY - NIGHT'),
    element(1, ScreenplayElementType.action, 'A door. Someone knocks, twice.'),
    element(2, ScreenplayElementType.character, 'ANJU'),
    element(3, ScreenplayElementType.dialogue, 'Who is it at this hour?'),
  ];

  late List<Override> overrides;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> pumpEditor(WidgetTester tester) async {
    // The inline zoom control (the "100%" readout these tests drive) lives
    // on the desktop toolbar; below kDesktopBreakpoint it collapses into an
    // overflow menu. The default test view is 800x600, which is narrow, so
    // pin a desktop-sized view rather than measure the phone layout.
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    overrides = [
      screenplayRepositoryProvider
          .overrideWithValue(_StubScreenplayRepository(script)),
    ];
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          // The real app's scroll behaviour, so trackpad gestures reach
          // scrollables here the way they do in the shipped app.
          scrollBehavior: const AppScrollBehavior(),
          home: ScreenplayEditor(document: document),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Flushes the editor's debounce timers, then swaps it out while its
  /// ProviderScope survives so dispose leaves no pending timers.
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

  double zoomOf(WidgetTester tester) {
    final scope = ProviderScope.containerOf(
        tester.element(find.byType(ScreenplayEditor)));
    return scope.read(scriptZoomProvider(projectId));
  }

  testWidgets('a trackpad pinch zooms the page', (tester) async {
    await pumpEditor(tester);
    expect(zoomOf(tester), 1.0);
    expect(find.text('100%'), findsOneWidget);

    final target = tester.getCenter(find.byType(ScreenplayEditor));
    final pad = TestPointer(1, PointerDeviceKind.trackpad);
    await tester.sendEventToBinding(pad.panZoomStart(target));
    await tester.pump();
    await tester.sendEventToBinding(pad.panZoomUpdate(target, scale: 1.5));
    await tester.pump();
    await tester.sendEventToBinding(pad.panZoomEnd());
    await tester.pumpAndSettle();

    expect(zoomOf(tester), closeTo(1.5, 0.01));
    expect(find.text('150%'), findsOneWidget);

    await tearDownEditor(tester);
  });

  testWidgets('a two-finger swipe does not zoom', (tester) async {
    await pumpEditor(tester);

    // A pan carries scale 1.0. If the pinch handler reacted to it, ordinary
    // scrolling would drift the zoom on every swipe.
    final target = tester.getCenter(find.byType(ScreenplayEditor));
    final pad = TestPointer(1, PointerDeviceKind.trackpad);
    await tester.sendEventToBinding(pad.panZoomStart(target));
    await tester.pump();
    for (var i = 1; i <= 4; i++) {
      await tester.sendEventToBinding(
          pad.panZoomUpdate(target, pan: Offset(0, -60.0 * i)));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.sendEventToBinding(pad.panZoomEnd());
    await tester.pumpAndSettle();

    expect(zoomOf(tester), 1.0, reason: 'scrolling changed the zoom');

    await tearDownEditor(tester);
  });

  testWidgets('the toolbar control zooms and the percentage resets it',
      (tester) async {
    await pumpEditor(tester);

    await tester.tap(find.widgetWithIcon(IconButton, Icons.add));
    await tester.pumpAndSettle();
    expect(zoomOf(tester), closeTo(1.1, 0.001));
    expect(find.text('110%'), findsOneWidget);

    await tester.tap(find.widgetWithIcon(IconButton, Icons.remove));
    await tester.tap(find.widgetWithIcon(IconButton, Icons.remove));
    await tester.pumpAndSettle();
    expect(zoomOf(tester), closeTo(0.9, 0.001));

    await tester.tap(find.text('90%'));
    await tester.pumpAndSettle();
    expect(zoomOf(tester), 1.0);

    await tearDownEditor(tester);
  });

  testWidgets('zoom is remembered per project', (tester) async {
    SharedPreferences.setMockInitialValues({'script_zoom_$projectId': 1.4});
    await pumpEditor(tester);
    // The stored value loads asynchronously, after the first frame.
    await tester.pumpAndSettle();

    expect(zoomOf(tester), closeTo(1.4, 0.001));
    expect(find.text('140%'), findsOneWidget);

    await tearDownEditor(tester);
  });

  testWidgets('page count is identical at every zoom level', (tester) async {
    await pumpEditor(tester);

    // The promise behind zooming the view instead of the type: the script's
    // measurements don't move. If zoom resized the font, the text would
    // rewrap and the page count could change under the writer.
    final atDefault = tester.widget<Text>(find.textContaining(' pg')).data;

    for (final zoom in [0.5, 1.6, 3.0]) {
      final scope = ProviderScope.containerOf(
          tester.element(find.byType(ScreenplayEditor)));
      scope.read(scriptZoomProvider(projectId).notifier).setZoom(zoom);
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(find.textContaining(' pg')).data, atDefault,
          reason: 'the page readout changed at ${zoom}x zoom');
      expect(tester.takeException(), isNull);
    }

    await tearDownEditor(tester);
  });

  testWidgets('the page fills the pane at every zoom level', (tester) async {
    await pumpEditor(tester);

    // A Transform sizes itself to its child, so scaling a viewport/zoom-sized
    // box shrinks the laid-out area to viewport/zoom -- the page ends up a
    // band across the middle with empty pane above and below it. The painted
    // page must stay the size of the pane at any zoom.
    Rect pageRect() => tester.getRect(find.byType(ScrollablePositionedList));
    final atDefault = pageRect();

    for (final zoom in [0.5, 1.55, 2.09, 3.0]) {
      final scope = ProviderScope.containerOf(
          tester.element(find.byType(ScreenplayEditor)));
      scope.read(scriptZoomProvider(projectId).notifier).setZoom(zoom);
      await tester.pumpAndSettle();

      // Height only. The page is capped at its natural 820px width, so its
      // painted width is meant to track the zoom -- narrower than the pane
      // when zoomed out, panned when zoomed in.
      final rect = pageRect();
      expect(rect.height, closeTo(atDefault.height, 1.0),
          reason: 'at ${zoom}x the page is ${rect.height.toStringAsFixed(0)}px '
              'tall in a ${atDefault.height.toStringAsFixed(0)}px pane');
      expect(tester.takeException(), isNull,
          reason: 'zooming to ${zoom}x broke the page layout');
    }

    await tearDownEditor(tester);
  });

  testWidgets('typing still lands in the right block while zoomed',
      (tester) async {
    await pumpEditor(tester);

    final scope = ProviderScope.containerOf(
        tester.element(find.byType(ScreenplayEditor)));
    scope.read(scriptZoomProvider(projectId).notifier).setZoom(2.0);
    await tester.pumpAndSettle();

    // Editing through a scaled transform is the part most likely to break:
    // taps and the caret travel through the same matrix as the paint.
    //
    // Whichever block is on screen, not a named one -- at 2x the viewport
    // covers half as much script, so which blocks are built depends on the
    // zoom. That the list shows fewer of them is the point of zooming.
    final fields = tester.widgetList<TextField>(find.byType(TextField));
    expect(fields, isNotEmpty, reason: 'no editable block rendered at 2x zoom');
    final field = fields.first;
    await tester.tap(find.byWidget(field), warnIfMissed: false);
    await tester.pumpAndSettle();

    await tester.enterText(find.byWidget(field), 'ZOOMED EDIT');
    await tester.pumpAndSettle();

    expect(field.controller!.text, 'ZOOMED EDIT');
    // findsWidgets, not findsOneWidget: a TextField's own EditableText also
    // carries the text, so the string legitimately appears more than once.
    expect(find.text('ZOOMED EDIT'), findsWidgets);
    expect(tester.takeException(), isNull);

    await tearDownEditor(tester);
  });
}
