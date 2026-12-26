import 'dart:async';

import 'package:logger/logger.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import 'models/pitch_deck_slide.dart';

/// Repository for pitch deck slides, following the same broadcast-stream
/// pattern as StoryboardRepository.
class PitchDeckRepository {
  static const _table = AppDatabase.pitchDeckSlidesTable;
  static const _uuid = Uuid();

  final AppDatabase _appDatabase;
  final Logger _logger;
  final StreamController<List<PitchDeckSlide>> _slidesController =
      StreamController<List<PitchDeckSlide>>.broadcast();

  PitchDeckRepository({required AppDatabase appDatabase, Logger? logger})
      : _appDatabase = appDatabase,
        _logger = logger ?? Logger();

  Future<Database> get _db => _appDatabase.database;

  Stream<List<PitchDeckSlide>> watchSlides(String projectId) {
    _emitSlides(projectId);
    return _slidesController.stream;
  }

  /// Re-runs the query and re-emits, picking up rows written by another
  /// app instance (the stream otherwise only updates on local writes).
  Future<void> refreshSlides(String projectId) => _emitSlides(projectId);

  Future<List<PitchDeckSlide>> fetchSlides(String projectId) async {
    final db = await _db;
    final rows = await db.query(
      _table,
      where: 'projectId = ?',
      whereArgs: [projectId],
      orderBy: 'orderIndex ASC',
    );
    return rows.map(_fromRow).toList();
  }

  Future<PitchDeckSlide> createSlide(PitchDeckSlide slide) async {
    final db = await _db;
    final now = DateTime.now();
    final id = slide.id.isEmpty ? _uuid.v4() : slide.id;
    final withId = slide.copyWith(id: id, updatedAt: now);

    await db.insert(
      _table,
      _toRow(withId),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await _emitSlides(slide.projectId);
    return withId;
  }

  /// Inserts [slides] in one transaction, used by the starter-deck
  /// generator so a new deck appears as a single stream emission rather
  /// than flickering in slide by slide.
  Future<void> createSlides(
    String projectId,
    List<PitchDeckSlide> slides,
  ) async {
    if (slides.isEmpty) return;
    final db = await _db;
    final now = DateTime.now();
    await db.transaction((txn) async {
      for (final slide in slides) {
        final id = slide.id.isEmpty ? _uuid.v4() : slide.id;
        await txn.insert(
          _table,
          _toRow(slide.copyWith(id: id, updatedAt: now)),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
    await _emitSlides(projectId);
    _logger.i('Created ${slides.length} pitch deck slide(s)');
  }

  Future<void> updateSlide(PitchDeckSlide slide) async {
    final db = await _db;
    final updated = slide.copyWith(updatedAt: DateTime.now());
    await db.update(
      _table,
      _toRow(updated),
      where: 'projectId = ? AND id = ?',
      whereArgs: [slide.projectId, slide.id],
    );
    await _emitSlides(slide.projectId);
  }

  Future<void> deleteSlide(String projectId, String slideId) async {
    final db = await _db;
    await db.delete(
      _table,
      where: 'projectId = ? AND id = ?',
      whereArgs: [projectId, slideId],
    );
    await _emitSlides(projectId);
  }

  /// Batch-updates slide order (same pattern as reorderPanels).
  Future<void> reorderSlides(
    String projectId,
    Map<String, int> slideIdToOrderIndex,
  ) async {
    final db = await _db;
    final batch = db.batch();
    final updatedAt = DateTime.now().millisecondsSinceEpoch;

    for (final entry in slideIdToOrderIndex.entries) {
      batch.update(
        _table,
        {'orderIndex': entry.value, 'updatedAt': updatedAt},
        where: 'projectId = ? AND id = ?',
        whereArgs: [projectId, entry.key],
      );
    }

    await batch.commit(noResult: true);
    await _emitSlides(projectId);
  }

  /// Removes every slide in the project, used by "Rebuild starter deck".
  Future<void> deleteAllSlides(String projectId) async {
    final db = await _db;
    await db.delete(_table, where: 'projectId = ?', whereArgs: [projectId]);
    await _emitSlides(projectId);
  }

  Future<void> _emitSlides(String projectId) async {
    try {
      final slides = await fetchSlides(projectId);
      if (!_slidesController.isClosed) {
        _slidesController.add(slides);
      }
    } catch (error, stackTrace) {
      _logger.e('Pitch deck stream error',
          error: error, stackTrace: stackTrace);
      if (!_slidesController.isClosed) {
        _slidesController.addError(error, stackTrace);
      }
    }
  }

  Map<String, Object?> _toRow(PitchDeckSlide slide) {
    return {
      'id': slide.id,
      'projectId': slide.projectId,
      'layout': slide.layout.name,
      'title': slide.title,
      'body': slide.body,
      'imagePath': slide.imagePath,
      'speakerNotes': slide.speakerNotes,
      'orderIndex': slide.orderIndex,
      'createdAt': slide.createdAt.millisecondsSinceEpoch,
      'updatedAt': slide.updatedAt.millisecondsSinceEpoch,
    };
  }

  PitchDeckSlide _fromRow(Map<String, Object?> row) {
    return PitchDeckSlide(
      id: row['id']! as String,
      projectId: row['projectId']! as String,
      layout: _layoutFromName(row['layout'] as String?),
      title: (row['title'] as String?) ?? '',
      body: (row['body'] as String?) ?? '',
      imagePath: row['imagePath'] as String?,
      speakerNotes: (row['speakerNotes'] as String?) ?? '',
      orderIndex: row['orderIndex']! as int,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row['createdAt']! as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updatedAt']! as int),
    );
  }

  /// Unknown names fall back to the plainest layout rather than throwing,
  /// so a row written by a newer build never breaks the whole deck.
  static PitchDeckSlideLayout _layoutFromName(String? name) {
    for (final layout in PitchDeckSlideLayout.values) {
      if (layout.name == name) return layout;
    }
    return PitchDeckSlideLayout.titleAndBody;
  }
}
