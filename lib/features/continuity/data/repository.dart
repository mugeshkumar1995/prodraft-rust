import 'dart:async';

import 'package:logger/logger.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/services/image_storage_service.dart';
import 'models/continuity_entry.dart';

/// Repository for the project's continuity log entries.
class ContinuityRepository {
  static const _table = AppDatabase.continuityEntriesTable;
  static const _uuid = Uuid();

  final AppDatabase _appDatabase;
  final Logger _logger;
  final StreamController<List<ContinuityEntry>> _entriesController =
      StreamController<List<ContinuityEntry>>.broadcast();

  ContinuityRepository({required AppDatabase appDatabase, Logger? logger})
      : _appDatabase = appDatabase,
        _logger = logger ?? Logger();

  Future<Database> get _db => _appDatabase.database;

  Stream<List<ContinuityEntry>> watchEntries(String projectId) {
    _emitEntries(projectId);
    return _entriesController.stream;
  }

  /// Re-runs the query and re-emits, picking up rows written by another
  /// app instance (the stream otherwise only updates on local writes).
  Future<void> refresh(String projectId) async {
    await _emitEntries(projectId);
  }

  Future<List<ContinuityEntry>> fetchEntries(String projectId) async {
    final db = await _db;
    final rows = await db.query(
      _table,
      where: 'projectId = ?',
      whereArgs: [projectId],
      orderBy: 'orderIndex ASC',
    );
    return rows.map(_entryFromRow).toList();
  }

  Future<ContinuityEntry> createEntry(ContinuityEntry entry) async {
    final db = await _db;
    final now = DateTime.now();
    final id = entry.id.isEmpty ? _uuid.v4() : entry.id;
    final withId = entry.copyWith(id: id, updatedAt: now);
    await db.insert(_table, _entryToRow(withId));
    await _emitEntries(entry.projectId);
    return withId;
  }

  Future<void> updateEntry(ContinuityEntry entry) async {
    final db = await _db;
    final updated = entry.copyWith(updatedAt: DateTime.now());
    await db.update(
      _table,
      _entryToRow(updated),
      where: 'projectId = ? AND id = ?',
      whereArgs: [entry.projectId, entry.id],
    );
    await _emitEntries(entry.projectId);
  }

  /// Deletes an entry and its reference photo file (if managed).
  Future<void> deleteEntry(String projectId, ContinuityEntry entry) async {
    final db = await _db;
    await db.delete(
      _table,
      where: 'projectId = ? AND id = ?',
      whereArgs: [projectId, entry.id],
    );
    final imagePath = entry.imagePath;
    if (imagePath != null && imagePath.isNotEmpty) {
      await ImageStorageService.instance.delete(imagePath);
    }
    await _emitEntries(projectId);
  }

  Future<void> deleteProjectData(DatabaseExecutor txn, String projectId) async {
    await txn.delete(
      _table,
      where: 'projectId = ?',
      whereArgs: [projectId],
    );
  }

  // --- helpers -------------------------------------------------------------

  Future<void> _emitEntries(String projectId) async {
    try {
      final entries = await fetchEntries(projectId);
      if (!_entriesController.isClosed) {
        _entriesController.add(entries);
      }
    } catch (error, stackTrace) {
      _logger.e('Continuity stream error', error: error, stackTrace: stackTrace);
      if (!_entriesController.isClosed) {
        _entriesController.addError(error, stackTrace);
      }
    }
  }

  Map<String, Object?> _entryToRow(ContinuityEntry entry) {
    return {
      'id': entry.id,
      'projectId': entry.projectId,
      'itemName': entry.itemName,
      'category': entry.category,
      'sceneNumber': entry.sceneNumber,
      'dayNumber': entry.dayNumber,
      'description': entry.description,
      'imagePath': entry.imagePath,
      'orderIndex': entry.orderIndex,
      'createdAt': entry.createdAt.millisecondsSinceEpoch,
      'updatedAt': entry.updatedAt.millisecondsSinceEpoch,
    };
  }

  ContinuityEntry _entryFromRow(Map<String, Object?> row) {
    return ContinuityEntry(
      id: row['id']! as String,
      projectId: row['projectId']! as String,
      itemName: row['itemName']! as String,
      category: (row['category'] as String?) ?? '',
      sceneNumber: (row['sceneNumber'] as String?) ?? '',
      dayNumber: row['dayNumber'] as int?,
      description: (row['description'] as String?) ?? '',
      imagePath: row['imagePath'] as String?,
      orderIndex: row['orderIndex']! as int,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row['createdAt']! as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updatedAt']! as int),
    );
  }
}
