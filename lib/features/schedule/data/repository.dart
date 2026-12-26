import 'dart:async';

import 'package:logger/logger.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import 'models/schedule_day.dart';
import 'models/schedule_enums.dart';
import 'models/schedule_strip.dart';

/// Repository for shooting schedule days and scene strips.
class ScheduleRepository {
  static const _daysTable = AppDatabase.scheduleDaysTable;
  static const _stripsTable = AppDatabase.scheduleStripsTable;
  static const _uuid = Uuid();

  final AppDatabase _appDatabase;
  final Logger _logger;
  final StreamController<List<ScheduleDay>> _daysController =
      StreamController<List<ScheduleDay>>.broadcast();
  final StreamController<List<ScheduleStrip>> _stripsController =
      StreamController<List<ScheduleStrip>>.broadcast();

  ScheduleRepository({required AppDatabase appDatabase, Logger? logger})
      : _appDatabase = appDatabase,
        _logger = logger ?? Logger();

  Future<Database> get _db => _appDatabase.database;

  // --- days --------------------------------------------------------------

  Stream<List<ScheduleDay>> watchDays(String projectId) {
    _emitDays(projectId);
    return _daysController.stream;
  }

  /// Re-runs both queries and re-emits, picking up rows written by another
  /// app instance (the streams otherwise only update on local writes).
  Future<void> refresh(String projectId) async {
    await _emitDays(projectId);
    await _emitStrips(projectId);
  }

  Future<List<ScheduleDay>> fetchDays(String projectId) async {
    final db = await _db;
    final rows = await db.query(
      _daysTable,
      where: 'projectId = ?',
      whereArgs: [projectId],
      orderBy: 'orderIndex ASC',
    );
    return rows.map(_dayFromRow).toList();
  }

  Future<ScheduleDay> createDay(ScheduleDay day) async {
    final db = await _db;
    final now = DateTime.now();
    final id = day.id.isEmpty ? _uuid.v4() : day.id;
    final dayWithId = day.copyWith(id: id, updatedAt: now);
    await db.insert(_daysTable, _dayToRow(dayWithId));
    await _emitDays(day.projectId);
    return dayWithId;
  }

  Future<void> updateDay(ScheduleDay day) async {
    final db = await _db;
    final updated = day.copyWith(updatedAt: DateTime.now());
    await db.update(
      _daysTable,
      _dayToRow(updated),
      where: 'projectId = ? AND id = ?',
      whereArgs: [day.projectId, day.id],
    );
    await _emitDays(day.projectId);
  }

