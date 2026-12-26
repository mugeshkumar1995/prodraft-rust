@Timeout(Duration(minutes: 10))
library;

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prodraft/config/app_scroll_behavior.dart';
import 'package:prodraft/config/app_theme.dart';
import 'package:prodraft/features/shot_list/data/models/option_value.dart';
import 'package:prodraft/features/shot_list/data/models/shot.dart';
import 'package:prodraft/features/shot_list/presentation/providers/option_providers.dart';
import 'package:prodraft/features/shot_list/presentation/providers/shot_list_provider.dart';
import 'package:prodraft/features/shot_list/presentation/screens/shot_list_screen.dart';
import 'package:prodraft/features/storyboard/presentation/providers/storyboard_provider.dart';
import 'package:prodraft/features/tags/presentation/providers/tag_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Does the shot list table actually virtualize?
///
/// The screen renders the same fake 2,069-shot project the stress test seeds.
/// Each shot's description is a unique `ROW n` marker, so counting those in
/// the widget tree counts rows that were really built: a virtualized list
/// builds a screenful, a `shrinkWrap: true` list builds all of them.
void main() {
  const projectId = 'p1';

  /// Matches the seeded live project.
  const shotCount = 2069;

  Shot seedShot(int index) {
    final now = DateTime.now();
    return Shot(
      id: 'shot-$index',
      projectId: projectId,
      // ~4.5 shots per scene, like the generated shot list.
      sceneNumber: '${index ~/ 4 + 1}',
      shotNumber: index % 4 + 1,
      shotType: 'wideShot',
      cameraAngle: 'eyeLevel',
      cameraMovement: 'static',
      description: 'ROW $index',
      location: 'CAFE ARAKKONAM',
      characters: const ['ANJU', 'MUGESH'],
      equipment: const ['ARRI Alexa Mini', 'Ronin gimbal'],
      estimatedDuration: 30,
      status: 'planned',
      soundRequired: true,
      setupTimeMinutes: 15,
      shootTimeMinutes: 45,
      orderIndex: index % 4,
      createdAt: now,
      updatedAt: now,
    );
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  /// Control: the same screen with a trivial number of shots. If opening 20
  /// shots costs about what opening 2,069 costs, the remaining time is fixed
  /// per-frame overhead (theme, toolbar, provider graph, debug-mode widget
  /// test), not something that scales with the project.
  testWidgets('control: 20 shots', (tester) async {
    final shots = [for (var i = 0; i < 20; i++) seedShot(i)];

    final container = ProviderContainer(
      overrides: [
        shotListProvider(projectId).overrideWith((ref) => Stream.value(shots)),
        tagCategoriesProvider(projectId)
            .overrideWith((ref) => Stream.value(const [])),
        storyboardPanelsProvider(projectId)
            .overrideWith((ref) => Stream.value(const [])),
        for (final field in OptionField.values)
          optionValuesProvider((projectId: projectId, field: field))
              .overrideWith((ref) => Stream.value(const <OptionValue>[])),
      ],
    );
    addTearDown(container.dispose);

    await tester.binding.setSurfaceSize(const Size(1600, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final firstFrame = Stopwatch()..start();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          // The real app's scroll behaviour. A bare MaterialApp uses
          // Flutter's default instead, which would pass these tests while
          // the shipped app ignored trackpad gestures entirely.
          scrollBehavior: const AppScrollBehavior(),
          home: const ShotListScreen(projectId: projectId, embedded: true),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    firstFrame.stop();

    final built = find.textContaining(RegExp(r'^ROW \d+$')).evaluate().length;
    // ignore: avoid_print
    print('\n=== CONTROL: 20 SHOTS ===');
    // ignore: avoid_print
    print('rows built:        $built');
    // ignore: avoid_print
    print('open + settle:     '
        '${(firstFrame.elapsedMicroseconds / 1000).toStringAsFixed(0)} ms');
    // ignore: avoid_print
    print('=========================\n');
    expect(tester.takeException(), isNull);
  });

  testWidgets('table builds only a screenful of rows at 2,069 shots',
      (tester) async {
    final shots = [for (var i = 0; i < shotCount; i++) seedShot(i)];

    final container = ProviderContainer(
      overrides: [
        shotListProvider(projectId).overrideWith((ref) => Stream.value(shots)),
        tagCategoriesProvider(projectId)
            .overrideWith((ref) => Stream.value(const [])),
        storyboardPanelsProvider(projectId)
            .overrideWith((ref) => Stream.value(const [])),
        for (final field in OptionField.values)
          optionValuesProvider((projectId: projectId, field: field))
              .overrideWith((ref) => Stream.value(const <OptionValue>[])),
      ],
    );
    addTearDown(container.dispose);

    await tester.binding.setSurfaceSize(const Size(1600, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final firstFrame = Stopwatch()..start();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          // The screen reads the app's NotionColors theme extension via
          // `context.notion`, which null-asserts -- a bare MaterialApp throws.
          theme: AppTheme.darkTheme,
          // The real app's scroll behaviour. A bare MaterialApp uses
          // Flutter's default instead, which would pass these tests while
          // the shipped app ignored trackpad gestures entirely.
          scrollBehavior: const AppScrollBehavior(),
          home: const ShotListScreen(projectId: projectId, embedded: true),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    firstFrame.stop();

    expect(find.text('S.NO'), findsOneWidget,
        reason: 'never reached the real table');

    final built = find.textContaining(RegExp(r'^ROW \d+$')).evaluate().length;

    // ignore: avoid_print
    print('\n=== SHOT TABLE VIRTUALIZATION ===');
    // ignore: avoid_print
    print('shots in project:  $shotCount');
    // ignore: avoid_print
    print('rows built:        $built');
    // ignore: avoid_print
    print('open + settle:     '
        '${(firstFrame.elapsedMicroseconds / 1000).toStringAsFixed(0)} ms');

    // Scrolling must stay cheap too, not just the first frame. Three in a
    // row: the first also pays one-off costs (scroll position attach, the
    // group's later rows coming into range), so the steady-state number is
    // what a user actually feels while dragging.
    for (var i = 1; i <= 3; i++) {
      final scroll = Stopwatch()..start();
      await tester.drag(find.byType(ShotListScreen), const Offset(0, -2000));
      await tester.pump();
      scroll.stop();
      final rows = find.textContaining(RegExp(r'^ROW \d+$')).evaluate().length;
      // ignore: avoid_print
      print('scroll frame $i:     '
          '${(scroll.elapsedMicroseconds / 1000).toStringAsFixed(0).padLeft(6)} ms'
          '   rows live: $rows');
    }
    final afterScroll =
        find.textContaining(RegExp(r'^ROW \d+$')).evaluate().length;
    // ignore: avoid_print
    print('=================================\n');

    expect(tester.takeException(), isNull);

    // A 900px-tall viewport can't show anything close to a tenth of them.
    expect(afterScroll, lessThan(shotCount ~/ 10),
        reason: 'scrolling should keep row construction bounded');
    expect(built, lessThan(shotCount ~/ 10),
        reason: 'the table built $built of $shotCount rows -- it is not '
            'virtualizing, so opening the list pays for every row');
  });

  testWidgets('a mouse wheel / trackpad scroll moves the list vertically',
      (tester) async {
    final shots = [for (var i = 0; i < shotCount; i++) seedShot(i)];

    final container = ProviderContainer(
      overrides: [
        shotListProvider(projectId).overrideWith((ref) => Stream.value(shots)),
        tagCategoriesProvider(projectId)
            .overrideWith((ref) => Stream.value(const [])),
        storyboardPanelsProvider(projectId)
            .overrideWith((ref) => Stream.value(const [])),
        for (final field in OptionField.values)
          optionValuesProvider((projectId: projectId, field: field))
              .overrideWith((ref) => Stream.value(const <OptionValue>[])),
      ],
    );
    addTearDown(container.dispose);

    // Narrow enough that the columns don't fit, which is what turns on the
    // horizontal scroll wrapper -- the arrangement that ate wheel events.
    await tester.binding.setSurfaceSize(const Size(900, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          // The real app's scroll behaviour. A bare MaterialApp uses
          // Flutter's default instead, which would pass these tests while
          // the shipped app ignored trackpad gestures entirely.
          scrollBehavior: const AppScrollBehavior(),
          home: const ShotListScreen(projectId: projectId, embedded: true),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // The vertical scroller is the table's own CustomScrollView.
    ScrollableState verticalScrollable() => tester
        .stateList<ScrollableState>(find.byType(Scrollable))
        .firstWhere((s) => s.position.axis == Axis.vertical);

    // Specifically the table's horizontal scroller -- the toolbar has one of
    // its own, and matching on axis alone finds that one instead.
    ScrollableState horizontalScrollable() => tester
        .stateList<ScrollableState>(find.ancestor(
          of: find.byType(CustomScrollView),
          matching: find.byType(Scrollable),
        ))
        .firstWhere((s) => s.position.axis == Axis.horizontal);

    final before = verticalScrollable().position.pixels;
    final beforeH = horizontalScrollable().position.pixels;

    // Exactly what a wheel notch / two-finger trackpad scroll delivers.
    final mouse = TestPointer(1, PointerDeviceKind.mouse);
    final target = tester.getCenter(find.text('ROW 3'));
    await tester.sendEventToBinding(mouse.hover(target));
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, 300)));
    await tester.pump();

    final after = verticalScrollable().position.pixels;

    // ignore: avoid_print
    print('\nwheel scroll moved the list '
        '${(after - before).toStringAsFixed(0)} px\n');

    expect(after, greaterThan(before),
        reason: 'a wheel/trackpad scroll did not move the list -- something '
            'is swallowing the pointer signal before the vertical scroller '
            'sees it');

    // And it must scroll *only* vertically. A Listener used to also feed the
    // vertical delta into the horizontal controller, so one wheel notch shoved
    // the table sideways at the same time -- the table lurching off to the
    // right under a normal trackpad scroll.
    final afterH = horizontalScrollable().position.pixels;
    // ignore: avoid_print
    print('horizontal offset moved '
        '${(afterH - beforeH).toStringAsFixed(0)} px (should be 0)\n');
    expect(afterH, beforeH,
        reason: 'a vertical scroll also moved the table horizontally');
  });

  testWidgets('a trackpad two-finger swipe scrolls the list vertically',
      (tester) async {
    final shots = [for (var i = 0; i < shotCount; i++) seedShot(i)];

    final container = ProviderContainer(
      overrides: [
        shotListProvider(projectId).overrideWith((ref) => Stream.value(shots)),
        tagCategoriesProvider(projectId)
            .overrideWith((ref) => Stream.value(const [])),
        storyboardPanelsProvider(projectId)
            .overrideWith((ref) => Stream.value(const [])),
        for (final field in OptionField.values)
          optionValuesProvider((projectId: projectId, field: field))
              .overrideWith((ref) => Stream.value(const <OptionValue>[])),
      ],
    );
    addTearDown(container.dispose);

    await tester.binding.setSurfaceSize(const Size(900, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          // The real app's scroll behaviour. A bare MaterialApp uses
          // Flutter's default instead, which would pass these tests while
          // the shipped app ignored trackpad gestures entirely.
          scrollBehavior: const AppScrollBehavior(),
          home: const ShotListScreen(projectId: projectId, embedded: true),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    ScrollableState verticalScrollable() => tester
        .stateList<ScrollableState>(find.byType(Scrollable))
        .firstWhere((s) => s.position.axis == Axis.vertical);

    final before = verticalScrollable().position.pixels;

    // A precision trackpad does NOT send PointerScrollEvent like a wheel --
    // it sends a pan/zoom gesture sequence, which reaches scrollables through
    // the gesture arena instead of the pointer-signal path. Two nested
    // scrollables (horizontal outside, vertical inside) both compete there.
    final pad = TestPointer(1, PointerDeviceKind.trackpad);
    final target = tester.getCenter(find.text('ROW 3'));
    await tester.sendEventToBinding(pad.panZoomStart(target));
    await tester.pump();
    for (var i = 0; i < 6; i++) {
      await tester.sendEventToBinding(
          pad.panZoomUpdate(target, pan: Offset(0, -50.0 * (i + 1))));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.sendEventToBinding(pad.panZoomEnd());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    final after = verticalScrollable().position.pixels;
    // ignore: avoid_print
    print('\ntrackpad swipe (vertical) moved the list '
        '${(after - before).toStringAsFixed(0)} px');

    expect(after, greaterThan(before),
        reason: 'a trackpad two-finger swipe did not scroll the list');

    // Sideways two-finger swipe pans the columns, like any wide table in a
    // browser. This is the axis the table's horizontal scroller owns.
    ScrollableState horizontalScrollable() => tester
        .stateList<ScrollableState>(find.ancestor(
          of: find.byType(CustomScrollView),
          matching: find.byType(Scrollable),
        ))
        .firstWhere((s) => s.position.axis == Axis.horizontal);

    final beforeH = horizontalScrollable().position.pixels;
    final pad2 = TestPointer(2, PointerDeviceKind.trackpad);
    await tester.sendEventToBinding(pad2.panZoomStart(target));
    await tester.pump();
    for (var i = 0; i < 6; i++) {
      await tester.sendEventToBinding(
          pad2.panZoomUpdate(target, pan: Offset(-50.0 * (i + 1), 0)));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.sendEventToBinding(pad2.panZoomEnd());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    final afterH = horizontalScrollable().position.pixels;
    // ignore: avoid_print
    print('trackpad swipe (horizontal) panned the columns '
        '${(afterH - beforeH).toStringAsFixed(0)} px\n');

    expect(afterH, greaterThan(beforeH),
        reason: 'a sideways two-finger swipe did not pan the columns');
  });

  testWidgets('nothing paints a decoration across the whole group extent',
      (tester) async {
    final shots = [for (var i = 0; i < shotCount; i++) seedShot(i)];

    final container = ProviderContainer(
      overrides: [
        shotListProvider(projectId).overrideWith((ref) => Stream.value(shots)),
        tagCategoriesProvider(projectId)
            .overrideWith((ref) => Stream.value(const [])),
        storyboardPanelsProvider(projectId)
            .overrideWith((ref) => Stream.value(const [])),
        for (final field in OptionField.values)
          optionValuesProvider((projectId: projectId, field: field))
              .overrideWith((ref) => Stream.value(const <OptionValue>[])),
      ],
    );
    addTearDown(container.dispose);

    await tester.binding.setSurfaceSize(const Size(1600, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          // The real app's scroll behaviour. A bare MaterialApp uses
          // Flutter's default instead, which would pass these tests while
          // the shipped app ignored trackpad gestures entirely.
          scrollBehavior: const AppScrollBehavior(),
          home: const ShotListScreen(projectId: projectId, embedded: true),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // RenderSliverDecoration sizes its decoration with getMaxPaintRect(),
    // which spans the sliver's *entire* scroll extent -- not the visible
    // slice. Wrapping 2,069 rows in one meant asking the rasteriser for a
    // rounded-rect-with-border ~113,000px tall on every frame, work that
    // grows with the project exactly like the row building this test was
    // written to stop.
    var worstExtent = 0.0;
    void visit(RenderObject node) {
      if (node is RenderSliver && node.runtimeType.toString().contains('Decorat')) {
        // Match RenderSliver's paint height using public layout geometry.
        final geometry = node.geometry;
        if (geometry != null) {
          final constraints = node.constraints;
          final height = constraints.axis == Axis.horizontal
              ? geometry.crossAxisExtent ?? constraints.crossAxisExtent
              : geometry.maxPaintExtent.isFinite
                  ? geometry.maxPaintExtent
                  : constraints.scrollOffset +
                      geometry.cacheExtent +
                      constraints.cacheOrigin;
          if (height > worstExtent) {
            worstExtent = height;
          }
        }
      }
      node.visitChildren(visit);
    }

    tester.binding.renderViews.forEach(visit);

    // ignore: avoid_print
    print('\nlargest decorated sliver paint extent: '
        '${worstExtent.toStringAsFixed(0)} px (viewport is 900 px)\n');

    expect(worstExtent, lessThan(10000),
        reason: 'a decoration is being painted across '
            '${worstExtent.toStringAsFixed(0)}px -- far beyond the viewport, '
            'and it grows with the shot count');
  });
}
