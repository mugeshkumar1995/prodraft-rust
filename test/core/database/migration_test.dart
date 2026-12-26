import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:prodraft/core/database/app_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// The exact v2 schema as it shipped, so upgrades are tested against
/// what real installs actually contain.
Future<void> _createV2Schema(Database db, int version) async {
  await db.execute('''
    CREATE TABLE projects (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      description TEXT NOT NULL,
      createdAt INTEGER NOT NULL,
      updatedAt INTEGER NOT NULL
    )
  ''');
  await db.execute('''
    CREATE TABLE shots (
      id TEXT PRIMARY KEY,
      projectId TEXT NOT NULL,
      sceneNumber TEXT NOT NULL,
      shotNumber INTEGER NOT NULL,
      shotType TEXT NOT NULL,
      cameraAngle TEXT NOT NULL,
      cameraMovement TEXT NOT NULL,
      description TEXT NOT NULL,
      location TEXT NOT NULL,
      characters TEXT NOT NULL,
      equipment TEXT NOT NULL,
      estimatedDuration INTEGER NOT NULL,
      status TEXT NOT NULL,
      referenceImageUrl TEXT,
      notes TEXT,
      dayNumber INTEGER,
      orderIndex INTEGER NOT NULL,
      createdAt INTEGER NOT NULL,
      updatedAt INTEGER NOT NULL
    )
  ''');
  await db.execute(
    'CREATE INDEX idx_shots_project_scene_order '
    'ON shots(projectId, sceneNumber, orderIndex)',
  );
}