  /// Deletes a day and unschedules (does not delete) its strips.
  Future<void> deleteDay(String projectId, String dayId) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.update(
        _stripsTable,
        {'dayId': null, 'updatedAt': DateTime.now().millisecondsSinceEpoch},
        where: 'projectId = ? AND dayId = ?',
        whereArgs: [projectId, dayId],
      );
      await txn.delete(
        _daysTable,
        where: 'projectId = ? AND id = ?',
        whereArgs: [projectId, dayId],
      );
    });
    await _emitDays(projectId);
    await _emitStrips(projectId);
  }

  // --- strips --------------------------------------------------------------

  Stream<List<ScheduleStrip>> watchStrips(String projectId) {
    _emitStrips(projectId);
    return _stripsController.stream;
  }

  Future<List<ScheduleStrip>> fetchStrips(String projectId) async {
    final db = await _db;
    final rows = await db.query(
      _stripsTable,
      where: 'projectId = ?',
      whereArgs: [projectId],
      orderBy: 'orderIndex ASC',
    );
    return rows.map(_stripFromRow).toList();
  }

  Future<ScheduleStrip> createStrip(ScheduleStrip strip) async {
    final db = await _db;
    final now = DateTime.now();
    final id = strip.id.isEmpty ? _uuid.v4() : strip.id;
    final stripWithId = strip.copyWith(id: id, updatedAt: now);
    await db.insert(_stripsTable, _stripToRow(stripWithId));
    await _emitStrips(strip.projectId);
    return stripWithId;
  }

  Future<void> updateStrip(ScheduleStrip strip) async {
    final db = await _db;
    final updated = strip.copyWith(updatedAt: DateTime.now());
    await db.update(
      _stripsTable,
      _stripToRow(updated),
      where: 'projectId = ? AND id = ?',
      whereArgs: [strip.projectId, strip.id],
    );
    await _emitStrips(strip.projectId);
  }

  Future<void> deleteStrip(String projectId, String stripId) async {
    final db = await _db;
    await db.delete(
      _stripsTable,
      where: 'projectId = ? AND id = ?',
      whereArgs: [projectId, stripId],
    );
    await _emitStrips(projectId);
  }

  /// Moves a strip to [dayId] (or unschedules it if null) at [orderIndex].
  Future<void> moveStrip(
    String projectId,
    String stripId, {
    required String? dayId,
    required int orderIndex,
  }) async {
    final db = await _db;
    await db.update(
      _stripsTable,
      {
        'dayId': dayId,
        'orderIndex': orderIndex,
        'updatedAt': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'projectId = ? AND id = ?',
      whereArgs: [projectId, stripId],
    );
    await _emitStrips(projectId);
  }

  /// Batch-updates order indexes (and optionally day assignment) for many
  /// strips at once, used after a stripboard drag-reorder.
  Future<void> reorderStrips(
    String projectId,
    Map<String, (String? dayId, int orderIndex)> updates,
  ) async {
    final db = await _db;
    final batch = db.batch();
    final now = DateTime.now().millisecondsSinceEpoch;

    for (final entry in updates.entries) {
      final (dayId, orderIndex) = entry.value;
      batch.update(
        _stripsTable,
        {'dayId': dayId, 'orderIndex': orderIndex, 'updatedAt': now},
        where: 'projectId = ? AND id = ?',
        whereArgs: [projectId, entry.key],
      );
    }
    await batch.commit(noResult: true);
    await _emitStrips(projectId);
  }

  /// Creates strips from scene headings that aren't already
  /// stripped (idempotent — matched by sceneNumber). Parses the heading
  /// text for INT/EXT and DAY/NIGHT/DAWN/DUSK; unparseable scenes default
  /// to INT/DAY.
  Future<int> generateFromScenes(
    String projectId,
    List<(int sceneNumber, String headingText)> sceneHeadings,
  ) async {
    final existing = await fetchStrips(projectId);
    final existingScenes = existing.map((s) => s.sceneNumber).toSet();

    var created = 0;
    final maxOrder = existing.isEmpty
        ? 0
        : existing.map((s) => s.orderIndex).reduce((a, b) => a > b ? a : b);

    for (final (sceneNumber, headingText) in sceneHeadings) {
      final sceneKey = '$sceneNumber';
      if (existingScenes.contains(sceneKey)) {
        continue;
      }
      final (intExt, dayNight) = _parseHeading(headingText);
      await createStrip(
        ScheduleStrip(
          id: '',
          projectId: projectId,
          sceneNumber: sceneKey,
          intExt: intExt,
          dayNight: dayNight,
          description: headingText,
          orderIndex: maxOrder + (created + 1) * 1024,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
      );
      created++;
    }
    return created;
  }

  static final _headingPattern = RegExp(
    r'^\s*(INT|EXT|INT\.?/EXT|I/E)\.?\s*[./]?\s*.*?[-–]\s*(DAY|NIGHT|DAWN|DUSK)',
    caseSensitive: false,
  );

  (IntExt, DayNight) _parseHeading(String headingText) {
    final match = _headingPattern.firstMatch(headingText);
    if (match == null) {
      return (IntExt.interior, DayNight.day);
    }
    final introPart = match.group(1)!.toUpperCase();
    final timePart = match.group(2)!.toUpperCase();

    final intExt = introPart.startsWith('EXT')
        ? IntExt.exterior
        : (introPart.contains('/') || introPart.contains('I/E'))
            ? IntExt.interiorExterior
            : IntExt.interior;

    final dayNight = switch (timePart) {
      'NIGHT' => DayNight.night,
      'DAWN' => DayNight.dawn,
      'DUSK' => DayNight.dusk,
      _ => DayNight.day,
    };

    return (intExt, dayNight);
  }

  Future<void> deleteProjectData(DatabaseExecutor txn, String projectId) async {
    await txn.delete(
      _stripsTable,
      where: 'projectId = ?',
      whereArgs: [projectId],
    );
    await txn.delete(
      _daysTable,
      where: 'projectId = ?',
      whereArgs: [projectId],
    );
  }

  // --- helpers -------------------------------------------------------------

  Future<void> _emitDays(String projectId) async {
    try {
      final days = await fetchDays(projectId);
      if (!_daysController.isClosed) {
        _daysController.add(days);
      }
    } catch (error, stackTrace) {
      _logger.e('Schedule days stream error', error: error, stackTrace: stackTrace);
      if (!_daysController.isClosed) {
        _daysController.addError(error, stackTrace);
      }
    }
  }

  Future<void> _emitStrips(String projectId) async {
    try {
      final strips = await fetchStrips(projectId);
      if (!_stripsController.isClosed) {
        _stripsController.add(strips);
      }
    } catch (error, stackTrace) {
      _logger.e('Schedule strips stream error',
          error: error, stackTrace: stackTrace);
      if (!_stripsController.isClosed) {
        _stripsController.addError(error, stackTrace);
      }
    }
  }

  Map<String, Object?> _dayToRow(ScheduleDay day) {
    return {
      'id': day.id,
      'projectId': day.projectId,
      'dayNumber': day.dayNumber,
      'date': day.date?.millisecondsSinceEpoch,
      'callTime': day.callTime,
      'location': day.location,
      'notes': day.notes,
      'orderIndex': day.orderIndex,
      'createdAt': day.createdAt.millisecondsSinceEpoch,
      'updatedAt': day.updatedAt.millisecondsSinceEpoch,
    };
  }

  ScheduleDay _dayFromRow(Map<String, Object?> row) {
    return ScheduleDay(
      id: row['id']! as String,
      projectId: row['projectId']! as String,
      dayNumber: row['dayNumber']! as int,
      date: row['date'] != null
          ? DateTime.fromMillisecondsSinceEpoch(row['date']! as int)
          : null,
      callTime: row['callTime'] as String?,
      location: (row['location'] as String?) ?? '',
      notes: (row['notes'] as String?) ?? '',
      orderIndex: row['orderIndex']! as int,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row['createdAt']! as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updatedAt']! as int),
    );
  }

  Map<String, Object?> _stripToRow(ScheduleStrip strip) {
    return {
      'id': strip.id,
      'projectId': strip.projectId,
      'dayId': strip.dayId,
      'sceneNumber': strip.sceneNumber,
      'intExt': strip.intExt.name,
      'dayNight': strip.dayNight.name,
      'description': strip.description,
      'estimatedMinutes': strip.estimatedMinutes,
      'orderIndex': strip.orderIndex,
      'createdAt': strip.createdAt.millisecondsSinceEpoch,
      'updatedAt': strip.updatedAt.millisecondsSinceEpoch,
    };
  }

  ScheduleStrip _stripFromRow(Map<String, Object?> row) {
    return ScheduleStrip(
      id: row['id']! as String,
      projectId: row['projectId']! as String,
      dayId: row['dayId'] as String?,
      sceneNumber: row['sceneNumber']! as String,
      intExt:
          IntExt.values.firstWhere((v) => v.name == row['intExt']! as String),
      dayNight: DayNight.values
          .firstWhere((v) => v.name == row['dayNight']! as String),
      description: (row['description'] as String?) ?? '',
      estimatedMinutes: (row['estimatedMinutes'] as int?) ?? 0,
      orderIndex: row['orderIndex']! as int,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row['createdAt']! as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updatedAt']! as int),
    );
  }
}
