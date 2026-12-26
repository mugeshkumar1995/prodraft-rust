import 'dart:async';
import 'dart:convert';

import 'package:logger/logger.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../project/data/models/project.dart';
import '../../schedule/data/models/schedule_enums.dart';
import 'models/shot.dart';

/// Repository for managing Shot data operations with local SQLite storage.
class ShotListRepository {
  static const _shotsTable = AppDatabase.shotsTable;
  static const _projectsTable = AppDatabase.projectsTable;
  static const _uuid = Uuid();

  final AppDatabase _appDatabase;
  final Logger _logger;

  // One broadcast controller per project. A single shared controller would
  // fan every project's shots out to every listener, so each project card
  // ends up showing whichever project's shots were emitted last -- e.g. all
  // cards reading the same "N Shots" count. Keying by projectId keeps each
  // project's stream isolated.
  final Map<String, StreamController<List<Shot>>> _shotsControllers = {};

  StreamController<List<Shot>> _shotsControllerFor(String projectId) {
    return _shotsControllers.putIfAbsent(
      projectId,
      () => StreamController<List<Shot>>.broadcast(),
    );
  }

  ShotListRepository({required AppDatabase appDatabase, Logger? logger})
      : _appDatabase = appDatabase,
        _logger = logger ?? Logger();

  Future<Database> get _db => _appDatabase.database;

  /// Creates a new shot in SQLite.
  Future<Shot> createShot(Shot shot) async {
    final db = await _db;
    final now = DateTime.now();
    // A UUID (not a timestamp) guarantees no two shots ever collide, even
    // if two creates land in the same microsecond (e.g. a fast
    // double-tap on Save) -- a timestamp-based id would silently
    // overwrite the earlier row via ConflictAlgorithm.replace.
    final id = shot.id.isEmpty ? _uuid.v4() : shot.id;
    final shotWithId = shot.copyWith(
      id: id,
      createdAt: shot.createdAt,
      updatedAt: now,
    );

    await db.insert(
      _shotsTable,
      _toRow(shotWithId),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await _emitProjectShots(shot.projectId);

    _logger.i('Shot created successfully with ID: $id');
    return shotWithId;
  }

  /// Bulk-inserts [shots] in one transaction and notifies listeners once.
  ///
  /// [createShot] re-queries the whole project after every row, which costs
  /// ~50 ms per shot once a project holds a couple of thousand of them --
  /// fine for the Add Shot button, ruinous for an import. Use this for any
  /// path that writes more than a handful of shots at once.
  ///
  /// Shots with an empty [Shot.id] get a fresh UUID, same as [createShot].
  Future<List<Shot>> createShots(List<Shot> shots) async {
    if (shots.isEmpty) {
      return const [];
    }

    final db = await _db;
    final now = DateTime.now();
    final created = [
      for (final shot in shots)
        shot.copyWith(
          id: shot.id.isEmpty ? _uuid.v4() : shot.id,
          updatedAt: now,
        ),
    ];

    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final shot in created) {
        batch.insert(
          _shotsTable,
          _toRow(shot),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });

    for (final projectId in created.map((shot) => shot.projectId).toSet()) {
      await _emitProjectShots(projectId);
    }

    _logger.i('Bulk-created ${created.length} shots');
    return created;
  }

  /// Fetches a single shot by ID.
  Future<Shot?> getShotById(String projectId, String shotId) async {
    final db = await _db;
    final rows = await db.query(
      _shotsTable,
      where: 'projectId = ? AND id = ?',
      whereArgs: [projectId, shotId],
      limit: 1,
    );

    if (rows.isEmpty) {
      return null;
    }

    return _fromRow(rows.first);
  }

  /// Fetches all shots for a project, ordered by scene and order index.
  Future<List<Shot>> fetchShotsByProject(String projectId) async {
    final db = await _db;
    final rows = await db.query(
      _shotsTable,
      where: 'projectId = ?',
      whereArgs: [projectId],
      orderBy: 'sceneNumber ASC, orderIndex ASC, shotNumber ASC',
    );
    return rows.map(_fromRow).toList();
  }

