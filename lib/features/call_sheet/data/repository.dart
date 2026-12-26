import 'dart:async';

import 'package:logger/logger.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import 'models/call_sheet.dart';
import 'models/call_sheet_cast_member.dart';
import 'models/call_sheet_crew_member.dart';
import 'models/call_sheet_scene.dart';

/// Repository for call sheets and their scene/cast/crew rows.
class CallSheetRepository {
  static const _sheetsTable = AppDatabase.callSheetsTable;
  static const _scenesTable = AppDatabase.callSheetScenesTable;
  static const _castTable = AppDatabase.callSheetCastTable;
  static const _crewTable = AppDatabase.callSheetCrewTable;
  static const _uuid = Uuid();

  final AppDatabase _appDatabase;
  final Logger _logger;
  final StreamController<List<CallSheet>> _sheetsController =
      StreamController<List<CallSheet>>.broadcast();
  final StreamController<List<CallSheetScene>> _scenesController =
      StreamController<List<CallSheetScene>>.broadcast();
  final StreamController<List<CallSheetCastMember>> _castController =
      StreamController<List<CallSheetCastMember>>.broadcast();
  final StreamController<List<CallSheetCrewMember>> _crewController =
      StreamController<List<CallSheetCrewMember>>.broadcast();

  CallSheetRepository({required AppDatabase appDatabase, Logger? logger})
      : _appDatabase = appDatabase,
        _logger = logger ?? Logger();

  Future<Database> get _db => _appDatabase.database;

  // --- call sheets ---------------------------------------------------------

  Stream<List<CallSheet>> watchCallSheets(String projectId) {
    _emitSheets(projectId);
    return _sheetsController.stream;
  }

  Future<List<CallSheet>> fetchCallSheets(String projectId) async {
    final db = await _db;
    final rows = await db.query(
      _sheetsTable,
      where: 'projectId = ?',
      whereArgs: [projectId],
      orderBy: 'orderIndex ASC',
    );
    return rows.map(_sheetFromRow).toList();
  }

  Future<CallSheet> createCallSheet(CallSheet sheet) async {
    final db = await _db;
    final now = DateTime.now();
    final id = sheet.id.isEmpty ? _uuid.v4() : sheet.id;
    final withId = sheet.copyWith(id: id, updatedAt: now);
    await db.insert(_sheetsTable, _sheetToRow(withId));
    await _emitSheets(sheet.projectId);
    return withId;
  }

  Future<void> updateCallSheet(CallSheet sheet) async {
    final db = await _db;
    final updated = sheet.copyWith(updatedAt: DateTime.now());
    await db.update(
      _sheetsTable,
      _sheetToRow(updated),
      where: 'projectId = ? AND id = ?',
      whereArgs: [sheet.projectId, sheet.id],
    );
    await _emitSheets(sheet.projectId);
  }

