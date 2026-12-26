import 'dart:async';

import 'package:logger/logger.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import 'models/screenplay_document.dart';
import 'models/screenplay_element.dart';

typedef _StoredBlock = ({
  String type,
  String content,
  int position,
  int createdAt,
});

typedef _Revision = (int, int);

/// Repository for the in-app screenplay editor: one document per project
/// plus its ordered element blocks, stored in the screenplay tables that
/// have been part of the schema since version 3.
class ScreenplayRepository {
  static const _documentsTable = AppDatabase.screenplayDocumentsTable;
  static const _elementsTable = AppDatabase.screenplayElementsTable;
  static const _uuid = Uuid();

  final AppDatabase _appDatabase;
  final Logger _logger;
  final StreamController<ScreenplayDocument?> _documentController =
      StreamController<ScreenplayDocument?>.broadcast();

  ScreenplayRepository({required AppDatabase appDatabase, Logger? logger})
      : _appDatabase = appDatabase,
        _logger = logger ?? Logger();

  Future<Database> get _db => _appDatabase.database;

  /// The project's screenplay document (or null before one is created).
  /// Emits again after create/rename/delete so the Script tab can switch
  /// between the editor and its empty state.
  Stream<ScreenplayDocument?> watchDocument(String projectId) {
    _emitDocument(projectId);
    return _documentController.stream;
  }

