import 'dart:async';

import 'package:logger/logger.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import 'models/option_value.dart';
import 'models/shot_enums.dart';

/// Repository for the Status/Shot Size/Shot Type/Movement master lists that
/// feed the shot list's dropdowns.
///
/// Follows the same conventions as `TagRepository`: one broadcast stream per
/// project+field, re-queried and re-emitted on every write. The first watch
/// of a project+field lazily seeds it with the app's built-in defaults (the
/// same values that used to be hardcoded in `shot_enums.dart`), so existing
/// projects and freshly-created ones both get them without a data migration.
class OptionRepository {
  static const _table = AppDatabase.optionValuesTable;
  static const _uuid = Uuid();

  final AppDatabase _appDatabase;
  final Logger _logger;

  final Map<String, StreamController<List<OptionValue>>> _controllers = {};

  OptionRepository({required AppDatabase appDatabase, Logger? logger})
      : _appDatabase = appDatabase,
        _logger = logger ?? Logger();

  Future<Database> get _db => _appDatabase.database;

  static String _controllerKey(String projectId, OptionField field) =>
      '$projectId:${field.name}';

  StreamController<List<OptionValue>> _controllerFor(
      String projectId, OptionField field) {
    return _controllers.putIfAbsent(
      _controllerKey(projectId, field),
      () => StreamController<List<OptionValue>>.broadcast(),
    );
  }

  /// Real-time stream of a project's values for [field], in display order.
  Stream<List<OptionValue>> watchValues(String projectId, OptionField field) {
    final controller = _controllerFor(projectId, field);
    _emitValues(projectId, field);
    return controller.stream;
  }

  Future<void> _emitValues(String projectId, OptionField field) async {
    final controller = _controllerFor(projectId, field);
    try {
      final values = await _fetchOrSeedValues(projectId, field);
      if (!controller.isClosed) {
        controller.add(values);
      }
    } catch (error, stackTrace) {
      _logger.e('Option values stream error', error: error, stackTrace: stackTrace);
      if (!controller.isClosed) {
        controller.addError(error, stackTrace);
      }
    }
  }

  Future<List<OptionValue>> _fetchOrSeedValues(
      String projectId, OptionField field) async {
    var values = await fetchValues(projectId, field);
    if (values.isEmpty) {
      final db = await _db;
      final now = DateTime.now();
      final defaults = _builtInDefaults(field);
      for (var i = 0; i < defaults.length; i++) {
        final (key, label, colorValue) = defaults[i];
        await db.insert(
          _table,
          _toRow(OptionValue(
            id: _uuid.v4(),
            field: field,
            projectId: projectId,
            key: key,
            label: label,
            colorValue: colorValue,
            isBuiltIn: true,
            orderIndex: i,
            createdAt: now,
            updatedAt: now,
          )),
        );
      }
      values = await fetchValues(projectId, field);
    }
    return values;
  }

  /// The app's shipped defaults for [field], in their original enum order.
  /// Only used to seed a project's master list the first time it's watched.
  static List<(String, String, int?)> _builtInDefaults(OptionField field) {
    switch (field) {
      case OptionField.status:
        return [
          for (final s in ShotStatus.values) (s.name, s.label, s.colorValue),
        ];
      case OptionField.shotSize:
        return [
          for (final t in ShotType.values) (t.name, t.label, t.colorValue),
        ];
      case OptionField.shotType:
        return [
          for (final a in CameraAngle.values) (a.name, a.label, null),
        ];
      case OptionField.movement:
        return [
          for (final m in CameraMovement.values) (m.name, m.label, null),
        ];
    }
  }

  Future<List<OptionValue>> fetchValues(
      String projectId, OptionField field) async {
    final db = await _db;
    final rows = await db.query(
      _table,
      where: 'projectId = ? AND field = ?',
      whereArgs: [projectId, field.name],
      orderBy: 'orderIndex ASC',
    );
    return rows.map(_fromRow).toList();
  }

  Future<OptionValue> createValue(
      String projectId, OptionField field, String label) async {
    final db = await _db;
    final now = DateTime.now();
    final existingCount = (await fetchValues(projectId, field)).length;
    final value = OptionValue(
      id: _uuid.v4(),
      field: field,
      projectId: projectId,
      key: _uuid.v4(),
      label: label,
      isBuiltIn: false,
      orderIndex: existingCount,
      createdAt: now,
      updatedAt: now,
    );
    await db.insert(_table, _toRow(value));
    await _emitValues(projectId, field);
    return value;
  }

  Future<void> renameValue(OptionValue value, String newLabel) async {
    final db = await _db;
    final updated = value.copyWith(label: newLabel, updatedAt: DateTime.now());
    await db.update(
      _table,
      _toRow(updated),
      where: 'id = ?',
      whereArgs: [value.id],
    );
    await _emitValues(value.projectId, value.field);
  }

  /// Deletes a value. Built-in defaults can't be deleted -- only reordered
  /// and supplemented -- so this is a no-op for them.
  Future<void> deleteValue(OptionValue value) async {
    if (value.isBuiltIn) return;
    final db = await _db;
    await db.delete(_table, where: 'id = ?', whereArgs: [value.id]);
    await _emitValues(value.projectId, value.field);
  }

  Future<void> reorderValues(
      String projectId, OptionField field, List<OptionValue> inOrder) async {
    final db = await _db;
    final batch = db.batch();
    for (var i = 0; i < inOrder.length; i++) {
      batch.update(
        _table,
        {'orderIndex': i},
        where: 'id = ?',
        whereArgs: [inOrder[i].id],
      );
    }
    await batch.commit(noResult: true);
    await _emitValues(projectId, field);
  }

  Map<String, Object?> _toRow(OptionValue value) {
    return {
      'id': value.id,
      'field': value.field.name,
      'projectId': value.projectId,
      'key': value.key,
      'label': value.label,
      'colorValue': value.colorValue,
      'isBuiltIn': value.isBuiltIn ? 1 : 0,
      'orderIndex': value.orderIndex,
      'createdAt': value.createdAt.millisecondsSinceEpoch,
      'updatedAt': value.updatedAt.millisecondsSinceEpoch,
    };
  }

  OptionValue _fromRow(Map<String, Object?> row) {
    return OptionValue(
      id: row['id']! as String,
      field: OptionField.values.firstWhere((f) => f.name == row['field'] as String),
      projectId: row['projectId']! as String,
      key: row['key']! as String,
      label: row['label']! as String,
      colorValue: row['colorValue'] as int?,
      isBuiltIn: (row['isBuiltIn'] as int? ?? 0) == 1,
      orderIndex: row['orderIndex']! as int,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row['createdAt']! as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updatedAt']! as int),
    );
  }
}
