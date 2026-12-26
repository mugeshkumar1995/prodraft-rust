import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prodraft/config/app_theme.dart';
import 'package:prodraft/features/shot_list/data/models/option_value.dart';
import 'package:prodraft/features/shot_list/data/models/shot.dart';
import 'package:prodraft/features/shot_list/presentation/providers/option_providers.dart';
import 'package:prodraft/features/shot_list/presentation/providers/shot_column_settings_provider.dart';
import 'package:prodraft/features/shot_list/presentation/providers/shot_list_provider.dart';
import 'package:prodraft/features/shot_list/presentation/screens/shot_columns_tab.dart';
import 'package:prodraft/features/shot_list/presentation/screens/shot_list_screen.dart';
import 'package:prodraft/features/shot_list/presentation/widgets/shot_columns.dart';
import 'package:prodraft/features/storyboard/presentation/providers/storyboard_provider.dart';
import 'package:prodraft/features/tags/data/models/tag_category.dart';
import 'package:prodraft/features/tags/presentation/providers/tag_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Renders the real Shot List / Customize Columns UI against fake in-memory
/// data (leaf StreamProviders overridden directly) instead of a real sqflite
/// database, so these are fast, deterministic layout checks rather than a
/// full repository integration test.
void main() {
  const projectId = 'p1';

  Shot seedShot(int shotNumber) {
    final now = DateTime.now();
    return Shot(
      id: 'shot-$shotNumber',
      projectId: projectId,
      sceneNumber: '1',
      shotNumber: shotNumber,
      shotType: 'wideShot',
      cameraAngle: 'eyeLevel',
      cameraMovement: 'static',
      description: 'A long description so the description column has real '
          'content to lay out and wrap during these overflow checks.',
      location: 'Original location',
      characters: const ['Hero', 'Villain'],
      equipment: const ['CAM A', 'Gimbal', 'Wireless mic'],
      estimatedDuration: 30,
      status: 'planned',
      soundRequired: true,
      setupTimeMinutes: 15,
      shootTimeMinutes: 45,
      orderIndex: shotNumber,
      createdAt: now,
      updatedAt: now,
    );
  }

  TagCategory customCategory(String id, String name, int orderIndex) {
    final now = DateTime.now();
    return TagCategory(
      id: id,
      projectId: projectId,
      kind: TagCategoryKind.custom,
      name: name,
      orderIndex: orderIndex,
      createdAt: now,
      updatedAt: now,
    );
  }

  /// Every column turned on, plus every custom category -- the worst-case
  /// layout for the table width.
  void showAllColumns(ProviderContainer container, List<String> categoryIds) {
    final notifier = container.read(shotColumnSettingsProvider.notifier);
    for (final column in ShotColumn.values) {
      notifier.setVisible(column, true);
    }
    for (final id in categoryIds) {
      notifier.setCustomCategoryVisible(id, true);
    }
  }

  /// Sizes the test view so `MediaQuery.of(context).size` actually reports
  /// [size] -- which is what the screen's width branch reads.
  ///
  /// `binding.setSurfaceSize` does NOT do this: it leaves MediaQuery at the
  /// default 800x600, so every width below used to measure the same
  /// desktop-width table no matter which size the test asked for.
  void useScreen(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  setUp(() {
    // ShotColumnSettingsNotifier persists to SharedPreferences on every
    // mutation; without mock initial values, getInstance() has no platform
    // binding in a plain widget test and throws an unhandled
    // MissingPluginException.
    SharedPreferences.setMockInitialValues({});
  });

  for (final width in [1600.0, 1024.0, 800.0, 500.0, 360.0]) {
    testWidgets(
        'ShotListScreen with every column + 3 custom categories visible at '
        'width=$width renders with no overflow', (tester) async {
      final categoryIds = ['cat-1', 'cat-2', 'cat-3'];
      final shots = [for (var i = 1; i <= 5; i++) seedShot(i)];
      final categories = [
        customCategory(categoryIds[0], 'Weather', 0),
        customCategory(categoryIds[1], 'Lighting Setup', 1),
        customCategory(categoryIds[2], 'VFX Notes', 2),
      ];

      final container = ProviderContainer(
        overrides: [
          shotListProvider(projectId).overrideWith((ref) => Stream.value(shots)),
          tagCategoriesProvider(projectId)
              .overrideWith((ref) => Stream.value(categories)),
          storyboardPanelsProvider(projectId)
              .overrideWith((ref) => Stream.value(const [])),
          // Real OptionRepository hits sqflite/path_provider, which have no
          // platform binding in a widget test -- stub every dropdown field
          // empty (labelFor/colorFor fall back gracefully) instead.
          for (final field in OptionField.values)
            optionValuesProvider((projectId: projectId, field: field))
                .overrideWith((ref) => Stream.value(const <OptionValue>[])),
        ],
      );
      addTearDown(container.dispose);

      showAllColumns(container, categoryIds);

      useScreen(tester, Size(width, 900));

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            // The screen reads the app's NotionColors theme extension via
            // `context.notion`, which null-asserts -- a themeless MaterialApp
            // throws before the table ever renders.
            theme: AppTheme.darkTheme,
            home: const ShotListScreen(projectId: projectId, embedded: true),
          ),
        ),
      );

      // Streams above are synchronous (Stream.value), but Riverpod still
      // needs a frame (or two) to propagate through the provider graph.
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Sanity check we actually reached the real list (not stuck on a
      // loading/empty state), so a false-negative pass can't hide behind an
      // unrendered widget tree. Below 800px the screen switches to the
      // mobile tile layout, which has no column headers -- the group header
      // is what both layouts share.
      // Asserted both ways, so the branch also proves the requested width
      // actually reached MediaQuery: if it silently fell back to the 800x600
      // default, the narrow cases would find a header here and fail.
      if (width >= 800) {
        expect(find.text('S.NO'), findsOneWidget,
            reason: 'Table header never rendered at width=$width -- '
                'widget is stuck on loading/empty state instead of the table');
      } else {
        expect(find.text('S.NO'), findsNothing,
            reason: 'Desktop table rendered at width=$width -- the mobile '
                'tile layout is not being exercised');
      }
      expect(find.text('All Shots'), findsOneWidget,
          reason: 'Group header never rendered at width=$width -- '
              'widget is stuck on loading/empty state instead of the list');

      expect(
        tester.takeException(),
        isNull,
        reason: 'ShotListScreen overflowed at width=$width',
      );
    });
  }

  testWidgets(
      'Customize Columns tab with 12 custom categories in a short viewport '
      'renders with no bottom overflow', (tester) async {
    final categories = [
      for (var i = 1; i <= 12; i++) customCategory('cat-$i', 'Category $i', i)
    ];

    final container = ProviderContainer(
      overrides: [
        tagCategoriesProvider(projectId)
            .overrideWith((ref) => Stream.value(categories)),
      ],
    );
    addTearDown(container.dispose);

    useScreen(tester, const Size(500, 400));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          // Same reason as above: ShotColumnsTab reads `context.notion`,
          // which null-asserts on a themeless MaterialApp.
          theme: AppTheme.darkTheme,
          home: Scaffold(
            // Mimics the tab's real constraint: a bounded height inside a
            // TabBarView, not an unbounded scrollable page.
            body: SizedBox(
              height: 320,
              child: ShotColumnsTab(projectId: projectId),
            ),
          ),
        ),
      ),
    );

    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // The footer (custom category checkboxes) is inside the same lazily
    // built scroll view as the 17 fixed columns above it, so it isn't laid
    // out until scrolled into view -- scroll to the very bottom to force it
    // to build and lay out, which is exactly where a bottom overflow would
    // show up.
    await tester.scrollUntilVisible(
      find.text('Category 12'),
      500,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Category 12'), findsOneWidget,
        reason: 'Custom categories never rendered even after scrolling to '
            'the bottom of the list');

    expect(tester.takeException(), isNull,
        reason: 'ShotColumnsTab overflowed with 12 custom categories');
  });
}
