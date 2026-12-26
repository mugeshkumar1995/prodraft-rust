import 'package:flutter_test/flutter_test.dart';
import 'package:prodraft/core/database/app_database.dart';
import 'package:prodraft/features/storyboard/data/models/storyboard_panel.dart';
import 'package:prodraft/features/storyboard/data/repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// AppDatabase that opens an in-memory database (skips path_provider).
class _InMemoryAppDatabase extends AppDatabase {
  Database? _db;

  @override
  Future<Database> get database async {
    _db ??= await databaseFactory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: AppDatabase.databaseVersion,
        onCreate: AppDatabase.onCreateDb,
        onUpgrade: AppDatabase.onUpgradeDb,
      ),
    );
    return _db!;
  }

  @override
  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late _InMemoryAppDatabase appDatabase;
  late StoryboardRepository repository;

  setUp(() {
    appDatabase = _InMemoryAppDatabase();
    repository = StoryboardRepository(appDatabase: appDatabase);
  });

  tearDown(() async {
    await appDatabase.close();
  });

  StoryboardPanel newPanel({
    String scene = '1',
    String description = '',
    int orderIndex = 0,
  }) {
    final now = DateTime.now();
    return StoryboardPanel(
      id: '',
      projectId: 'p1',
      sceneNumber: scene,
      description: description,
      orderIndex: orderIndex,
      createdAt: now,
      updatedAt: now,
    );
  }

  test('create, fetch, update, delete panel', () async {
    final created =
        await repository.createPanel(newPanel(description: 'Hero enters'));
    expect(created.id, isNotEmpty);

    var panels = await repository.fetchPanels('p1');
    expect(panels, hasLength(1));
    expect(panels.single.description, 'Hero enters');

    await repository
        .updatePanel(created.copyWith(description: 'Hero exits'));
    panels = await repository.fetchPanels('p1');
    expect(panels.single.description, 'Hero exits');

    await repository.deletePanel('p1', created.id);
    panels = await repository.fetchPanels('p1');
    expect(panels, isEmpty);
  });

  test('panels are ordered by scene then orderIndex', () async {
    await repository.createPanel(newPanel(scene: '2', orderIndex: 0));
    await repository.createPanel(newPanel(scene: '1', orderIndex: 5));
    await repository.createPanel(newPanel(scene: '1', orderIndex: 2));

    final panels = await repository.fetchPanels('p1');
    expect(panels[0].sceneNumber, '1');
    expect(panels[0].orderIndex, 2);
    expect(panels[1].orderIndex, 5);
    expect(panels[2].sceneNumber, '2');
  });

  test('reorderPanels batch-updates order indexes', () async {
    final a = await repository.createPanel(newPanel(orderIndex: 0));
    final b = await repository.createPanel(newPanel(orderIndex: 1));

    await repository.reorderPanels('p1', {a.id: 1, b.id: 0});

    final panels = await repository.fetchPanels('p1');
    expect(panels.first.id, b.id);
    expect(panels.last.id, a.id);
  });

  test('watchPanels emits on mutation', () async {
    final emissions = <List<StoryboardPanel>>[];
    final sub = repository.watchPanels('p1').listen(emissions.add);

    await repository.createPanel(newPanel());
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(emissions.last, hasLength(1));
    await sub.cancel();
  });
}