  /// Deletes a call sheet and all of its scene/cast/crew rows.
  Future<void> deleteCallSheet(String projectId, String callSheetId) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete(
        _scenesTable,
        where: 'projectId = ? AND callSheetId = ?',
        whereArgs: [projectId, callSheetId],
      );
      await txn.delete(
        _castTable,
        where: 'projectId = ? AND callSheetId = ?',
        whereArgs: [projectId, callSheetId],
      );
      await txn.delete(
        _crewTable,
        where: 'projectId = ? AND callSheetId = ?',
        whereArgs: [projectId, callSheetId],
      );
      await txn.delete(
        _sheetsTable,
        where: 'projectId = ? AND id = ?',
        whereArgs: [projectId, callSheetId],
      );
    });
    await _emitSheets(projectId);
    await _emitScenes(projectId);
    await _emitCast(projectId);
    await _emitCrew(projectId);
  }

  // --- scenes ----------------------------------------------------------------

  Stream<List<CallSheetScene>> watchScenes(String projectId) {
    _emitScenes(projectId);
    return _scenesController.stream;
  }

  Future<List<CallSheetScene>> fetchScenes(String projectId) async {
    final db = await _db;
    final rows = await db.query(
      _scenesTable,
      where: 'projectId = ?',
      whereArgs: [projectId],
      orderBy: 'orderIndex ASC',
    );
    return rows.map(_sceneFromRow).toList();
  }

  Future<CallSheetScene> createScene(CallSheetScene scene) async {
    final db = await _db;
    final now = DateTime.now();
    final id = scene.id.isEmpty ? _uuid.v4() : scene.id;
    final withId = scene.copyWith(id: id, updatedAt: now);
    await db.insert(_scenesTable, _sceneToRow(withId));
    await _emitScenes(scene.projectId);
    return withId;
  }

  Future<void> updateScene(CallSheetScene scene) async {
    final db = await _db;
    final updated = scene.copyWith(updatedAt: DateTime.now());
    await db.update(
      _scenesTable,
      _sceneToRow(updated),
      where: 'projectId = ? AND id = ?',
      whereArgs: [scene.projectId, scene.id],
    );
    await _emitScenes(scene.projectId);
  }

  Future<void> deleteScene(String projectId, String sceneId) async {
    final db = await _db;
    await db.delete(
      _scenesTable,
      where: 'projectId = ? AND id = ?',
      whereArgs: [projectId, sceneId],
    );
    await _emitScenes(projectId);
  }

  // --- cast --------------------------------------------------------------

  Stream<List<CallSheetCastMember>> watchCast(String projectId) {
    _emitCast(projectId);
    return _castController.stream;
  }

  Future<List<CallSheetCastMember>> fetchCast(String projectId) async {
    final db = await _db;
    final rows = await db.query(
      _castTable,
      where: 'projectId = ?',
      whereArgs: [projectId],
      orderBy: 'orderIndex ASC',
    );
    return rows.map(_castFromRow).toList();
  }

  Future<CallSheetCastMember> createCastMember(CallSheetCastMember member) async {
    final db = await _db;
    final now = DateTime.now();
    final id = member.id.isEmpty ? _uuid.v4() : member.id;
    final withId = member.copyWith(id: id, updatedAt: now);
    await db.insert(_castTable, _castToRow(withId));
    await _emitCast(member.projectId);
    return withId;
  }

  Future<void> updateCastMember(CallSheetCastMember member) async {
    final db = await _db;
    final updated = member.copyWith(updatedAt: DateTime.now());
    await db.update(
      _castTable,
      _castToRow(updated),
      where: 'projectId = ? AND id = ?',
      whereArgs: [member.projectId, member.id],
    );
    await _emitCast(member.projectId);
  }

  Future<void> deleteCastMember(String projectId, String castId) async {
    final db = await _db;
    await db.delete(
      _castTable,
      where: 'projectId = ? AND id = ?',
      whereArgs: [projectId, castId],
    );
    await _emitCast(projectId);
  }

  // --- crew --------------------------------------------------------------

  Stream<List<CallSheetCrewMember>> watchCrew(String projectId) {
    _emitCrew(projectId);
    return _crewController.stream;
  }

  Future<List<CallSheetCrewMember>> fetchCrew(String projectId) async {
    final db = await _db;
    final rows = await db.query(
      _crewTable,
      where: 'projectId = ?',
      whereArgs: [projectId],
      orderBy: 'orderIndex ASC',
    );
    return rows.map(_crewFromRow).toList();
  }

  Future<CallSheetCrewMember> createCrewMember(CallSheetCrewMember member) async {
    final db = await _db;
    final now = DateTime.now();
    final id = member.id.isEmpty ? _uuid.v4() : member.id;
    final withId = member.copyWith(id: id, updatedAt: now);
    await db.insert(_crewTable, _crewToRow(withId));
    await _emitCrew(member.projectId);
    return withId;
  }

  Future<void> updateCrewMember(CallSheetCrewMember member) async {
    final db = await _db;
    final updated = member.copyWith(updatedAt: DateTime.now());
    await db.update(
      _crewTable,
      _crewToRow(updated),
      where: 'projectId = ? AND id = ?',
      whereArgs: [member.projectId, member.id],
    );
    await _emitCrew(member.projectId);
  }

  Future<void> deleteCrewMember(String projectId, String crewId) async {
    final db = await _db;
    await db.delete(
      _crewTable,
      where: 'projectId = ? AND id = ?',
      whereArgs: [projectId, crewId],
    );
    await _emitCrew(projectId);
  }

  // --- project cascade -----------------------------------------------------

  Future<void> deleteProjectData(DatabaseExecutor txn, String projectId) async {
    await txn.delete(
      _scenesTable,
      where: 'projectId = ?',
      whereArgs: [projectId],
    );
    await txn.delete(
      _castTable,
      where: 'projectId = ?',
      whereArgs: [projectId],
    );
    await txn.delete(
      _crewTable,
      where: 'projectId = ?',
      whereArgs: [projectId],
    );
    await txn.delete(
      _sheetsTable,
      where: 'projectId = ?',
      whereArgs: [projectId],
    );
  }

  // --- helpers -------------------------------------------------------------

  Future<void> _emitSheets(String projectId) async {
    try {
      final sheets = await fetchCallSheets(projectId);
      if (!_sheetsController.isClosed) {
        _sheetsController.add(sheets);
      }
    } catch (error, stackTrace) {
      _logger.e('Call sheets stream error', error: error, stackTrace: stackTrace);
      if (!_sheetsController.isClosed) {
        _sheetsController.addError(error, stackTrace);
      }
    }
  }

  Future<void> _emitScenes(String projectId) async {
    try {
      final scenes = await fetchScenes(projectId);
      if (!_scenesController.isClosed) {
        _scenesController.add(scenes);
      }
    } catch (error, stackTrace) {
      _logger.e('Call sheet scenes stream error',
          error: error, stackTrace: stackTrace);
      if (!_scenesController.isClosed) {
        _scenesController.addError(error, stackTrace);
      }
    }
  }

  Future<void> _emitCast(String projectId) async {
    try {
      final cast = await fetchCast(projectId);
      if (!_castController.isClosed) {
        _castController.add(cast);
      }
    } catch (error, stackTrace) {
      _logger.e('Call sheet cast stream error', error: error, stackTrace: stackTrace);
      if (!_castController.isClosed) {
        _castController.addError(error, stackTrace);
      }
    }
  }

  Future<void> _emitCrew(String projectId) async {
    try {
      final crew = await fetchCrew(projectId);
      if (!_crewController.isClosed) {
        _crewController.add(crew);
      }
    } catch (error, stackTrace) {
      _logger.e('Call sheet crew stream error', error: error, stackTrace: stackTrace);
      if (!_crewController.isClosed) {
        _crewController.addError(error, stackTrace);
      }
    }
  }

  Map<String, Object?> _sheetToRow(CallSheet sheet) {
    return {
      'id': sheet.id,
      'projectId': sheet.projectId,
      'dayNumber': sheet.dayNumber,
      'date': sheet.date?.millisecondsSinceEpoch,
      'generalCallTime': sheet.generalCallTime,
      'location': sheet.location,
      'locationNotes': sheet.locationNotes,
      'breakfast': sheet.breakfast,
      'lunch': sheet.lunch,
      'sunrise': sheet.sunrise,
      'sunset': sheet.sunset,
      'weather': sheet.weather,
      'nearestHospital': sheet.nearestHospital,
      'notes': sheet.notes,
      'orderIndex': sheet.orderIndex,
      'createdAt': sheet.createdAt.millisecondsSinceEpoch,
      'updatedAt': sheet.updatedAt.millisecondsSinceEpoch,
    };
  }

  CallSheet _sheetFromRow(Map<String, Object?> row) {
    return CallSheet(
      id: row['id']! as String,
      projectId: row['projectId']! as String,
      dayNumber: row['dayNumber']! as int,
      date: row['date'] != null
          ? DateTime.fromMillisecondsSinceEpoch(row['date']! as int)
          : null,
      generalCallTime: row['generalCallTime'] as String?,
      location: (row['location'] as String?) ?? '',
      locationNotes: (row['locationNotes'] as String?) ?? '',
      breakfast: (row['breakfast'] as String?) ?? '',
      lunch: (row['lunch'] as String?) ?? '',
      sunrise: (row['sunrise'] as String?) ?? '',
      sunset: (row['sunset'] as String?) ?? '',
      weather: (row['weather'] as String?) ?? '',
      nearestHospital: (row['nearestHospital'] as String?) ?? '',
      notes: (row['notes'] as String?) ?? '',
      orderIndex: row['orderIndex']! as int,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row['createdAt']! as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updatedAt']! as int),
    );
  }

  Map<String, Object?> _sceneToRow(CallSheetScene scene) {
    return {
      'id': scene.id,
      'callSheetId': scene.callSheetId,
      'projectId': scene.projectId,
      'sceneNumber': scene.sceneNumber,
      'setDescription': scene.setDescription,
      'characters': scene.characters,
      'dayNight': scene.dayNight,
      'pages': scene.pages,
      'locationNotes': scene.locationNotes,
      'orderIndex': scene.orderIndex,
      'createdAt': scene.createdAt.millisecondsSinceEpoch,
      'updatedAt': scene.updatedAt.millisecondsSinceEpoch,
    };
  }

  CallSheetScene _sceneFromRow(Map<String, Object?> row) {
    return CallSheetScene(
      id: row['id']! as String,
      callSheetId: row['callSheetId']! as String,
      projectId: row['projectId']! as String,
      sceneNumber: (row['sceneNumber'] as String?) ?? '',
      setDescription: (row['setDescription'] as String?) ?? '',
      characters: (row['characters'] as String?) ?? '',
      dayNight: (row['dayNight'] as String?) ?? '',
      pages: (row['pages'] as String?) ?? '',
      locationNotes: (row['locationNotes'] as String?) ?? '',
      orderIndex: row['orderIndex']! as int,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row['createdAt']! as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updatedAt']! as int),
    );
  }

  Map<String, Object?> _castToRow(CallSheetCastMember member) {
    return {
      'id': member.id,
      'callSheetId': member.callSheetId,
      'projectId': member.projectId,
      'castName': member.castName,
      'character': member.character,
      'callTime': member.callTime,
      'specialInstructions': member.specialInstructions,
      'orderIndex': member.orderIndex,
      'createdAt': member.createdAt.millisecondsSinceEpoch,
      'updatedAt': member.updatedAt.millisecondsSinceEpoch,
    };
  }

  CallSheetCastMember _castFromRow(Map<String, Object?> row) {
    return CallSheetCastMember(
      id: row['id']! as String,
      callSheetId: row['callSheetId']! as String,
      projectId: row['projectId']! as String,
      castName: (row['castName'] as String?) ?? '',
      character: (row['character'] as String?) ?? '',
      callTime: (row['callTime'] as String?) ?? '',
      specialInstructions: (row['specialInstructions'] as String?) ?? '',
      orderIndex: row['orderIndex']! as int,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row['createdAt']! as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updatedAt']! as int),
    );
  }

  Map<String, Object?> _crewToRow(CallSheetCrewMember member) {
    return {
      'id': member.id,
      'callSheetId': member.callSheetId,
      'projectId': member.projectId,
      'position': member.position,
      'name': member.name,
      'phone': member.phone,
      'email': member.email,
      'callTime': member.callTime,
      'orderIndex': member.orderIndex,
      'createdAt': member.createdAt.millisecondsSinceEpoch,
      'updatedAt': member.updatedAt.millisecondsSinceEpoch,
    };
  }

  CallSheetCrewMember _crewFromRow(Map<String, Object?> row) {
    return CallSheetCrewMember(
      id: row['id']! as String,
      callSheetId: row['callSheetId']! as String,
      projectId: row['projectId']! as String,
      position: (row['position'] as String?) ?? '',
      name: (row['name'] as String?) ?? '',
      phone: (row['phone'] as String?) ?? '',
      email: (row['email'] as String?) ?? '',
      callTime: (row['callTime'] as String?) ?? '',
      orderIndex: row['orderIndex']! as int,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row['createdAt']! as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updatedAt']! as int),
    );
  }
}
