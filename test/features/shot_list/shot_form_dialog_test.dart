import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:prodraft/core/database/app_database.dart';
import 'package:prodraft/core/database/database_provider.dart';
import 'package:prodraft/features/shot_list/data/models/option_value.dart';
import 'package:prodraft/features/shot_list/data/models/shot.dart';
import 'package:prodraft/features/shot_list/presentation/providers/option_providers.dart';
import 'package:prodraft/features/shot_list/presentation/providers/shot_list_provider.dart';
import 'package:prodraft/features/shot_list/presentation/widgets/shot_form_dialog.dart';
import 'package:prodraft/features/tags/presentation/providers/tag_providers.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// AppDatabase backed by a real (but temporary, per-test) file rather than
/// sqflite_common_ffi's shared `inMemoryDatabasePath`. Multiple connections
/// opened against that shared in-memory path with `singleInstance: false`
/// were observed to intermittently close each other out from under
/// concurrent repositories (ShotListRepository + TagRepository both opening
/// on first use) -- a real file per test sidesteps that entirely, matching
/// the approach already used in `test/core/database/migration_test.dart`.
class _TestAppDatabase extends AppDatabase {
  final String _path;

  Future<Database>? _dbFuture;

  _TestAppDatabase(this._path);

  @override
  Future<Database> get database {
    return _dbFuture ??= databaseFactory.openDatabase(
      _path,
      options: OpenDatabaseOptions(
        version: AppDatabase.databaseVersion,
        onCreate: AppDatabase.onCreateDb,
        onUpgrade: AppDatabase.onUpgradeDb,
      ),
    );
  }

  @override
  Future<void> close() async {
    final pending = _dbFuture;
    _dbFuture = null;
    if (pending != null) {
      await (await pending).close();
    }
  }
}

Shot _seedShot(String projectId) {
  final now = DateTime.now();
  return Shot(
    id: '',
    projectId: projectId,
    sceneNumber: '1',
    shotNumber: 1,
    shotType: 'wideShot',
    cameraAngle: 'eyeLevel',
    cameraMovement: 'static',
    description: 'Original description',
    location: 'Original location',
    characters: const [],
    equipment: const [],
    estimatedDuration: 30,
    status: 'planned',
    orderIndex: 0,
    createdAt: now,
    updatedAt: now,
  );
}