  Future<ScreenplayDocument?> fetchDocument(String projectId) async {
    final db = await _db;
    final rows = await db.query(
      _documentsTable,
      where: 'projectId = ?',
      whereArgs: [projectId],
      orderBy: 'createdAt ASC',
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return _documentFromRow(rows.first);
  }

  /// Returns the project's screenplay, creating an empty one titled
  /// [defaultTitle] on first use.
  Future<ScreenplayDocument> getOrCreateDocument(
    String projectId, {
    required String defaultTitle,
  }) async {
    final existing = await fetchDocument(projectId);
    if (existing != null) {
      return existing;
    }
    final now = DateTime.now();
    final document = ScreenplayDocument(
      id: _uuid.v4(),
      projectId: projectId,
      title: defaultTitle,
      copyrightYear: now.year,
      createdAt: now,
      updatedAt: now,
    );
    final db = await _db;
    await db.insert(_documentsTable, _documentToRow(document));
    await _emitDocument(projectId);
    return document;
  }

  Future<void> renameDocument(ScreenplayDocument document, String title) async {
    final db = await _db;
    final updated = document.copyWith(title: title, updatedAt: DateTime.now());
    await db.update(
      _documentsTable,
      _documentToRow(updated),
      where: 'id = ?',
      whereArgs: [document.id],
    );
    await _emitDocument(document.projectId);
  }

  /// Updates the title page's author and/or copyright year (the title
  /// itself goes through [renameDocument]).
  Future<void> updateTitlePage(
    ScreenplayDocument document, {
    String? author,
    int? copyrightYear,
  }) async {
    final db = await _db;
    final updated = document.copyWith(
      author: author,
      copyrightYear: copyrightYear,
      updatedAt: DateTime.now(),
    );
    await db.update(
      _documentsTable,
      _documentToRow(updated),
      where: 'id = ?',
      whereArgs: [document.id],
    );
    await _emitDocument(document.projectId);
  }

  Future<List<ScreenplayElement>> fetchElements(String documentId) async {
    final db = await _db;
    final rows = await db.query(
      _elementsTable,
      where: 'documentId = ?',
      whereArgs: [documentId],
      orderBy: 'orderIndex ASC',
    );
    return rows.map(_elementFromRow).toList();
  }

  // Retain one committed snapshot. SQLite counts local writes and changes
  // from other connections separately. Re-read after either kind of change.
  ({
    Database db,
    String documentId,
    _Revision revision,
    Map<String, _StoredBlock> blocks,
  })? _lastSave;

  Future<_Revision> _revision(Transaction txn) async {
    // Older Android SQLite builds lack the table-valued PRAGMA functions.
    final writes = await txn.rawQuery('SELECT total_changes()');
    final version = await txn.rawQuery('PRAGMA data_version');
    return (
      writes.single.values.single! as int,
      version.single.values.single! as int,
    );
  }

  /// Persist the editor's full snapshot atomically, writing only new,
  /// modified, moved or deleted rows. Order comes from the list, not the
  /// possibly stale orderIndex of a block involved in a split or merge.
  Future<void> saveElements({
    required ScreenplayDocument document,
    required List<ScreenplayElement> elements,
  }) async {
    final blocks = <String, _StoredBlock>{};
    for (final element in elements) {
      final id = element.id.isEmpty ? _uuid.v4() : element.id;
      if (blocks.containsKey(id)) {
        throw ArgumentError('Duplicate screenplay block id');
      }
      blocks[id] = (
        type: element.type.dbValue,
        content: element.content,
        position: blocks.length,
        createdAt: element.createdAt.millisecondsSinceEpoch,
      );
    }
    final db = await _db;
    final revision = await db.transaction((txn) async {
      final saved = _lastSave;
      final Map<String, _StoredBlock> previous;
      if (saved != null &&
          identical(saved.db, db) &&
          saved.documentId == document.id &&
          saved.revision == await _revision(txn)) {
        previous = saved.blocks;
      } else {
        final rows = await txn.query(
          _elementsTable,
          columns: ['id', 'type', 'content', 'orderIndex', 'createdAt'],
          where: 'documentId = ?',
          whereArgs: [document.id],
        );
        previous = {
          for (final row in rows)
            row['id']! as String: (
              type: row['type']! as String,
              content: row['content']! as String,
              position: row['orderIndex']! as int,
              createdAt: row['createdAt']! as int,
            ),
        };
      }
      final now = DateTime.now().millisecondsSinceEpoch;
      final batch = txn.batch();
      for (final id in previous.keys) {
        if (!blocks.containsKey(id)) {
          batch.delete(_elementsTable, where: 'id = ?', whereArgs: [id]);
        }
      }
      blocks.forEach((id, block) {
        if (previous[id] == block) {
          return;
        }
        final values = {
          'type': block.type,
          'content': block.content,
          'orderIndex': block.position,
          'createdAt': block.createdAt,
          'updatedAt': now,
        };
        if (previous.containsKey(id)) {
          batch.update(_elementsTable, values,
              where: 'id = ?', whereArgs: [id]);
        } else {
          batch.insert(_elementsTable, {
            'id': id,
            'documentId': document.id,
            'projectId': document.projectId,
            ...values,
          });
        }
      });
      batch.update(
        _documentsTable,
        {'updatedAt': now},
        where: 'id = ?',
        whereArgs: [document.id],
      );
      await batch.commit(noResult: true);
      return _revision(txn);
    });
    _lastSave = (
      db: db,
      documentId: document.id,
      revision: revision,
      blocks: blocks,
    );
  }

  /// Deletes the project's screenplay and all of its elements.
  Future<void> deleteDocument(String projectId) async {
    final db = await _db;
    await db.transaction((txn) async {
      await deleteProjectData(txn, projectId);
    });
    await _emitDocument(projectId);
  }

  Future<void> deleteProjectData(DatabaseExecutor txn, String projectId) async {
    _lastSave = null;
    await txn.delete(
      _elementsTable,
      where: 'projectId = ?',
      whereArgs: [projectId],
    );
    await txn.delete(
      _documentsTable,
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
      _logger.e('Screenplay stream error', error: error, stackTrace: stackTrace);
      if (!_documentController.isClosed) {
        _documentController.addError(error, stackTrace);
      }
    }
  }

  Map<String, Object?> _documentToRow(ScreenplayDocument document) {
    return {
      'id': document.id,
      'projectId': document.projectId,
      'title': document.title,
      'author': document.author,
      'copyrightYear': document.copyrightYear,
      'createdAt': document.createdAt.millisecondsSinceEpoch,
      'updatedAt': document.updatedAt.millisecondsSinceEpoch,
    };
  }

  ScreenplayDocument _documentFromRow(Map<String, Object?> row) {
    final createdAt =
        DateTime.fromMillisecondsSinceEpoch(row['createdAt']! as int);
    return ScreenplayDocument(
      id: row['id']! as String,
      projectId: row['projectId']! as String,
      title: row['title']! as String,
      author: row['author'] as String? ?? '',
      copyrightYear: row['copyrightYear'] as int? ?? createdAt.year,
      createdAt: createdAt,
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updatedAt']! as int),
    );
  }

  ScreenplayElement _elementFromRow(Map<String, Object?> row) {
    return ScreenplayElement(
      id: row['id']! as String,
      documentId: row['documentId']! as String,
      projectId: row['projectId']! as String,
      type: ScreenplayElementType.fromDb(row['type'] as String?),
      content: row['content']! as String,
      orderIndex: row['orderIndex']! as int,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row['createdAt']! as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updatedAt']! as int),
    );
  }
}
