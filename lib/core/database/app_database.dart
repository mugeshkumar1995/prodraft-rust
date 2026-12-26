import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:logger/logger.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

/// Shared SQLite database for all ProDraft features.
///
/// Owns the schema, migrations, and connection lifecycle. Feature
/// repositories receive an [AppDatabase] and call [database] for access.
class AppDatabase {
  static const databaseName = 'prodraft.db';
  static const databaseVersion = 18;

  static const projectsTable = 'projects';
  static const shotsTable = 'shots';
  static const screenplayDocumentsTable = 'screenplay_documents';
  static const screenplayElementsTable = 'screenplay_elements';
  static const storyboardPanelsTable = 'storyboard_panels';
  static const scheduleDaysTable = 'schedule_days';
  static const scheduleStripsTable = 'schedule_strips';
  static const tagCategoriesTable = 'tag_categories';
  static const tagValuesTable = 'tag_values';
  static const optionValuesTable = 'option_values';
  static const callSheetsTable = 'call_sheets';
  static const callSheetScenesTable = 'call_sheet_scenes';
  static const callSheetCastTable = 'call_sheet_cast';
  static const callSheetCrewTable = 'call_sheet_crew';
  static const budgetCategoriesTable = 'budget_categories';
  static const budgetLineItemsTable = 'budget_line_items';
  static const contactsTable = 'contacts';
  static const locationsTable = 'locations';
  static const locationPhotosTable = 'location_photos';
  static const equipmentItemsTable = 'equipment_items';
  static const continuityEntriesTable = 'continuity_entries';
  static const remindersTable = 'reminders';
  static const storyDocumentsTable = 'story_documents';
  static const pitchDeckSlidesTable = 'pitch_deck_slides';

  final Logger _logger;

  // Memoizes the in-flight open, not just the resolved Database -- multiple
  // repositories (ShotListRepository, TagRepository, ...) can call
  // `database` concurrently on first use (e.g. several providers reading it
  // while building the same screen). Memoizing only the resolved value
  // would let those concurrent calls race past the `_database != null`
  // check before the first one finishes opening, each independently
  // calling `openDatabase` and running onCreate/onUpgrade a second time.
  Future<Database>? _databaseFuture;

  AppDatabase({Logger? logger}) : _logger = logger ?? Logger();

  Future<Database> get database {
    return _databaseFuture ??= _openDatabase();
  }

  Future<Database> _openDatabase() async {
    final path = await _databasePath();
    await _backupBeforeMigration(path);

    return openDatabase(
      path,
      version: databaseVersion,
      onCreate: onCreateDb,
      onUpgrade: onUpgradeDb,
    );
  }

  /// Directory that holds the database (and, on Windows, all app data).
  Future<String> _databasePath() async {
    if (!kIsWeb && Platform.isWindows) {
      final docDir = await getApplicationDocumentsDirectory();
      final dir = Directory(p.join(docDir.path, 'ProDraft'));
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return p.join(dir.path, databaseName);
    }
    final databasePath = await getDatabasesPath();
    return p.join(databasePath, databaseName);
  }

  /// Copies the database file aside before a schema upgrade so user data
  /// survives a failed migration.
  Future<void> _backupBeforeMigration(String path) async {
    if (kIsWeb) {
      // No filesystem on web; the IndexedDB-backed database cannot be
      // copied aside as a file.
      return;
    }
    try {
      final file = File(path);
      if (!await file.exists()) {
        return;
      }

      // Open without a version so no migration callbacks run.
      final probe = await openDatabase(path);
      final rows = await probe.rawQuery('PRAGMA user_version');
      final currentVersion = (rows.first.values.first as int?) ?? 0;
      await probe.close();

      if (currentVersion > 0 && currentVersion < databaseVersion) {
        final backupPath =
            p.join(p.dirname(path), 'prodraft.backup.v$currentVersion.db');
        await file.copy(backupPath);
        _logger.i('Database backed up to $backupPath before migration');
      }
    } catch (error, stackTrace) {
      // A failed backup must not block opening the database.
      _logger.w('Database backup skipped', error: error, stackTrace: stackTrace);
    }
  }