void main() {
  late Directory tempDir;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    // First-ever sqflite_common_ffi database open in a process pays a
    // one-time native/isolate startup cost (observed here to take close to
    // 30 real seconds, on the order of this file's own pumpUntil budget --
    // likely antivirus/OS scanning of the native library on first load).
    // Absorb that cost -- and specifically the cost of running the full
    // v6 schema's onCreate, not just a trivial version:1 db -- here in
    // setUpAll, outside any individual test's timing window, so no test
    // races its own pumpUntil deadline against this one-time cost.
    final warmupDir =
        await Directory.systemTemp.createTemp('shot_form_dialog_warmup');
    final warmup = await databaseFactory.openDatabase(
      p.join(warmupDir.path, 'warmup.db'),
      options: OpenDatabaseOptions(
        version: AppDatabase.databaseVersion,
        onCreate: AppDatabase.onCreateDb,
        onUpgrade: AppDatabase.onUpgradeDb,
      ),
    );
    await warmup.close();
    await warmupDir.delete(recursive: true);
  });

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('shot_form_dialog_test');
  });

  tearDown(() async {
    // On Windows the sqlite file's handle can take a moment to fully
    // release after `Database.close()` resolves, so deletion here can
    // transiently race with the OS -- this is just test cleanup, so ignore
    // that rather than failing the test over a leftover temp file.
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  _TestAppDatabase newTestDatabase() =>
      _TestAppDatabase(p.join(tempDir.path, 'prodraft.db'));

  Widget buildTestHarness(ProviderContainer container, Widget child) {
    return UncontrolledProviderScope(
      container: container,
      child: MaterialApp(home: Scaffold(body: child)),
    );
  }

  /// Pumps bounded frames until [isDone] is true or [timeout] elapses.
  ///
  /// Save briefly shows a CircularProgressIndicator, whose indeterminate
  /// animation makes pumpAndSettle() hang forever (it never reports "no
  /// pending frames"), so tests must pump a bounded number of frames
  /// instead. This polls rather than using a fixed pump count so it isn't
  /// flaky if the async save takes longer than expected.
  ///
  /// 60s (not 30s) because sqflite_common_ffi's first-ever real database
  /// open/create in this process has been observed to itself take close to
  /// 30 real seconds in some sandboxed environments (native library
  /// load/scan overhead) -- the setUpAll warmup absorbs most of that, but
  /// this leaves headroom rather than racing a tight budget against it.
  Future<void> pumpUntil(
    WidgetTester tester,
    bool Function() isDone, {
    Duration timeout = const Duration(seconds: 60),
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (!isDone() && DateTime.now().isBefore(deadline)) {
      // Advancing the fake frame clock alone can starve real SQLite
      // isolate replies until the entire timeout has expired.
      await Future<void>.delayed(Duration.zero);
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  // The form also seeds four dropdowns on first open. Let those writes
  // finish before teardown closes the temporary database.
  Future<void> waitForLists(ProviderContainer container) async {
    await container.read(tagCategoriesProvider('p1').future);
    for (final field in OptionField.values) {
      await container.read(
        optionValuesProvider((projectId: 'p1', field: field)).future,
      );
    }
  }

  testWidgets(
      'saving a new shot through ShotFormDialog persists it and the '
      'shot list stream reflects it immediately', (tester) async {
    // sqflite_common_ffi does real (non-fake-timer) async work to open the
    // database; without runAsync() that hangs forever under the widget
    // test's fake clock instead of ever resolving.
    await tester.runAsync(() async {
      final appDatabase = newTestDatabase();
      addTearDown(appDatabase.close);
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(appDatabase),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        buildTestHarness(
          container,
          Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showShotFormDialog(context, projectId: 'p1'),
              child: const Text('Open'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await pumpUntil(
          tester, () => find.byType(AlertDialog).evaluate().isNotEmpty);

      expect(find.text('Add Shot'), findsOneWidget);

      // Let the Cast/Location tag-category seeding that building the dialog
      // kicked off finish before tapping Save, so that write and the shot
      // insert never race concurrently against the same connection.
      await waitForLists(container);

      // Fill the required fields: Scene defaults to '1', Shot number to '1'.
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Description'),
        'Hero walks into the room',
      );

      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await pumpUntil(tester, () => find.text('Add Shot').evaluate().isEmpty);

      // Dialog closed.
      expect(find.text('Add Shot'), findsNothing);

      // The underlying stream-backed provider must reflect the new shot
      // without any further user action -- this is the exact path the
      // real app UI depends on to show newly added shots.
      final shots = await container.read(shotListProvider('p1').future);
      expect(shots, hasLength(1));
      expect(shots.single.description, 'Hero walks into the room');
      expect(shots.single.sceneNumber, '1');
      expect(shots.single.shotNumber, 1);
    });
  });

  testWidgets('Save is a no-op when required fields are empty (validation '
      'blocks it, no partial row is written)', (tester) async {
    await tester.runAsync(() async {
      final appDatabase = newTestDatabase();
      addTearDown(appDatabase.close);
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(appDatabase),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        buildTestHarness(
          container,
          Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showShotFormDialog(context, projectId: 'p1'),
              child: const Text('Open'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await pumpUntil(
          tester, () => find.byType(AlertDialog).evaluate().isNotEmpty);

      // Clear the description (required) then try to save.
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Description'),
        '',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Dialog stays open because validation failed.
      expect(find.text('Add Shot'), findsOneWidget);

      final shots = await container.read(shotListProvider('p1').future);
      expect(shots, isEmpty);

      // Let the Cast/Location tag-category seeding kicked off by building
      // the dialog fully settle before the database closes in tearDown --
      // otherwise it can still be mid-write when the test ends.
      await waitForLists(container);
    });
  });

  testWidgets('editing an existing shot through ShotFormDialog updates the '
      'same row instead of creating a duplicate', (tester) async {
    await tester.runAsync(() async {
      final appDatabase = newTestDatabase();
      addTearDown(appDatabase.close);
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(appDatabase),
        ],
      );
      addTearDown(container.dispose);

      // Seed one shot directly through the repository.
      final repository = container.read(shotListRepositoryProvider);
      final created = await repository.createShot(_seedShot('p1'));

      await tester.pumpWidget(
        buildTestHarness(
          container,
          Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showShotFormDialog(
                context,
                projectId: 'p1',
                shot: created,
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await pumpUntil(
          tester, () => find.byType(AlertDialog).evaluate().isNotEmpty);

      expect(find.text('Edit Shot'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Description'),
        'Updated description',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await pumpUntil(tester, () => find.text('Edit Shot').evaluate().isEmpty);

      final shots = await container.read(shotListProvider('p1').future);
      expect(shots, hasLength(1));
      expect(shots.single.id, created.id);
      expect(shots.single.description, 'Updated description');

      // Let the Cast/Location tag-category seeding kicked off by building
      // the dialog fully settle before the database closes in tearDown --
      // otherwise it can still be mid-write when the test ends.
      await waitForLists(container);
    });
  });
}
