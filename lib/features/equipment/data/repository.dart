import 'dart:async';

import 'package:logger/logger.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import 'models/equipment_item.dart';

/// Repository for the per-day equipment/gear checklist.
class EquipmentRepository {
  static const _table = AppDatabase.equipmentItemsTable;
  static const _uuid = Uuid();

  final AppDatabase _appDatabase;
  final Logger _logger;
  final StreamController<List<EquipmentItem>> _itemsController =
      StreamController<List<EquipmentItem>>.broadcast();

  EquipmentRepository({required AppDatabase appDatabase, Logger? logger})
      : _appDatabase = appDatabase,
        _logger = logger ?? Logger();

  Future<Database> get _db => _appDatabase.database;

  Stream<List<EquipmentItem>> watchItems(String projectId) {
    _emitItems(projectId);
    return _itemsController.stream;
  }

  /// Re-runs the query and re-emits, picking up rows written by another
  /// app instance (the stream otherwise only updates on local writes).
  Future<void> refresh(String projectId) async {
    await _emitItems(projectId);
  }

  Future<List<EquipmentItem>> fetchItems(String projectId) async {
    final db = await _db;
    final rows = await db.query(
      _table,
      where: 'projectId = ?',
      whereArgs: [projectId],
      orderBy: 'orderIndex ASC',
    );
    return rows.map(_itemFromRow).toList();
  }

  Future<EquipmentItem> createItem(EquipmentItem item) async {
    final db = await _db;
    final now = DateTime.now();
    final id = item.id.isEmpty ? _uuid.v4() : item.id;
    final withId = item.copyWith(id: id, updatedAt: now);
    await db.insert(_table, _itemToRow(withId));
    await _emitItems(item.projectId);
    return withId;
  }

  /// Bulk-creates items (used by Seed from Shots) with one stream emit.
  Future<void> createItems(List<EquipmentItem> items) async {
    if (items.isEmpty) return;
    final db = await _db;
    final now = DateTime.now();
    final batch = db.batch();
    for (final item in items) {
      final id = item.id.isEmpty ? _uuid.v4() : item.id;
      batch.insert(_table, _itemToRow(item.copyWith(id: id, updatedAt: now)));
    }
    await batch.commit(noResult: true);
    await _emitItems(items.first.projectId);
  }

  Future<void> updateItem(EquipmentItem item) async {
    final db = await _db;
    final updated = item.copyWith(updatedAt: DateTime.now());
    await db.update(
      _table,
      _itemToRow(updated),
      where: 'projectId = ? AND id = ?',
      whereArgs: [item.projectId, item.id],
    );
    await _emitItems(item.projectId);
  }

  Future<void> toggleChecked(EquipmentItem item) async {
    await updateItem(item.copyWith(checked: !item.checked));
  }

  Future<void> deleteItem(String projectId, String itemId) async {
    final db = await _db;
    await db.delete(
      _table,
      where: 'projectId = ? AND id = ?',
      whereArgs: [projectId, itemId],
    );
    await _emitItems(projectId);
  }

  Future<void> deleteProjectData(DatabaseExecutor txn, String projectId) async {
    await txn.delete(
      _table,
      where: 'projectId = ?',
      whereArgs: [projectId],
    );
  }

  // --- helpers -------------------------------------------------------------

  Future<void> _emitItems(String projectId) async {
    try {
      final items = await fetchItems(projectId);
      if (!_itemsController.isClosed) {
        _itemsController.add(items);
      }
    } catch (error, stackTrace) {
      _logger.e('Equipment stream error', error: error, stackTrace: stackTrace);
      if (!_itemsController.isClosed) {
        _itemsController.addError(error, stackTrace);
      }
    }
  }

  Map<String, Object?> _itemToRow(EquipmentItem item) {
    return {
      'id': item.id,
      'projectId': item.projectId,
      'dayId': item.dayId,
      'name': item.name,
      'checked': item.checked ? 1 : 0,
      'notes': item.notes,
      'orderIndex': item.orderIndex,
      'createdAt': item.createdAt.millisecondsSinceEpoch,
      'updatedAt': item.updatedAt.millisecondsSinceEpoch,
    };
  }

  EquipmentItem _itemFromRow(Map<String, Object?> row) {
    return EquipmentItem(
      id: row['id']! as String,
      projectId: row['projectId']! as String,
      dayId: row['dayId'] as String?,
      name: row['name']! as String,
      checked: (row['checked']! as int) != 0,
      notes: (row['notes'] as String?) ?? '',
      orderIndex: row['orderIndex']! as int,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row['createdAt']! as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updatedAt']! as int),
    );
  }
}