  /// Fresh-install schema. Static so migration tests can drive it directly.
  static Future<void> onCreateDb(Database db, int version) async {
    await db.execute('''
      CREATE TABLE $projectsTable (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        description TEXT NOT NULL,
        createdAt INTEGER NOT NULL,
        updatedAt INTEGER NOT NULL,
        scriptPdfPath TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE $shotsTable (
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
        intExt TEXT NOT NULL DEFAULT 'interior',
        dayNight TEXT NOT NULL DEFAULT 'day',
        soundRequired INTEGER NOT NULL DEFAULT 1,
        setupTimeMinutes INTEGER NOT NULL DEFAULT 0,
        setupTimeExtraSeconds INTEGER NOT NULL DEFAULT 0,
        shootTimeMinutes INTEGER NOT NULL DEFAULT 0,
        shootTimeExtraSeconds INTEGER NOT NULL DEFAULT 0,
        orderIndex INTEGER NOT NULL,
        customTagValues TEXT NOT NULL DEFAULT '{}',
        priority INTEGER,
        createdAt INTEGER NOT NULL,
        updatedAt INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_shots_project_scene_order '
      'ON $shotsTable(projectId, sceneNumber, orderIndex)',
    );
    await _createV3Tables(db);
    await _createV6Tables(db);
    await _createV7Tables(db);
    await _addPanelProductionColumns(db);
    await _createV11Tables(db);
    await _createV12Tables(db);
    await _createV13Tables(db);
    await _createV14Tables(db);
    await _addV14Columns(db);
    await _addV15Columns(db);
    await _createV17Tables(db);
    await _createV18Tables(db);
  }

  /// Version upgrades. Static so migration tests can drive it directly.
  static Future<void> onUpgradeDb(
      Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS $projectsTable (
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          description TEXT NOT NULL,
          createdAt INTEGER NOT NULL,
          updatedAt INTEGER NOT NULL
        )
      ''');
    }
    if (oldVersion < 3) {
      await _createV3Tables(db);
    }
    if (oldVersion < 4) {
      await _addShotProductionColumns(db);
    }
    if (oldVersion < 5) {
      await _addProjectScriptPdfColumn(db);
    }
    if (oldVersion < 6) {
      await _createV6Tables(db);
      await _addShotCustomTagValuesColumn(db);
      await _seedBuiltInTagCategories(db);
    }
    if (oldVersion < 7) {
      await _createV7Tables(db);
    }
    if (oldVersion < 8) {
      await _addPanelProductionColumns(db);
    }
    if (oldVersion < 9) {
      await _addShotPriorityColumn(db);
    }
    if (oldVersion < 10) {
      await _addShotTimeSecondsColumns(db);
    }
    if (oldVersion < 11) {
      await _createV11Tables(db);
    }
    if (oldVersion < 12) {
      await _createV12Tables(db);
    }
    if (oldVersion < 13) {
      await _createV13Tables(db);
    }
    if (oldVersion < 14) {
      await _createV14Tables(db);
      await _addV14Columns(db);
    }
    if (oldVersion < 15) {
      await _addV15Columns(db);
    }
    if (oldVersion < 17) {
      await _createV17Tables(db);
    }
    if (oldVersion < 18) {
      await _createV18Tables(db);
    }
  }

  /// Pitch deck slides, introduced in version 18.
  ///
  /// One row per slide. [layout] is a `PitchDeckSlideLayout` name and
  /// decides which of title/body/imagePath the slide actually renders --
  /// they're all kept on every row so switching layout in the inspector
  /// never discards what the user already typed.
  static Future<void> _createV18Tables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $pitchDeckSlidesTable (
        id TEXT PRIMARY KEY,
        projectId TEXT NOT NULL,
        layout TEXT NOT NULL DEFAULT 'titleAndBody',
        title TEXT NOT NULL DEFAULT '',
        body TEXT NOT NULL DEFAULT '',
        imagePath TEXT,
        speakerNotes TEXT NOT NULL DEFAULT '',
        orderIndex INTEGER NOT NULL,
        createdAt INTEGER NOT NULL,
        updatedAt INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_pitch_deck_slides_project_order '
      'ON $pitchDeckSlidesTable(projectId, orderIndex)',
    );
  }

  /// The project's plain-text story page, introduced in version 17.
  ///
  /// Supersedes v16's `story_notes` (a card-per-note board that was never
  /// reachable from the UI, so it can be dropped rather than migrated).
  /// One row per project, keyed by projectId so saving is a plain upsert.
  static Future<void> _createV17Tables(DatabaseExecutor db) async {
    await db.execute('DROP TABLE IF EXISTS story_notes');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $storyDocumentsTable (
        projectId TEXT PRIMARY KEY,
        body TEXT NOT NULL DEFAULT '',
        updatedAt INTEGER NOT NULL
      )
    ''');
  }

  /// Continuity log entries and project reminders, introduced in version 14.
  static Future<void> _createV14Tables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $continuityEntriesTable (
        id TEXT PRIMARY KEY,
        projectId TEXT NOT NULL,
        itemName TEXT NOT NULL,
        category TEXT NOT NULL DEFAULT '',
        sceneNumber TEXT NOT NULL DEFAULT '',
        dayNumber INTEGER,
        description TEXT NOT NULL DEFAULT '',
        imagePath TEXT,
        orderIndex INTEGER NOT NULL,
        createdAt INTEGER NOT NULL,
        updatedAt INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_continuity_entries_project_item '
      'ON $continuityEntriesTable(projectId, itemName)',
    );
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $remindersTable (
        id TEXT PRIMARY KEY,
        projectId TEXT NOT NULL,
        title TEXT NOT NULL,
        dueDate INTEGER,
        notes TEXT NOT NULL DEFAULT '',
        done INTEGER NOT NULL DEFAULT 0,
        orderIndex INTEGER NOT NULL,
        createdAt INTEGER NOT NULL,
        updatedAt INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_reminders_project '
      'ON $remindersTable(projectId)',
    );
  }

  /// Version 14 columns on existing tables: contact unavailable dates (JSON
  /// array of yyyy-MM-dd strings) for availability/conflict checks, the
  /// date a budget line item's actual amount was spent (burn-rate report),
  /// and location permit expiry (alerts).
  static Future<void> _addV14Columns(DatabaseExecutor db) async {
    await db.execute(
      "ALTER TABLE $contactsTable ADD COLUMN unavailableDates TEXT NOT NULL DEFAULT '[]'",
    );
    await db.execute(
      'ALTER TABLE $budgetLineItemsTable ADD COLUMN actualDate INTEGER',
    );
    await db.execute(
      'ALTER TABLE $locationsTable ADD COLUMN permitExpiresAt INTEGER',
    );
  }

  /// Author and copyright year on the screenplay title page, introduced in
  /// version 15.
  static Future<void> _addV15Columns(DatabaseExecutor db) async {
    await db.execute(
      "ALTER TABLE $screenplayDocumentsTable ADD COLUMN author TEXT NOT NULL DEFAULT ''",
    );
    await db.execute(
      'ALTER TABLE $screenplayDocumentsTable ADD COLUMN copyrightYear INTEGER',
    );
  }

  /// Contacts, scouted locations (with photos), and per-day equipment
  /// checklist items, introduced in version 13.
  static Future<void> _createV13Tables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $contactsTable (
        id TEXT PRIMARY KEY,
        projectId TEXT NOT NULL,
        name TEXT NOT NULL,
        type TEXT NOT NULL,
        role TEXT NOT NULL DEFAULT '',
        phone TEXT NOT NULL DEFAULT '',
        email TEXT NOT NULL DEFAULT '',
        emergencyName TEXT NOT NULL DEFAULT '',
        emergencyPhone TEXT NOT NULL DEFAULT '',
        notes TEXT NOT NULL DEFAULT '',
        orderIndex INTEGER NOT NULL,
        createdAt INTEGER NOT NULL,
        updatedAt INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_contacts_project '
      'ON $contactsTable(projectId)',
    );
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $locationsTable (
        id TEXT PRIMARY KEY,
        projectId TEXT NOT NULL,
        name TEXT NOT NULL,
        address TEXT NOT NULL DEFAULT '',
        permitStatus TEXT NOT NULL DEFAULT 'none',
        notes TEXT NOT NULL DEFAULT '',
        orderIndex INTEGER NOT NULL,
        createdAt INTEGER NOT NULL,
        updatedAt INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_locations_project '
      'ON $locationsTable(projectId)',
    );
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $locationPhotosTable (
        id TEXT PRIMARY KEY,
        projectId TEXT NOT NULL,
        locationId TEXT NOT NULL,
        imagePath TEXT NOT NULL,
        orderIndex INTEGER NOT NULL,
        createdAt INTEGER NOT NULL,
        updatedAt INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_location_photos_project_location '
      'ON $locationPhotosTable(projectId, locationId)',
    );
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $equipmentItemsTable (
        id TEXT PRIMARY KEY,
        projectId TEXT NOT NULL,
        dayId TEXT,
        name TEXT NOT NULL,
        checked INTEGER NOT NULL DEFAULT 0,
        notes TEXT NOT NULL DEFAULT '',
        orderIndex INTEGER NOT NULL,
        createdAt INTEGER NOT NULL,
        updatedAt INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_equipment_items_project_day '
      'ON $equipmentItemsTable(projectId, dayId)',
    );
  }

  /// Budget categories and line items, introduced in version 12.
  static Future<void> _createV12Tables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $budgetCategoriesTable (
        id TEXT PRIMARY KEY,
        projectId TEXT NOT NULL,
        name TEXT NOT NULL,
        orderIndex INTEGER NOT NULL,
        createdAt INTEGER NOT NULL,
        updatedAt INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_budget_categories_project '
      'ON $budgetCategoriesTable(projectId)',
    );
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $budgetLineItemsTable (
        id TEXT PRIMARY KEY,
        projectId TEXT NOT NULL,
        categoryId TEXT NOT NULL,
        description TEXT NOT NULL,
        budgetedAmount REAL NOT NULL,
        actualAmount REAL NOT NULL,
        notes TEXT NOT NULL,
        orderIndex INTEGER NOT NULL,
        createdAt INTEGER NOT NULL,
        updatedAt INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_budget_line_items_project_category '
      'ON $budgetLineItemsTable(projectId, categoryId)',
    );
  }

  /// Adds the Priority column to shots, introduced in version 9.
  static Future<void> _addShotPriorityColumn(DatabaseExecutor db) async {
    await db.execute(
      'ALTER TABLE $shotsTable ADD COLUMN priority INTEGER',
    );
  }

  /// Adds the seconds-remainder columns for Setup/Shoot Time, introduced in
  /// version 10 so those fields can track mm:ss instead of whole minutes.
  static Future<void> _addShotTimeSecondsColumns(DatabaseExecutor db) async {
    await db.execute(
      'ALTER TABLE $shotsTable ADD COLUMN setupTimeExtraSeconds INTEGER NOT NULL DEFAULT 0',
    );
    await db.execute(
      'ALTER TABLE $shotsTable ADD COLUMN shootTimeExtraSeconds INTEGER NOT NULL DEFAULT 0',
    );
  }

  /// Adds camera direction and voiceover/dialogue annotation columns to
  /// storyboard panels, introduced in version 8.
  static Future<void> _addPanelProductionColumns(DatabaseExecutor db) async {
    await db.execute(
      "ALTER TABLE $storyboardPanelsTable ADD COLUMN cameraDirection TEXT NOT NULL DEFAULT ''",
    );
    await db.execute(
      "ALTER TABLE $storyboardPanelsTable ADD COLUMN voiceover TEXT NOT NULL DEFAULT ''",
    );
  }

  /// Master lists for the shot list's Status/Shot Size/Shot Type/Movement
  /// dropdowns, introduced in version 7. Values are seeded lazily per
  /// project by `OptionRepository` (mirroring how `_createV6Tables`'s
  /// tag_categories/tag_values are seeded lazily by `TagRepository`), so no
  /// backfill runs here.
  static Future<void> _createV7Tables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $optionValuesTable (
        id TEXT PRIMARY KEY,
        field TEXT NOT NULL,
        projectId TEXT NOT NULL,
        key TEXT NOT NULL,
        label TEXT NOT NULL,
        colorValue INTEGER,
        isBuiltIn INTEGER NOT NULL,
        orderIndex INTEGER NOT NULL,
        createdAt INTEGER NOT NULL,
        updatedAt INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_option_values_project_field '
      'ON $optionValuesTable(projectId, field, orderIndex)',
    );
  }

  /// Cast/Location master lists (built-in, per project) plus the generic
  /// custom-category tables, introduced in version 6.
  static Future<void> _createV6Tables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tagCategoriesTable (
        id TEXT PRIMARY KEY,
        projectId TEXT NOT NULL,
        kind TEXT NOT NULL,
        name TEXT NOT NULL,
        allowMultiple INTEGER NOT NULL DEFAULT 1,
        orderIndex INTEGER NOT NULL,
        createdAt INTEGER NOT NULL,
        updatedAt INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_tag_categories_project '
      'ON $tagCategoriesTable(projectId)',
    );
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tagValuesTable (
        id TEXT PRIMARY KEY,
        categoryId TEXT NOT NULL,
        projectId TEXT NOT NULL,
        name TEXT NOT NULL,
        orderIndex INTEGER NOT NULL,
        createdAt INTEGER NOT NULL,
        updatedAt INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_tag_values_category '
      'ON $tagValuesTable(categoryId, orderIndex)',
    );
  }

  /// Adds the column that stores a shot's selected values for user-defined
  /// custom categories, introduced in version 6.
  static Future<void> _addShotCustomTagValuesColumn(DatabaseExecutor db) async {
    await db.execute(
      "ALTER TABLE $shotsTable ADD COLUMN customTagValues TEXT NOT NULL DEFAULT '{}'",
    );
  }

  /// Seeds the built-in Cast/Location categories for every existing project
  /// and backfills their values from whatever locations/characters are
  /// already typed into that project's shots, so nothing a user already
  /// entered disappears once Cast/Location become managed master lists.
  /// Idempotent: skips a project that already has a category of that kind.
  static Future<void> _seedBuiltInTagCategories(DatabaseExecutor db) async {
    final projects = await db.query(projectsTable, columns: ['id']);
    final now = DateTime.now().millisecondsSinceEpoch;

    for (final projectRow in projects) {
      final projectId = projectRow['id']! as String;

      final existingKinds = (await db.query(
        tagCategoriesTable,
        columns: ['kind'],
        where: 'projectId = ?',
        whereArgs: [projectId],
      ))
          .map((row) => row['kind'] as String)
          .toSet();

      String? castCategoryId;
      String? locationCategoryId;

      if (!existingKinds.contains('cast')) {
        castCategoryId = '$projectId-cast-category';
        await db.insert(tagCategoriesTable, {
          'id': castCategoryId,
          'projectId': projectId,
          'kind': 'cast',
          'name': 'Cast',
          'allowMultiple': 1,
          'orderIndex': -2,
          'createdAt': now,
          'updatedAt': now,
        });
      }
      if (!existingKinds.contains('location')) {
        locationCategoryId = '$projectId-location-category';
        await db.insert(tagCategoriesTable, {
          'id': locationCategoryId,
          'projectId': projectId,
          'kind': 'location',
          'name': 'Location',
          'allowMultiple': 0,
          'orderIndex': -1,
          'createdAt': now,
          'updatedAt': now,
        });
      }

      if (castCategoryId == null && locationCategoryId == null) continue;

      final shotRows = await db.query(
        shotsTable,
        columns: ['location', 'characters'],
        where: 'projectId = ?',
        whereArgs: [projectId],
      );

      if (castCategoryId != null) {
        final names = <String>{};
        for (final row in shotRows) {
          final raw = row['characters'] as String?;
          if (raw == null || raw.isEmpty) continue;
          for (final value in (jsonDecode(raw) as List<dynamic>)) {
            final name = value.toString().trim();
            if (name.isNotEmpty) names.add(name);
          }
        }
        var order = 0;
        for (final name in names.toList()..sort()) {
          await db.insert(tagValuesTable, {
            'id': '$castCategoryId-${order + 1}',
            'categoryId': castCategoryId,
            'projectId': projectId,
            'name': name,
            'orderIndex': order,
            'createdAt': now,
            'updatedAt': now,
          });
          order++;
        }
      }

      if (locationCategoryId != null) {
        final names = <String>{};
        for (final row in shotRows) {
          final name = (row['location'] as String? ?? '').trim();
          if (name.isNotEmpty) names.add(name);
        }
        var order = 0;
        for (final name in names.toList()..sort()) {
          await db.insert(tagValuesTable, {
            'id': '$locationCategoryId-${order + 1}',
            'categoryId': locationCategoryId,
            'projectId': projectId,
            'name': name,
            'orderIndex': order,
            'createdAt': now,
            'updatedAt': now,
          });
          order++;
        }
      }
    }
  }

  /// Adds the imported-script-PDF path column introduced in version 5,
  /// replacing the removed screenplay editor.
  static Future<void> _addProjectScriptPdfColumn(DatabaseExecutor db) async {
    await db.execute(
      'ALTER TABLE $projectsTable ADD COLUMN scriptPdfPath TEXT',
    );
  }

  /// Adds the INT/EXT, day/night, sound, and setup/shoot time columns
  /// introduced in version 4, matching fields already in $scheduleStripsTable.
  static Future<void> _addShotProductionColumns(DatabaseExecutor db) async {
    await db.execute(
      "ALTER TABLE $shotsTable ADD COLUMN intExt TEXT NOT NULL DEFAULT 'interior'",
    );
    await db.execute(
      "ALTER TABLE $shotsTable ADD COLUMN dayNight TEXT NOT NULL DEFAULT 'day'",
    );
    await db.execute(
      'ALTER TABLE $shotsTable ADD COLUMN soundRequired INTEGER NOT NULL DEFAULT 1',
    );
    await db.execute(
      'ALTER TABLE $shotsTable ADD COLUMN setupTimeMinutes INTEGER NOT NULL DEFAULT 0',
    );
    await db.execute(
      'ALTER TABLE $shotsTable ADD COLUMN shootTimeMinutes INTEGER NOT NULL DEFAULT 0',
    );
  }

  /// Screenplay, storyboard, and schedule tables introduced in version 3.
  static Future<void> _createV3Tables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $screenplayDocumentsTable (
        id TEXT PRIMARY KEY,
        projectId TEXT NOT NULL,
        title TEXT NOT NULL,
        createdAt INTEGER NOT NULL,
        updatedAt INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $screenplayElementsTable (
        id TEXT PRIMARY KEY,
        documentId TEXT NOT NULL,
        projectId TEXT NOT NULL,
        type TEXT NOT NULL,
        content TEXT NOT NULL,
        orderIndex INTEGER NOT NULL,
        createdAt INTEGER NOT NULL,
        updatedAt INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_elements_doc_order '
      'ON $screenplayElementsTable(documentId, orderIndex)',
    );
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $storyboardPanelsTable (
        id TEXT PRIMARY KEY,
        projectId TEXT NOT NULL,
        sceneNumber TEXT NOT NULL,
        shotId TEXT,
        imagePath TEXT,
        description TEXT NOT NULL DEFAULT '',
        orderIndex INTEGER NOT NULL,
        createdAt INTEGER NOT NULL,
        updatedAt INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_panels_project_scene_order '
      'ON $storyboardPanelsTable(projectId, sceneNumber, orderIndex)',
    );
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $scheduleDaysTable (
        id TEXT PRIMARY KEY,
        projectId TEXT NOT NULL,
        dayNumber INTEGER NOT NULL,
        date INTEGER,
        callTime TEXT,
        location TEXT NOT NULL DEFAULT '',
        notes TEXT NOT NULL DEFAULT '',
        orderIndex INTEGER NOT NULL,
        createdAt INTEGER NOT NULL,
        updatedAt INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $scheduleStripsTable (
        id TEXT PRIMARY KEY,
        projectId TEXT NOT NULL,
        dayId TEXT,
        sceneNumber TEXT NOT NULL,
        intExt TEXT NOT NULL,
        dayNight TEXT NOT NULL,
        description TEXT NOT NULL DEFAULT '',
        estimatedMinutes INTEGER NOT NULL DEFAULT 0,
        orderIndex INTEGER NOT NULL,
        createdAt INTEGER NOT NULL,
        updatedAt INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_strips_project_day_order '
      'ON $scheduleStripsTable(projectId, dayId, orderIndex)',
    );
  }

  /// Call sheet tables introduced in version 11: one header row per shoot
  /// day plus its scenes/cast/crew rows, each scoped by callSheetId.
  static Future<void> _createV11Tables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $callSheetsTable (
        id TEXT PRIMARY KEY,
        projectId TEXT NOT NULL,
        dayNumber INTEGER NOT NULL,
        date INTEGER,
        generalCallTime TEXT,
        location TEXT NOT NULL DEFAULT '',
        locationNotes TEXT NOT NULL DEFAULT '',
        breakfast TEXT NOT NULL DEFAULT '',
        lunch TEXT NOT NULL DEFAULT '',
        sunrise TEXT NOT NULL DEFAULT '',
        sunset TEXT NOT NULL DEFAULT '',
        weather TEXT NOT NULL DEFAULT '',
        nearestHospital TEXT NOT NULL DEFAULT '',
        notes TEXT NOT NULL DEFAULT '',
        orderIndex INTEGER NOT NULL,
        createdAt INTEGER NOT NULL,
        updatedAt INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $callSheetScenesTable (
        id TEXT PRIMARY KEY,
        callSheetId TEXT NOT NULL,
        projectId TEXT NOT NULL,
        sceneNumber TEXT NOT NULL DEFAULT '',
        setDescription TEXT NOT NULL DEFAULT '',
        characters TEXT NOT NULL DEFAULT '',
        dayNight TEXT NOT NULL DEFAULT '',
        pages TEXT NOT NULL DEFAULT '',
        locationNotes TEXT NOT NULL DEFAULT '',
        orderIndex INTEGER NOT NULL,
        createdAt INTEGER NOT NULL,
        updatedAt INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_call_sheet_scenes_sheet_order '
      'ON $callSheetScenesTable(callSheetId, orderIndex)',
    );
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $callSheetCastTable (
        id TEXT PRIMARY KEY,
        callSheetId TEXT NOT NULL,
        projectId TEXT NOT NULL,
        castName TEXT NOT NULL DEFAULT '',
        character TEXT NOT NULL DEFAULT '',
        callTime TEXT NOT NULL DEFAULT '',
        specialInstructions TEXT NOT NULL DEFAULT '',
        orderIndex INTEGER NOT NULL,
        createdAt INTEGER NOT NULL,
        updatedAt INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_call_sheet_cast_sheet_order '
      'ON $callSheetCastTable(callSheetId, orderIndex)',
    );
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $callSheetCrewTable (
        id TEXT PRIMARY KEY,
        callSheetId TEXT NOT NULL,
        projectId TEXT NOT NULL,
        position TEXT NOT NULL DEFAULT '',
        name TEXT NOT NULL DEFAULT '',
        phone TEXT NOT NULL DEFAULT '',
        email TEXT NOT NULL DEFAULT '',
        callTime TEXT NOT NULL DEFAULT '',
        orderIndex INTEGER NOT NULL,
        createdAt INTEGER NOT NULL,
        updatedAt INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_call_sheet_crew_sheet_order '
      'ON $callSheetCrewTable(callSheetId, orderIndex)',
    );
  }

  Future<void> close() async {
    final pending = _databaseFuture;
    _databaseFuture = null;
    if (pending != null) {
      await (await pending).close();
    }
  }
}