  /// Real-time stream of shots for a project.
  Stream<List<Shot>> watchShotsByProject(String projectId) {
    final controller = _shotsControllerFor(projectId);
    _emitProjectShots(projectId);
    return controller.stream;
  }

  /// Re-runs the query and re-emits, picking up rows written by another
  /// app instance (the stream otherwise only updates on local writes).
  Future<void> refreshShots(String projectId) => _emitProjectShots(projectId);

  /// Updates an existing shot.
  Future<void> updateShot(Shot shot) async {
    final db = await _db;
    final updatedShot = shot.copyWith(updatedAt: DateTime.now());

    await db.update(
      _shotsTable,
      _toRow(updatedShot),
      where: 'projectId = ? AND id = ?',
      whereArgs: [shot.projectId, shot.id],
    );
    await _emitProjectShots(shot.projectId);
  }

  /// Deletes a shot by ID.
  Future<void> deleteShot(String projectId, String shotId) async {
    final db = await _db;
    await db.delete(
      _shotsTable,
      where: 'projectId = ? AND id = ?',
      whereArgs: [projectId, shotId],
    );
    await _emitProjectShots(projectId);
  }

  /// Reorders shots within a scene.
  Future<void> reorderShots(
    String projectId,
    Map<String, int> shotIdToOrderIndex,
  ) async {
    final db = await _db;
    final batch = db.batch();
    final updatedAt = DateTime.now().millisecondsSinceEpoch;

    for (final entry in shotIdToOrderIndex.entries) {
      batch.update(
        _shotsTable,
        {
          'orderIndex': entry.value,
          'updatedAt': updatedAt,
        },
        where: 'projectId = ? AND id = ?',
        whereArgs: [projectId, entry.key],
      );
    }

    await batch.commit(noResult: true);
    await _emitProjectShots(projectId);
  }

