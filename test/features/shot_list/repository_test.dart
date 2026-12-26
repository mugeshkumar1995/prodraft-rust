import 'package:flutter_test/flutter_test.dart';
import 'package:prodraft/core/database/app_database.dart';
import 'package:prodraft/features/shot_list/data/models/shot.dart';
import 'package:prodraft/features/shot_list/data/repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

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
  late ShotListRepository repository;

  setUp(() {
    appDatabase = _InMemoryAppDatabase();
    repository = ShotListRepository(appDatabase: appDatabase);
  });

  tearDown(() async {
    await appDatabase.close();
  });

  Shot newShot({
    String id = '',
    String projectId = 'p1',
    String scene = '1',
    int shotNumber = 1,
    List<String> characters = const [],
    List<String> equipment = const [],
    String? notes,
    int? dayNumber,
    int orderIndex = 0,
  }) {
    final now = DateTime.now();
    return Shot(
      id: id,
      projectId: projectId,
      sceneNumber: scene,
      shotNumber: shotNumber,
      shotType: 'wideShot',
      cameraAngle: 'eyeLevel',
      cameraMovement: 'static',
      description: 'Test shot',
      location: 'Studio',
      characters: characters,
      equipment: equipment,
      estimatedDuration: 30,
      status: 'planned',
      notes: notes,
      dayNumber: dayNumber,
      orderIndex: orderIndex,
      createdAt: now,
      updatedAt: now,
    );
  }

  test('creating a shot with a blank id persists it and is retrievable',
      () async {
    final created = await repository.createShot(newShot());
    expect(created.id, isNotEmpty);

    final fetched = await repository.fetchShotsByProject('p1');
    expect(fetched, hasLength(1));
    expect(fetched.single.id, created.id);
    expect(fetched.single.description, 'Test shot');
  });

  test('characters and equipment lists round-trip through JSON encoding',
      () async {
    final created = await repository.createShot(newShot(
      characters: ['Alice', 'Bob'],
      equipment: ['Camera A', 'Gimbal'],
    ));

    final fetched = await repository.getShotById('p1', created.id);
    expect(fetched, isNotNull);
    expect(fetched!.characters, ['Alice', 'Bob']);
    expect(fetched.equipment, ['Camera A', 'Gimbal']);
  });

  test('empty characters/equipment lists round-trip as empty (not null)',
      () async {
    final created = await repository.createShot(newShot());
    final fetched = await repository.getShotById('p1', created.id);
    expect(fetched!.characters, isEmpty);
    expect(fetched.equipment, isEmpty);
  });

  test('nullable fields (notes, dayNumber) persist correctly when set and '
      'when omitted', () async {
    final withValues = await repository.createShot(
      newShot(notes: 'Handle with care', dayNumber: 3),
    );
    final withoutValues = await repository.createShot(newShot());

    final fetchedWith = await repository.getShotById('p1', withValues.id);
    final fetchedWithout =
        await repository.getShotById('p1', withoutValues.id);

    expect(fetchedWith!.notes, 'Handle with care');
    expect(fetchedWith.dayNumber, 3);
    expect(fetchedWithout!.notes, isNull);
    expect(fetchedWithout.dayNumber, isNull);
  });

  test('updateShot persists edited fields and keeps the same id', () async {
    final created = await repository.createShot(newShot());
    final updated = created.copyWith(
      description: 'Edited description',
      status: 'shot',
      location: 'New Location',
    );

    await repository.updateShot(updated);

    final fetched = await repository.getShotById('p1', created.id);
    expect(fetched!.id, created.id);
    expect(fetched.description, 'Edited description');
    expect(fetched.status, 'shot');
    expect(fetched.location, 'New Location');
  });

  test('deleteShot removes only the targeted shot', () async {
    final a = await repository.createShot(newShot(shotNumber: 1));
    final b = await repository.createShot(newShot(shotNumber: 2));

    await repository.deleteShot('p1', a.id);

    final remaining = await repository.fetchShotsByProject('p1');
    expect(remaining, hasLength(1));
    expect(remaining.single.id, b.id);
  });

  test('duplicateShot creates a second row with an incremented shot number',
      () async {
    final original = await repository.createShot(
      newShot(shotNumber: 5, characters: ['Alice']),
    );

    final duplicate = await repository.duplicateShot(original);

    expect(duplicate.id, isNot(original.id));
    expect(duplicate.shotNumber, 6);
    expect(duplicate.status, 'planned');
    expect(duplicate.characters, ['Alice']);

    final all = await repository.fetchShotsByProject('p1');
    expect(all, hasLength(2));
  });

  test('shots are fetched ordered by scene then orderIndex then shotNumber',
      () async {
    await repository.createShot(newShot(scene: '2', orderIndex: 0));
    await repository.createShot(
        newShot(scene: '1', orderIndex: 5, shotNumber: 2));
    await repository.createShot(
        newShot(scene: '1', orderIndex: 5, shotNumber: 1));
    await repository.createShot(newShot(scene: '1', orderIndex: 1));

    final shots = await repository.fetchShotsByProject('p1');
    expect(shots[0].sceneNumber, '1');
    expect(shots[0].orderIndex, 1);
    expect(shots[1].orderIndex, 5);
    expect(shots[1].shotNumber, 1);
    expect(shots[2].orderIndex, 5);
    expect(shots[2].shotNumber, 2);
    expect(shots[3].sceneNumber, '2');
  });

  test('reorderShots batch-updates orderIndex for multiple shots', () async {
    final a = await repository.createShot(newShot(orderIndex: 0));
    final b = await repository.createShot(newShot(orderIndex: 1));

    await repository.reorderShots('p1', {a.id: 10, b.id: 5});

    final shots = await repository.fetchShotsByProject('p1');
    expect(shots.first.id, b.id);
    expect(shots.first.orderIndex, 5);
    expect(shots.last.id, a.id);
    expect(shots.last.orderIndex, 10);
  });

  test('watchShotsByProject emits an updated list after every mutation',
      () async {
    final emissions = <List<Shot>>[];
    final sub = repository.watchShotsByProject('p1').listen(emissions.add);

    final created = await repository.createShot(newShot());
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(emissions.last, hasLength(1));

    await repository.updateShot(created.copyWith(description: 'Updated'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(emissions.last.single.description, 'Updated');

    await repository.deleteShot('p1', created.id);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(emissions.last, isEmpty);

    await sub.cancel();
  });

  test('watchShotsByProject keeps each project\'s stream isolated '
      '(no cross-project count contamination)', () async {
    // Regression check: a single shared broadcast controller used to fan
    // every project's shots to every listener, so all project cards showed
    // whichever project's shots were emitted last (e.g. all reading the same
    // "N Shots" count). Each project must observe only its own shots.
    final emissionsP1 = <List<Shot>>[];
    final emissionsP2 = <List<Shot>>[];

    final subP1 =
        repository.watchShotsByProject('p1').listen(emissionsP1.add);
    final subP2 =
        repository.watchShotsByProject('p2').listen(emissionsP2.add);

    await repository.createShot(newShot(projectId: 'p1', shotNumber: 1));
    await repository.createShot(newShot(projectId: 'p2', shotNumber: 1));
    await repository.createShot(newShot(projectId: 'p2', shotNumber: 2));
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(emissionsP1.last, hasLength(1),
        reason: 'p1 stream must only reflect p1 shots');
    expect(emissionsP2.last, hasLength(2),
        reason: 'p2 stream must only reflect p2 shots');
    expect(emissionsP1.last.every((s) => s.projectId == 'p1'), isTrue);
    expect(emissionsP2.last.every((s) => s.projectId == 'p2'), isTrue);

    await subP1.cancel();
    await subP2.cancel();
  });

  test('two shots created in immediate succession get distinct ids and '
      'both persist (no id-collision data loss)', () async {
    // Regression check: createShot() derives a fallback id from
    // DateTime.now().microsecondsSinceEpoch when the caller passes an
    // empty id. If two inserts landed in the same microsecond, the second
    // insert's ConflictAlgorithm.replace would silently overwrite the
    // first row -- exactly the kind of "not properly storing data" bug
    // reported. UUIDs would remove this risk entirely; this test pins the
    // current behavior and will fail loudly if a collision ever causes
    // one of the two shots to disappear.
    final first = await repository.createShot(newShot(shotNumber: 1));
    final second = await repository.createShot(newShot(shotNumber: 2));

    expect(first.id, isNot(second.id));

    final all = await repository.fetchShotsByProject('p1');
    expect(all, hasLength(2));
  });

  test('deleteProject removes the project and all of its shots', () async {
    await repository.createShot(newShot());
    await repository.createShot(newShot(shotNumber: 2));

    await repository.deleteProject('p1');

    final remaining = await repository.fetchShotsByProject('p1');
    expect(remaining, isEmpty);
  });
}
