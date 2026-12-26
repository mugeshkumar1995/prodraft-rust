import 'dart:async';

import 'package:logger/logger.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import 'models/tag_category.dart';
import 'models/tag_value.dart';

/// Repository for the Cast/Location/custom-category master lists that feed
/// the shot list's dropdowns.
///
/// Follows the same conventions as `ShotListRepository`: one broadcast
/// stream per project (for categories) or per category (for values),
/// re-queried and re-emitted on every write.
class TagRepository {
  static const _categoriesTable = AppDatabase.tagCategoriesTable;
  static const _valuesTable = AppDatabase.tagValuesTable;
  static const _uuid = Uuid();

  final AppDatabase _appDatabase;
  final Logger _logger;

  final Map<String, StreamController<List<TagCategory>>> _categoryControllers =
      {};
  final Map<String, StreamController<List<TagValue>>> _valueControllers = {};

  TagRepository({required AppDatabase appDatabase, Logger? logger})
      : _appDatabase = appDatabase,
        _logger = logger ?? Logger();

  Future<Database> get _db => _appDatabase.database;

  StreamController<List<TagCategory>> _categoryControllerFor(
      String projectId) {
    return _categoryControllers.putIfAbsent(
      projectId,
      () => StreamController<List<TagCategory>>.broadcast(),
    );
  }

  StreamController<List<TagValue>> _valueControllerFor(String categoryId) {
    return _valueControllers.putIfAbsent(
      categoryId,
      () => StreamController<List<TagValue>>.broadcast(),
    );
  }

  /// Real-time stream of every category (Cast, Location, and every custom
  /// category) for a project. Lazily creates the built-in Cast/Location
  /// categories the first time a project's categories are watched, so
  /// projects created after this feature shipped get them too (existing
  /// projects are seeded once by the v6 database migration).
  Stream<List<TagCategory>> watchCategories(String projectId) {
    final controller = _categoryControllerFor(projectId);
    _emitCategories(projectId);
    return controller.stream;
  }

  Future<void> _emitCategories(String projectId) async {
    final controller = _categoryControllerFor(projectId);
    try {
      final categories = await _fetchOrSeedCategories(projectId);
      if (!controller.isClosed) {
        controller.add(categories);
      }
    } catch (error, stackTrace) {
      _logger.e('Tag categories stream error', error: error, stackTrace: stackTrace);
      if (!controller.isClosed) {
        controller.addError(error, stackTrace);
      }
    }
  }

  Future<List<TagCategory>> _fetchOrSeedCategories(String projectId) async {
    var categories = await fetchCategories(projectId);
    final hasCast = categories.any((c) => c.kind == TagCategoryKind.cast);
    final hasLocation =
        categories.any((c) => c.kind == TagCategoryKind.location);

    if (!hasCast || !hasLocation) {
      final db = await _db;
      final now = DateTime.now();
      if (!hasCast) {
        await db.insert(
          _categoriesTable,
          _categoryToRow(TagCategory(
            id: _uuid.v4(),
            projectId: projectId,
            kind: TagCategoryKind.cast,
            name: 'Cast',
            allowMultiple: true,
            orderIndex: -2,
            createdAt: now,
            updatedAt: now,
          )),
        );
      }
      if (!hasLocation) {
        await db.insert(
          _categoriesTable,
          _categoryToRow(TagCategory(
            id: _uuid.v4(),
            projectId: projectId,
            kind: TagCategoryKind.location,
            name: 'Location',
            allowMultiple: false,
            orderIndex: -1,
            createdAt: now,
            updatedAt: now,
          )),
        );
      }
      categories = await fetchCategories(projectId);
    }
    return categories;
  }

  Future<List<TagCategory>> fetchCategories(String projectId) async {
    final db = await _db;
    final rows = await db.query(
      _categoriesTable,
      where: 'projectId = ?',
      whereArgs: [projectId],
      orderBy: 'orderIndex ASC',
    );
    return rows.map(_categoryFromRow).toList();
  }

  /// Creates a new user-defined category. Always multi-select, per the
  /// custom-category requirement.
  Future<TagCategory> createCustomCategory(
      String projectId, String name) async {
    final db = await _db;
    final now = DateTime.now();
    final existingCount = (await fetchCategories(projectId)).length;
    final category = TagCategory(
      id: _uuid.v4(),
      projectId: projectId,
      kind: TagCategoryKind.custom,
      name: name,
      allowMultiple: true,
      orderIndex: existingCount,
      createdAt: now,
      updatedAt: now,
    );
    await db.insert(_categoriesTable, _categoryToRow(category));
    await _emitCategories(projectId);
    return category;
  }

  Future<void> renameCategory(TagCategory category, String newName) async {
    final db = await _db;
    final updated = category.copyWith(name: newName, updatedAt: DateTime.now());
    await db.update(
      _categoriesTable,
      _categoryToRow(updated),
      where: 'id = ?',
      whereArgs: [category.id],
    );
    await _emitCategories(category.projectId);
  }