  /// Duplicates an existing shot with an incremented shot number.
  Future<Shot> duplicateShot(Shot originalShot) async {
    final duplicatedShot = originalShot.copyWith(
      id: '',
      shotNumber: originalShot.shotNumber + 1,
      // Built-in "Planned" status's key -- see OptionRepository's seed data.
      status: 'planned',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    return createShot(duplicatedShot);
  }

  /// Fetches shots filtered by status (an [OptionValue.key]).
  Future<List<Shot>> fetchShotsByStatus(
    String projectId,
    String statusKey,
  ) async {
    final db = await _db;
    final rows = await db.query(
      _shotsTable,
      where: 'projectId = ? AND status = ?',
      whereArgs: [projectId, statusKey],
      orderBy: 'sceneNumber ASC, orderIndex ASC, shotNumber ASC',
    );
    return rows.map(_fromRow).toList();
  }

  /// Fetches shots for a specific shoot day.
  Future<List<Shot>> fetchShotsByDay(String projectId, int dayNumber) async {
    final db = await _db;
    final rows = await db.query(
      _shotsTable,
      where: 'projectId = ? AND dayNumber = ?',
      whereArgs: [projectId, dayNumber],
      orderBy: 'orderIndex ASC, shotNumber ASC',
    );
    return rows.map(_fromRow).toList();
  }

  /// Calculates total estimated duration for a list of shots.
  static int calculateTotalDuration(List<Shot> shots) {
    return shots.fold(0, (sum, shot) => sum + shot.estimatedDuration);
  }

  /// Gets unique locations from a list of shots.
  static List<String> getUniqueLocations(List<Shot> shots) {
    final locations = <String>{};
    for (final shot in shots) {
      if (shot.location.isNotEmpty) {
        locations.add(shot.location);
      }
    }
    return locations.toList()..sort();
  }

  /// Gets unique characters from a list of shots.
  static List<String> getUniqueCharacters(List<Shot> shots) {
    final characters = <String>{};
    for (final shot in shots) {
      characters.addAll(shot.characters);
    }
    return characters.toList()..sort();
  }

  Future<void> _emitProjectShots(String projectId) async {
    final controller = _shotsControllerFor(projectId);
    try {
      final shots = await fetchShotsByProject(projectId);
      if (!controller.isClosed) {
        controller.add(shots);
      }
    } catch (error, stackTrace) {
      _logger.e('SQLite stream error', error: error, stackTrace: stackTrace);
      if (!controller.isClosed) {
        controller.addError(error, stackTrace);
      }
    }
  }

  Map<String, Object?> _toRow(Shot shot) {
    return {
      'id': shot.id,
      'projectId': shot.projectId,
      'sceneNumber': shot.sceneNumber,
      'shotNumber': shot.shotNumber,
      'shotType': shot.shotType,
      'cameraAngle': shot.cameraAngle,
      'cameraMovement': shot.cameraMovement,
      'description': shot.description,
      'location': shot.location,
      'characters': jsonEncode(shot.characters),
      'equipment': jsonEncode(shot.equipment),
      'estimatedDuration': shot.estimatedDuration,
      'status': shot.status,
      'referenceImageUrl': shot.referenceImageUrl,
      'notes': shot.notes,
      'dayNumber': shot.dayNumber,
      'intExt': shot.intExt.name,
      'dayNight': shot.dayNight.name,
      'soundRequired': shot.soundRequired ? 1 : 0,
      'setupTimeMinutes': shot.setupTimeMinutes,
      'setupTimeExtraSeconds': shot.setupTimeExtraSeconds,
      'shootTimeMinutes': shot.shootTimeMinutes,
      'shootTimeExtraSeconds': shot.shootTimeExtraSeconds,
      'orderIndex': shot.orderIndex,
      'customTagValues': jsonEncode(shot.customTagValues),
      'priority': shot.priority,
      'createdAt': shot.createdAt.millisecondsSinceEpoch,
      'updatedAt': shot.updatedAt.millisecondsSinceEpoch,
    };
  }

  Shot _fromRow(Map<String, Object?> row) {
    return Shot(
      id: row['id']! as String,
      projectId: row['projectId']! as String,
      sceneNumber: row['sceneNumber']! as String,
      shotNumber: row['shotNumber']! as int,
      shotType: row['shotType']! as String,
      cameraAngle: row['cameraAngle']! as String,
      cameraMovement: row['cameraMovement']! as String,
      description: row['description']! as String,
      location: row['location']! as String,
      characters: _decodeStringList(row['characters']),
      equipment: _decodeStringList(row['equipment']),
      estimatedDuration: row['estimatedDuration']! as int,
      status: row['status']! as String,
      referenceImageUrl: row['referenceImageUrl'] as String?,
      notes: row['notes'] as String?,
      dayNumber: row['dayNumber'] as int?,
      intExt: row['intExt'] != null
          ? _enumFromName(IntExt.values, row['intExt'] as String)
          : IntExt.interior,
      dayNight: row['dayNight'] != null
          ? _enumFromName(DayNight.values, row['dayNight'] as String)
          : DayNight.day,
      soundRequired: (row['soundRequired'] as int? ?? 1) == 1,
      setupTimeMinutes: row['setupTimeMinutes'] as int? ?? 0,
      setupTimeExtraSeconds: row['setupTimeExtraSeconds'] as int? ?? 0,
      shootTimeMinutes: row['shootTimeMinutes'] as int? ?? 0,
      shootTimeExtraSeconds: row['shootTimeExtraSeconds'] as int? ?? 0,
      orderIndex: row['orderIndex']! as int,
      customTagValues: _decodeStringListMap(row['customTagValues']),
      priority: row['priority'] as int?,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row['createdAt']! as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updatedAt']! as int),
    );
  }

  List<String> _decodeStringList(Object? rawValue) {
    if (rawValue == null || rawValue == '') {
      return [];
    }
    final decoded = jsonDecode(rawValue as String) as List<dynamic>;
    return decoded.map((value) => value.toString()).toList();
  }

  Map<String, List<String>> _decodeStringListMap(Object? rawValue) {
    if (rawValue == null || rawValue == '') {
      return {};
    }
    final decoded = jsonDecode(rawValue as String) as Map<String, dynamic>;
    return decoded.map(
      (key, value) => MapEntry(
        key,
        (value as List<dynamic>).map((v) => v.toString()).toList(),
      ),
    );
  }

  T _enumFromName<T extends Enum>(List<T> values, String name) {
    return values.firstWhere((value) => value.name == name);
  }

  // Projects Operations
  final StreamController<List<Project>> _projectsController =
      StreamController<List<Project>>.broadcast();

  Stream<List<Project>> watchProjects() {
    _emitProjects();
    return _projectsController.stream;
  }

  /// Re-runs the query and re-emits, picking up rows written by another
  /// app instance (the stream otherwise only updates on local writes).
  Future<void> refreshProjects() => _emitProjects();

  Future<void> _emitProjects() async {
    try {
      final projects = await fetchProjects();
      if (!_projectsController.isClosed) {
        _projectsController.add(projects);
      }
    } catch (error, stackTrace) {
      _logger.e('SQLite projects stream error', error: error, stackTrace: stackTrace);
      if (!_projectsController.isClosed) {
        _projectsController.addError(error, stackTrace);
      }
    }
  }

  Future<Project> createProject(Project project) async {
    final db = await _db;
    final now = DateTime.now();
    final id = project.id.isEmpty ? _uuid.v4() : project.id;
    final projectWithId = project.copyWith(
      id: id,
      createdAt: project.createdAt,
      updatedAt: now,
    );

    await db.insert(
      _projectsTable,
      _projectToRow(projectWithId),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await _emitProjects();
    _logger.i('Project created successfully with ID: $id');
    return projectWithId;
  }

  Future<Project?> getProjectById(String projectId) async {
    final db = await _db;
    final rows = await db.query(
      _projectsTable,
      where: 'id = ?',
      whereArgs: [projectId],
      limit: 1,
    );

    if (rows.isEmpty) {
      return null;
    }

    return _projectFromRow(rows.first);
  }

  Future<List<Project>> fetchProjects() async {
    final db = await _db;
    final rows = await db.query(
      _projectsTable,
      orderBy: 'createdAt DESC',
    );
    return rows.map(_projectFromRow).toList();
  }

  Future<void> updateProject(Project project) async {
    final db = await _db;
    final updatedProject = project.copyWith(updatedAt: DateTime.now());

    await db.update(
      _projectsTable,
      _projectToRow(updatedProject),
      where: 'id = ?',
      whereArgs: [project.id],
    );
    await _emitProjects();
    _logger.i('Project updated successfully with ID: ${project.id}');
  }

  Future<void> deleteProject(String projectId) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete(
        _shotsTable,
        where: 'projectId = ?',
        whereArgs: [projectId],
      );
      await txn.delete(
        _projectsTable,
        where: 'id = ?',
        whereArgs: [projectId],
      );
    });
    await _emitProjects();
    await _emitProjectShots(projectId);
    _logger.i('Project and associated shots deleted successfully with ID: $projectId');
  }

  Map<String, Object?> _projectToRow(Project project) {
    return {
      'id': project.id,
      'name': project.name,
      'description': project.description,
      'createdAt': project.createdAt.millisecondsSinceEpoch,
      'updatedAt': project.updatedAt.millisecondsSinceEpoch,
      'scriptPdfPath': project.scriptPdfPath,
    };
  }

  Project _projectFromRow(Map<String, Object?> row) {
    return Project(
      id: row['id']! as String,
      name: row['name']! as String,
      description: row['description']! as String,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row['createdAt']! as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updatedAt']! as int),
      scriptPdfPath: row['scriptPdfPath'] as String?,
    );
  }
}