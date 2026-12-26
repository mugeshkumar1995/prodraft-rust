import 'dart:async';

import 'package:logger/logger.dart';
import 'package:sqflite/sqflite.dart';

import '../../../core/database/app_database.dart';
import 'models/story_document.dart';

/// Repository for the project's plain-text story page.
///
/// One row per project, so every write is an upsert on projectId and there
/// is nothing to order or reconcile.
class StoryRepository {
  static const _table = AppDatabase.storyDocumentsTable;

  final AppDatabase _appDatabase;
  final Logger _logger;
  final StreamController<StoryDocument> _documentController =
      StreamController<StoryDocument>.broadcast();

  StoryRepository({required AppDatabase appDatabase, Logger? logger})
      : _appDatabase = appDatabase,
        _logger = logger ?? Logger();

  Future<Database> get _db => _appDatabase.database;

  Stream<StoryDocument> watchDocument(String projectId) {
    _emitDocument(projectId);
    return _documentController.stream;
  }

  /// Re-runs the query and re-emits, picking up a page written by another
  /// app instance (the stream otherwise only updates on local writes).
  Future<void> refresh(String projectId) async {
    await _emitDocument(projectId);
  }

  /// The project's story page, or an empty one if it has never been saved.
  Future<StoryDocument> fetchDocument(String projectId) async {
    final db = await _db;
    final rows = await db.query(
      _table,
      where: 'projectId = ?',
      whereArgs: [projectId],
      limit: 1,
    );
    if (rows.isEmpty) return StoryDocument.empty(projectId);
    return _documentFromRow(rows.first);
  }

  /// Writes [body] as the project's story page and returns the saved
  /// document (with its new [StoryDocument.updatedAt]).
  Future<StoryDocument> saveBody(String projectId, String body) async {
    final db = await _db;
    final saved = StoryDocument(
      projectId: projectId,
      body: body,
      updatedAt: DateTime.now(),
    );
    await db.insert(
      _table,
      _documentToRow(saved),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await _emitDocument(projectId);
    return saved;
  }

  Future<void> deleteProjectData(DatabaseExecutor txn, String projectId) async {
    await txn.delete(
      _table,
      where: 'projectId = ?',
      whereArgs: [projectId],
    );
  }

  // --- helpers -------------------------------------------------------------

  Future<void> _emitDocument(String projectId) async {
    try {
      final document = await fetchDocument(projectId);
      if (!_documentController.isClosed) {
        _documentController.add(document);
      }
    } catch (error, stackTrace) {
      _logger.e('Story document stream error',
          error: error, stackTrace: stackTrace);
      if (!_documentController.isClosed) {
        _documentController.addError(error, stackTrace);
      }
    }
  }

  Map<String, Object?> _documentToRow(StoryDocument document) {
    return {
      'projectId': document.projectId,
      'body': document.body,
      'updatedAt': document.updatedAt.millisecondsSinceEpoch,
    };
  }

  StoryDocument _documentFromRow(Map<String, Object?> row) {
    return StoryDocument(
      projectId: row['projectId']! as String,
      body: (row['body'] as String?) ?? '',
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updatedAt']! as int),
    );
  }
}