  /// Deletes a custom category and all its values. Cast/Location can't be
  /// deleted -- they're the two built-in categories.
  Future<void> deleteCategory(TagCategory category) async {
    if (category.kind != TagCategoryKind.custom) return;
    final db = await _db;
    await db.delete(_valuesTable, where: 'categoryId = ?', whereArgs: [category.id]);
    await db.delete(_categoriesTable, where: 'id = ?', whereArgs: [category.id]);
    _valueControllers.remove(category.id);
    await _emitCategories(category.projectId);
  }

  /// Real-time stream of a category's values, in display order.
  Stream<List<TagValue>> watchValues(String categoryId) {
    final controller = _valueControllerFor(categoryId);
    _emitValues(categoryId);
    return controller.stream;
  }

  Future<void> _emitValues(String categoryId) async {
    final controller = _valueControllerFor(categoryId);
    try {
      final values = await fetchValues(categoryId);
      if (!controller.isClosed) {
        controller.add(values);
      }
    } catch (error, stackTrace) {
      _logger.e('Tag values stream error', error: error, stackTrace: stackTrace);
      if (!controller.isClosed) {
        controller.addError(error, stackTrace);
      }
    }
  }

  Future<List<TagValue>> fetchValues(String categoryId) async {
    final db = await _db;
    final rows = await db.query(
      _valuesTable,
      where: 'categoryId = ?',
      whereArgs: [categoryId],
      orderBy: 'orderIndex ASC',
    );
    return rows.map(_valueFromRow).toList();
  }

  Future<TagValue> createValue(
      String categoryId, String projectId, String name) async {
    final db = await _db;
    final now = DateTime.now();
    final existingCount = (await fetchValues(categoryId)).length;
    final value = TagValue(
      id: _uuid.v4(),
      categoryId: categoryId,
      projectId: projectId,
      name: name,
      orderIndex: existingCount,
      createdAt: now,
      updatedAt: now,
    );
    await db.insert(_valuesTable, _valueToRow(value));
    await _emitValues(categoryId);
    return value;
  }

  Future<void> renameValue(TagValue value, String newName) async {
    final db = await _db;
    final updated = value.copyWith(name: newName, updatedAt: DateTime.now());
    await db.update(
      _valuesTable,
      _valueToRow(updated),
      where: 'id = ?',
      whereArgs: [value.id],
    );
    await _emitValues(value.categoryId);
  }

  Future<void> deleteValue(TagValue value) async {
    final db = await _db;
    await db.delete(_valuesTable, where: 'id = ?', whereArgs: [value.id]);
    await _emitValues(value.categoryId);
  }

  /// Persists a full reorder of a category's values (drag-to-reorder in the
  /// management screen).
  Future<void> reorderValues(String categoryId, List<TagValue> inOrder) async {
    final db = await _db;
    final batch = db.batch();
    for (var i = 0; i < inOrder.length; i++) {
      batch.update(
        _valuesTable,
        {'orderIndex': i},
        where: 'id = ?',
        whereArgs: [inOrder[i].id],
      );
    }
    await batch.commit(noResult: true);
    await _emitValues(categoryId);
  }

  Map<String, Object?> _categoryToRow(TagCategory category) {
    return {
      'id': category.id,
      'projectId': category.projectId,
      'kind': category.kind.name,
      'name': category.name,
      'allowMultiple': category.allowMultiple ? 1 : 0,
      'orderIndex': category.orderIndex,
      'createdAt': category.createdAt.millisecondsSinceEpoch,
      'updatedAt': category.updatedAt.millisecondsSinceEpoch,
    };
  }

  TagCategory _categoryFromRow(Map<String, Object?> row) {
    return TagCategory(
      id: row['id']! as String,
      projectId: row['projectId']! as String,
      kind: TagCategoryKind.values
          .firstWhere((k) => k.name == row['kind'] as String),
      name: row['name']! as String,
      allowMultiple: (row['allowMultiple'] as int? ?? 1) == 1,
      orderIndex: row['orderIndex']! as int,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row['createdAt']! as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updatedAt']! as int),
    );
  }

  Map<String, Object?> _valueToRow(TagValue value) {
    return {
      'id': value.id,
      'categoryId': value.categoryId,
      'projectId': value.projectId,
      'name': value.name,
      'orderIndex': value.orderIndex,
      'createdAt': value.createdAt.millisecondsSinceEpoch,
      'updatedAt': value.updatedAt.millisecondsSinceEpoch,
    };
  }

  TagValue _valueFromRow(Map<String, Object?> row) {
    return TagValue(
      id: row['id']! as String,
      categoryId: row['categoryId']! as String,
      projectId: row['projectId']! as String,
      name: row['name']! as String,
      orderIndex: row['orderIndex']! as int,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row['createdAt']! as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updatedAt']! as int),
    );
  }
}