void main() {
  late Directory tempDir;
  late String dbPath;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('prodraft_test');
    dbPath = p.join(tempDir.path, 'prodraft.db');
  });

  tearDown(() async {
    await tempDir.delete(recursive: true);
  });

  Future<Database> openV2WithData() async {
    final db = await openDatabase(
      dbPath,
      version: 2,
      onCreate: _createV2Schema,
    );
    await db.insert('projects', {
      'id': 'p1',
      'name': 'Test Project',
      'description': 'desc',
      'createdAt': 1000,
      'updatedAt': 1000,
    });
    await db.insert('shots', {
      'id': 's1',
      'projectId': 'p1',
      'sceneNumber': '1',
      'shotNumber': 1,
      'shotType': 'wideShot',
      'cameraAngle': 'eyeLevel',
      'cameraMovement': 'static',
      'description': 'Opening shot',
      'location': 'Studio',
      'characters': '[]',
      'equipment': '[]',
      'estimatedDuration': 30,
      'status': 'planned',
      'referenceImageUrl': null,
      'notes': null,
      'dayNumber': null,
      'orderIndex': 1,
      'createdAt': 1000,
      'updatedAt': 1000,
    });
    return db;
  }

  Future<Set<String>> tableNames(Database db) async {
    final rows = await db
        .rawQuery("SELECT name FROM sqlite_master WHERE type = 'table'");
    return rows.map((row) => row['name']! as String).toSet();
  }

  test('upgrade from v2 to v3 creates new tables and preserves data',
      () async {
    final v2Db = await openV2WithData();
    await v2Db.close();

    final upgraded = await openDatabase(
      dbPath,
      version: AppDatabase.databaseVersion,
      onCreate: AppDatabase.onCreateDb,
      onUpgrade: AppDatabase.onUpgradeDb,
    );

    final tables = await tableNames(upgraded);
    expect(
      tables,
      containsAll({
        AppDatabase.projectsTable,
        AppDatabase.shotsTable,
        AppDatabase.screenplayDocumentsTable,
        AppDatabase.screenplayElementsTable,
        AppDatabase.storyboardPanelsTable,
        AppDatabase.scheduleDaysTable,
        AppDatabase.scheduleStripsTable,
      }),
    );

    // Existing rows survive the upgrade untouched.
    final projects = await upgraded.query('projects');
    expect(projects, hasLength(1));
    expect(projects.first['name'], 'Test Project');

    final shots = await upgraded.query('shots');
    expect(shots, hasLength(1));
    expect(shots.first['description'], 'Opening shot');

    final version =
        (await upgraded.rawQuery('PRAGMA user_version')).first.values.first;
    expect(version, AppDatabase.databaseVersion);

    await upgraded.close();
  });

  test('fresh install at v3 creates the complete schema', () async {
    final db = await openDatabase(
      dbPath,
      version: AppDatabase.databaseVersion,
      onCreate: AppDatabase.onCreateDb,
      onUpgrade: AppDatabase.onUpgradeDb,
    );

    final tables = await tableNames(db);
    expect(
      tables,
      containsAll({
        AppDatabase.projectsTable,
        AppDatabase.shotsTable,
        AppDatabase.screenplayDocumentsTable,
        AppDatabase.screenplayElementsTable,
        AppDatabase.storyboardPanelsTable,
        AppDatabase.scheduleDaysTable,
        AppDatabase.scheduleStripsTable,
      }),
    );

    await db.close();
  });

  test('upgrade from v2 to v4 adds shot production columns with defaults',
      () async {
    final v2Db = await openV2WithData();
    await v2Db.close();

    final upgraded = await openDatabase(
      dbPath,
      version: AppDatabase.databaseVersion,
      onCreate: AppDatabase.onCreateDb,
      onUpgrade: AppDatabase.onUpgradeDb,
    );

    final shots = await upgraded.query('shots');
    expect(shots, hasLength(1));
    final shot = shots.first;
    expect(shot['intExt'], 'interior');
    expect(shot['dayNight'], 'day');
    expect(shot['soundRequired'], 1);
    expect(shot['setupTimeMinutes'], 0);
    expect(shot['shootTimeMinutes'], 0);

    await upgraded.close();
  });

  test(
      'upgrade from v2 to v6 creates tag tables and backfills Cast/Location '
      'from existing shot data', () async {
    final v2Db = await openV2WithData();
    await v2Db.insert('shots', {
      'id': 's2',
      'projectId': 'p1',
      'sceneNumber': '2',
      'shotNumber': 1,
      'shotType': 'wideShot',
      'cameraAngle': 'eyeLevel',
      'cameraMovement': 'static',
      'description': 'Second shot',
      'location': 'Rooftop',
      'characters': '["Alice", "Bob"]',
      'equipment': '[]',
      'estimatedDuration': 30,
      'status': 'planned',
      'referenceImageUrl': null,
      'notes': null,
      'dayNumber': null,
      'orderIndex': 2,
      'createdAt': 1000,
      'updatedAt': 1000,
    });
    await v2Db.close();

    final upgraded = await openDatabase(
      dbPath,
      version: AppDatabase.databaseVersion,
      onCreate: AppDatabase.onCreateDb,
      onUpgrade: AppDatabase.onUpgradeDb,
    );

    final tables = await tableNames(upgraded);
    expect(
      tables,
      containsAll({
        AppDatabase.tagCategoriesTable,
        AppDatabase.tagValuesTable,
      }),
    );

    final categories = await upgraded.query(
      AppDatabase.tagCategoriesTable,
      where: 'projectId = ?',
      whereArgs: ['p1'],
    );
    expect(categories, hasLength(2));
    final castCategory =
        categories.firstWhere((c) => c['kind'] == 'cast');
    final locationCategory =
        categories.firstWhere((c) => c['kind'] == 'location');
    expect(castCategory['name'], 'Cast');
    expect(locationCategory['name'], 'Location');

    final castValues = (await upgraded.query(
      AppDatabase.tagValuesTable,
      where: 'categoryId = ?',
      whereArgs: [castCategory['id']],
    ))
        .map((row) => row['name'])
        .toSet();
    expect(castValues, {'Alice', 'Bob'});

    final locationValues = (await upgraded.query(
      AppDatabase.tagValuesTable,
      where: 'categoryId = ?',
      whereArgs: [locationCategory['id']],
    ))
        .map((row) => row['name'])
        .toSet();
    expect(locationValues, {'Studio', 'Rooftop'});

    // customTagValues defaults to an empty map for pre-existing shots.
    final shots = await upgraded.query('shots');
    for (final shot in shots) {
      expect(shot['customTagValues'], '{}');
    }

    await upgraded.close();
  });

  test(
      'upgrade from v2 to v8 adds storyboard panel production columns with defaults',
      () async {
    final v2Db = await openV2WithData();
    await v2Db.close();

    final upgraded = await openDatabase(
      dbPath,
      version: AppDatabase.databaseVersion,
      onCreate: AppDatabase.onCreateDb,
      onUpgrade: AppDatabase.onUpgradeDb,
    );

    await upgraded.insert(AppDatabase.storyboardPanelsTable, {
      'id': 'panel1',
      'projectId': 'p1',
      'sceneNumber': '1',
      'orderIndex': 0,
      'createdAt': 1000,
      'updatedAt': 1000,
    });

    final panels = await upgraded.query(AppDatabase.storyboardPanelsTable);
    expect(panels, hasLength(1));
    expect(panels.first['cameraDirection'], '');
    expect(panels.first['voiceover'], '');

    await upgraded.close();
  });

  test('re-running the v3 upgrade is idempotent', () async {
    final v2Db = await openV2WithData();
    // Simulate a partially applied migration: one v3 table already exists.
    await v2Db.execute('''
      CREATE TABLE IF NOT EXISTS screenplay_documents (
        id TEXT PRIMARY KEY,
        projectId TEXT NOT NULL,
        title TEXT NOT NULL,
        createdAt INTEGER NOT NULL,
        updatedAt INTEGER NOT NULL
      )
    ''');
    await v2Db.close();

    final upgraded = await openDatabase(
      dbPath,
      version: AppDatabase.databaseVersion,
      onCreate: AppDatabase.onCreateDb,
      onUpgrade: AppDatabase.onUpgradeDb,
    );

    final tables = await tableNames(upgraded);
    expect(tables, contains(AppDatabase.scheduleStripsTable));
    await upgraded.close();
  });

  test('upgrade to v17 creates story_documents and preserves project rows',
      () async {
    final v2Db = await openV2WithData();
    await v2Db.close();

    final upgraded = await openDatabase(
      dbPath,
      version: AppDatabase.databaseVersion,
      onCreate: AppDatabase.onCreateDb,
      onUpgrade: AppDatabase.onUpgradeDb,
    );

    expect(await tableNames(upgraded),
        contains(AppDatabase.storyDocumentsTable));

    // One row per project, keyed by projectId, so saving twice replaces
    // rather than accumulating -- what StoryRepository.saveBody relies on.
    await upgraded.insert(AppDatabase.storyDocumentsTable, {
      'projectId': 'p1',
      'body': 'first pass',
      'updatedAt': 2000,
    });
    await upgraded.insert(
      AppDatabase.storyDocumentsTable,
      {'projectId': 'p1', 'body': 'second pass', 'updatedAt': 3000},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );

    final documents = await upgraded.query(AppDatabase.storyDocumentsTable);
    expect(documents, hasLength(1));
    expect(documents.first['body'], 'second pass');
    expect(documents.first['updatedAt'], 3000);

    // The pre-existing project row is untouched by the v17 step.
    final projects = await upgraded.query('projects');
    expect(projects, hasLength(1));
    expect(projects.first['name'], 'Test Project');

    await upgraded.close();
  });

  test('fresh install includes story_documents and not v16 story_notes',
      () async {
    final db = await openDatabase(
      dbPath,
      version: AppDatabase.databaseVersion,
      onCreate: AppDatabase.onCreateDb,
      onUpgrade: AppDatabase.onUpgradeDb,
    );

    final tables = await tableNames(db);
    expect(tables, contains(AppDatabase.storyDocumentsTable));
    expect(tables, isNot(contains('story_notes')));
    await db.close();
  });

  test('upgrade to v18 creates pitch_deck_slides with column defaults',
      () async {
    final v2Db = await openV2WithData();
    await v2Db.close();

    final upgraded = await openDatabase(
      dbPath,
      version: AppDatabase.databaseVersion,
      onCreate: AppDatabase.onCreateDb,
      onUpgrade: AppDatabase.onUpgradeDb,
    );

    expect(await tableNames(upgraded),
        contains(AppDatabase.pitchDeckSlidesTable));

    // Only id/projectId/orderIndex/timestamps are required -- the text
    // columns default so a slide can be created empty and filled in.
    await upgraded.insert(AppDatabase.pitchDeckSlidesTable, {
      'id': 'slide1',
      'projectId': 'p1',
      'orderIndex': 0,
      'createdAt': 1000,
      'updatedAt': 1000,
    });

    final slides = await upgraded.query(AppDatabase.pitchDeckSlidesTable);
    expect(slides, hasLength(1));
    expect(slides.first['layout'], 'titleAndBody');
    expect(slides.first['title'], '');
    expect(slides.first['body'], '');
    expect(slides.first['speakerNotes'], '');
    expect(slides.first['imagePath'], isNull);

    // The pre-existing project row is untouched by the v18 step.
    final projects = await upgraded.query('projects');
    expect(projects, hasLength(1));
    expect(projects.first['name'], 'Test Project');

    await upgraded.close();
  });

  test('fresh install includes pitch_deck_slides', () async {
    final db = await openDatabase(
      dbPath,
      version: AppDatabase.databaseVersion,
      onCreate: AppDatabase.onCreateDb,
      onUpgrade: AppDatabase.onUpgradeDb,
    );

    expect(await tableNames(db), contains(AppDatabase.pitchDeckSlidesTable));
    await db.close();
  });

  test('upgrading from v16 drops the superseded story_notes table', () async {
    // A v16 install: story_notes exists, story_documents does not.
    final v16Db = await openDatabase(
      dbPath,
      version: 16,
      onCreate: (db, version) async {
        await _createV2Schema(db, version);
        await db.execute('''
          CREATE TABLE story_notes (
            id TEXT PRIMARY KEY,
            projectId TEXT NOT NULL,
            title TEXT NOT NULL,
            orderIndex INTEGER NOT NULL,
            createdAt INTEGER NOT NULL,
            updatedAt INTEGER NOT NULL
          )
        ''');
      },
    );
    await v16Db.close();

    final upgraded = await openDatabase(
      dbPath,
      version: AppDatabase.databaseVersion,
      onCreate: AppDatabase.onCreateDb,
      onUpgrade: AppDatabase.onUpgradeDb,
    );

    final tables = await tableNames(upgraded);
    expect(tables, contains(AppDatabase.storyDocumentsTable));
    expect(tables, isNot(contains('story_notes')));
    await upgraded.close();
  });
}
