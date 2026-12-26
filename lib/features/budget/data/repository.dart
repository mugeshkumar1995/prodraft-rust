import 'dart:async';

import 'package:logger/logger.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import 'models/budget_category.dart';
import 'models/budget_line_item.dart';

/// Repository for budget categories and their line items.
class BudgetRepository {
  static const _categoriesTable = AppDatabase.budgetCategoriesTable;
  static const _itemsTable = AppDatabase.budgetLineItemsTable;
  static const _uuid = Uuid();

  final AppDatabase _appDatabase;
  final Logger _logger;
  final StreamController<List<BudgetCategory>> _categoriesController =
      StreamController<List<BudgetCategory>>.broadcast();
  final StreamController<List<BudgetLineItem>> _itemsController =
      StreamController<List<BudgetLineItem>>.broadcast();

  BudgetRepository({required AppDatabase appDatabase, Logger? logger})
      : _appDatabase = appDatabase,
        _logger = logger ?? Logger();

  Future<Database> get _db => _appDatabase.database;

  // --- categories ------------------------------------------------------

  Stream<List<BudgetCategory>> watchCategories(String projectId) {
    _emitCategories(projectId);
    return _categoriesController.stream;
  }

  /// Re-runs both queries and re-emits, picking up rows written by another
  /// app instance (the streams otherwise only update on local writes).
  Future<void> refresh(String projectId) async {
    await _emitCategories(projectId);
    await _emitLineItems(projectId);
  }

  Future<List<BudgetCategory>> fetchCategories(String projectId) async {
    final db = await _db;
    final rows = await db.query(
      _categoriesTable,
      where: 'projectId = ?',
      whereArgs: [projectId],
      orderBy: 'orderIndex ASC',
    );
    return rows.map(_categoryFromRow).toList();
  }

  Future<BudgetCategory> createCategory(BudgetCategory category) async {
    final db = await _db;
    final now = DateTime.now();
    final id = category.id.isEmpty ? _uuid.v4() : category.id;
    final withId = category.copyWith(id: id, updatedAt: now);
    await db.insert(_categoriesTable, _categoryToRow(withId));
    await _emitCategories(category.projectId);
    return withId;
  }

  Future<void> updateCategory(BudgetCategory category) async {
    final db = await _db;
    final updated = category.copyWith(updatedAt: DateTime.now());
    await db.update(
      _categoriesTable,
      _categoryToRow(updated),
      where: 'projectId = ? AND id = ?',
      whereArgs: [category.projectId, category.id],
    );
    await _emitCategories(category.projectId);
  }

