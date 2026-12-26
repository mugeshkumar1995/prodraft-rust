import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:prodraft/config/app_theme.dart';
import 'package:prodraft/features/project/data/models/project.dart';
import 'package:prodraft/features/project/presentation/providers/project_provider.dart';
import 'package:prodraft/features/shell/presentation/screens/app_shell.dart';
import 'package:prodraft/features/shot_list/data/models/shot.dart';
import 'package:prodraft/features/shot_list/presentation/providers.dart';

void main() {
  final testProject = Project(
    id: 'demo-project',
    name: 'Demo Project',
    description: 'A test project',
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Widget buildShell() {
    return ProviderScope(
      overrides: [
        projectListProvider.overrideWith(
          (ref) => Stream.value([testProject]),
        ),
        shotListProvider('demo-project').overrideWith(
          (ref) => Stream<List<Shot>>.value(const []),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        home: const AppShell(),
      ),
    );
  }

  testWidgets(
      'desktop shell opens a project and shows all workspace destinations',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(buildShell());
    await tester.pump();

    // "Demo Project" appears both in the sidebar tree and the Home table;
    // tapping the sidebar's copy selects the project and expands its
    // workspace destinations.
    await tester.tap(find.text('Demo Project').first);
    await tester.pump();

    expect(find.text('Overview'), findsWidgets);
    expect(find.text('Script'), findsWidgets);
    expect(find.text('Shots'), findsOneWidget);
    expect(find.text('Storyboard'), findsWidgets);
    expect(find.text('Schedule'), findsOneWidget);
    expect(find.text('Lists'), findsOneWidget);
  });

  testWidgets('mobile shell hides the sidebar behind a drawer menu button',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(buildShell());
    await tester.pump();

    // The Home project table is always visible in the content area, but the
    // sidebar itself (footer, search, project tree expansion) is not, until
    // the drawer is opened.
    expect(find.byIcon(Icons.menu), findsOneWidget);
    expect(find.text('Settings & help'), findsNothing);

    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();

    expect(find.text('Settings & help'), findsOneWidget);
  });

  testWidgets('switching to Shots destination shows the shot list empty state',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(buildShell());
    await tester.pump();

    await tester.tap(find.text('Demo Project').first);
    await tester.pump();

    await tester.tap(find.text('Shots'));
    await tester.pumpAndSettle();

    expect(find.text('No shots yet'), findsOneWidget);
  });
}
