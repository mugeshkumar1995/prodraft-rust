import 'dart:async';

import 'package:logger/logger.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import 'models/storyboard_panel.dart';

/// Repository for storyboard panels, following the same broadcast-stream
/// pattern as ShotListRepository.
class StoryboardRepository {
  static const _table = AppDatabase.storyboardPanelsTable;
  static const _uuid = Uuid();

  final AppDatabase _appDatabase;
  final Logger _logger;
  final StreamController<List<StoryboardPanel>> _panelsController =
      StreamController<List<StoryboardPanel>>.broadcast();

  StoryboardRepository({required AppDatabase appDatabase, Logger? logger})
      : _appDatabase = appDatabase,
        _logger = logger ?? Logger();

  Future<Database> get _db => _appDatabase.database;

  Stream<List<StoryboardPanel>> watchPanels(String projectId) {
    _emitPanels(projectId);
    return _panelsController.stream;
  }

  /// Re-runs the query and re-emits, picking up rows written by another
  /// app instance (the stream otherwise only updates on local writes).
  Future<void> refreshPanels(String projectId) => _emitPanels(projectId);

  Future<List<StoryboardPanel>> fetchPanels(String projectId) async {
    final db = await _db;
    final rows = await db.query(
      _table,
      where: 'projectId = ?',
      whereArgs: [projectId],
      orderBy: 'sceneNumber ASC, orderIndex ASC',
    );
    return rows.map(_fromRow).toList();
  }

  Future<StoryboardPanel> createPanel(StoryboardPanel panel) async {
    final db = await _db;
    final now = DateTime.now();
    final id = panel.id.isEmpty ? _uuid.v4() : panel.id;
    final panelWithId = panel.copyWith(id: id, updatedAt: now);

    await db.insert(
      _table,
      _toRow(panelWithId),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await _emitPanels(panel.projectId);
    _logger.i('Storyboard panel created with ID: $id');
    return panelWithId;
  }

  Future<void> updatePanel(StoryboardPanel panel) async {
    final db = await _db;
    final updated = panel.copyWith(updatedAt: DateTime.now());
    await db.update(
      _table,
      _toRow(updated),
      where: 'projectId = ? AND id = ?',
      whereArgs: [panel.projectId, panel.id],
    );
    await _emitPanels(panel.projectId);
  }

  Future<void> deletePanel(String projectId, String panelId) async {
    final db = await _db;
    await db.delete(
      _table,
      where: 'projectId = ? AND id = ?',
      whereArgs: [projectId, panelId],
    );
    await _emitPanels(projectId);
  }

  /// Batch-updates panel order (same pattern as reorderShots).
  Future<void> reorderPanels(
    String projectId,
    Map<String, int> panelIdToOrderIndex,
  ) async {
    final db = await _db;
    final batch = db.batch();
    final updatedAt = DateTime.now().millisecondsSinceEpoch;

    for (final entry in panelIdToOrderIndex.entries) {
      batch.update(
        _table,
        {'orderIndex': entry.value, 'updatedAt': updatedAt},
        where: 'projectId = ? AND id = ?',
        whereArgs: [projectId, entry.key],
      );
    }

    await batch.commit(noResult: true);
    await _emitPanels(projectId);
  }

  Future<void> _emitPanels(String projectId) async {
    try {
      final panels = await fetchPanels(projectId);
      if (!_panelsController.isClosed) {
        _panelsController.add(panels);
      }
    } catch (error, stackTrace) {
      _logger.e('Storyboard stream error',
          error: error, stackTrace: stackTrace);
      if (!_panelsController.isClosed) {
        _panelsController.addError(error, stackTrace);
      }
    }
  }

  Map<String, Object?> _toRow(StoryboardPanel panel) {
    return {
      'id': panel.id,
      'projectId': panel.projectId,
      'sceneNumber': panel.sceneNumber,
      'shotId': panel.shotId,
      'imagePath': panel.imagePath,
      'description': panel.description,
      'cameraDirection': panel.cameraDirection,
      'voiceover': panel.voiceover,
      'orderIndex': panel.orderIndex,
      'createdAt': panel.createdAt.millisecondsSinceEpoch,
      'updatedAt': panel.updatedAt.millisecondsSinceEpoch,
    };
  }

  StoryboardPanel _fromRow(Map<String, Object?> row) {
    return StoryboardPanel(
      id: row['id']! as String,
      projectId: row['projectId']! as String,
      sceneNumber: row['sceneNumber']! as String,
      shotId: row['shotId'] as String?,
      imagePath: row['imagePath'] as String?,
      description: (row['description'] as String?) ?? '',
      cameraDirection: (row['cameraDirection'] as String?) ?? '',
      voiceover: (row['voiceover'] as String?) ?? '',
      orderIndex: row['orderIndex']! as int,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row['createdAt']! as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updatedAt']! as int),
    );
  }
}