  /// Deletes a category and all of its line items.
  Future<void> deleteCategory(String projectId, String categoryId) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete(
        _itemsTable,
        where: 'projectId = ? AND categoryId = ?',
        whereArgs: [projectId, categoryId],
      );
      await txn.delete(
        _categoriesTable,
        where: 'projectId = ? AND id = ?',
        whereArgs: [projectId, categoryId],
      );
    });
    await _emitCategories(projectId);
    await _emitLineItems(projectId);
  }

  // --- line items --------------------------------------------------------

  Stream<List<BudgetLineItem>> watchLineItems(String projectId) {
    _emitLineItems(projectId);
    return _itemsController.stream;
  }

  Future<List<BudgetLineItem>> fetchLineItems(String projectId) async {
    final db = await _db;
    final rows = await db.query(
      _itemsTable,
      where: 'projectId = ?',
      whereArgs: [projectId],
      orderBy: 'orderIndex ASC',
    );
    return rows.map(_itemFromRow).toList();
  }

  Future<BudgetLineItem> createLineItem(BudgetLineItem item) async {
    final db = await _db;
    final now = DateTime.now();
    final id = item.id.isEmpty ? _uuid.v4() : item.id;
    final withId = item.copyWith(id: id, updatedAt: now);
    await db.insert(_itemsTable, _itemToRow(withId));
    await _emitLineItems(item.projectId);
    return withId;
  }

  Future<void> updateLineItem(BudgetLineItem item) async {
    final db = await _db;
    final updated = item.copyWith(updatedAt: DateTime.now());
    await db.update(
      _itemsTable,
      _itemToRow(updated),
      where: 'projectId = ? AND id = ?',
      whereArgs: [item.projectId, item.id],
    );
    await _emitLineItems(item.projectId);
  }

  Future<void> deleteLineItem(String projectId, String itemId) async {
    final db = await _db;
    await db.delete(
      _itemsTable,
      where: 'projectId = ? AND id = ?',
      whereArgs: [projectId, itemId],
    );
    await _emitLineItems(projectId);
  }

  Future<void> deleteProjectData(DatabaseExecutor txn, String projectId) async {
    await txn.delete(
      _itemsTable,
      where: 'projectId = ?',
      whereArgs: [projectId],
    );
    await txn.delete(
      _categoriesTable,
      where: 'projectId = ?',
      whereArgs: [projectId],
    );
  }

  // --- helpers -------------------------------------------------------------

  Future<void> _emitCategories(String projectId) async {
    try {
      final categories = await fetchCategories(projectId);
      if (!_categoriesController.isClosed) {
        _categoriesController.add(categories);
      }
    } catch (error, stackTrace) {
      _logger.e('Budget categories stream error',
          error: error, stackTrace: stackTrace);
      if (!_categoriesController.isClosed) {
        _categoriesController.addError(error, stackTrace);
      }
    }
  }

  Future<void> _emitLineItems(String projectId) async {
    try {
      final items = await fetchLineItems(projectId);
      if (!_itemsController.isClosed) {
        _itemsController.add(items);
      }
    } catch (error, stackTrace) {
      _logger.e('Budget line items stream error',
          error: error, stackTrace: stackTrace);
      if (!_itemsController.isClosed) {
        _itemsController.addError(error, stackTrace);
      }
    }
  }

  Map<String, Object?> _categoryToRow(BudgetCategory category) {
    return {
      'id': category.id,
      'projectId': category.projectId,
      'name': category.name,
      'orderIndex': category.orderIndex,
      'createdAt': category.createdAt.millisecondsSinceEpoch,
      'updatedAt': category.updatedAt.millisecondsSinceEpoch,
    };
  }

  BudgetCategory _categoryFromRow(Map<String, Object?> row) {
    return BudgetCategory(
      id: row['id']! as String,
      projectId: row['projectId']! as String,
      name: row['name']! as String,
      orderIndex: row['orderIndex']! as int,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row['createdAt']! as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updatedAt']! as int),
    );
  }

  Map<String, Object?> _itemToRow(BudgetLineItem item) {
    return {
      'id': item.id,
      'projectId': item.projectId,
      'categoryId': item.categoryId,
      'description': item.description,
      'budgetedAmount': item.budgetedAmount,
      'actualAmount': item.actualAmount,
      'actualDate': item.actualDate?.millisecondsSinceEpoch,
      'notes': item.notes,
      'orderIndex': item.orderIndex,
      'createdAt': item.createdAt.millisecondsSinceEpoch,
      'updatedAt': item.updatedAt.millisecondsSinceEpoch,
    };
  }

  BudgetLineItem _itemFromRow(Map<String, Object?> row) {
    return BudgetLineItem(
      id: row['id']! as String,
      projectId: row['projectId']! as String,
      categoryId: row['categoryId']! as String,
      description: row['description']! as String,
      budgetedAmount: (row['budgetedAmount']! as num).toDouble(),
      actualAmount: (row['actualAmount']! as num).toDouble(),
      actualDate: row['actualDate'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(row['actualDate']! as int),
      notes: (row['notes'] as String?) ?? '',
      orderIndex: row['orderIndex']! as int,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row['createdAt']! as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updatedAt']! as int),
    );
  }
}
