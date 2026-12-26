import 'dart:async';

import 'package:logger/logger.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import 'models/reminder.dart';

/// Repository for the project's reminders.
class ReminderRepository {
  static const _table = AppDatabase.remindersTable;
  static const _uuid = Uuid();

  final AppDatabase _appDatabase;
  final Logger _logger;
  final StreamController<List<Reminder>> _remindersController =
      StreamController<List<Reminder>>.broadcast();

  ReminderRepository({required AppDatabase appDatabase, Logger? logger})
      : _appDatabase = appDatabase,
        _logger = logger ?? Logger();

  Future<Database> get _db => _appDatabase.database;

  Stream<List<Reminder>> watchReminders(String projectId) {
    _emitReminders(projectId);
    return _remindersController.stream;
  }

  /// Re-runs the query and re-emits, picking up rows written by another
  /// app instance (the stream otherwise only updates on local writes).
  Future<void> refresh(String projectId) async {
    await _emitReminders(projectId);
  }

  Future<List<Reminder>> fetchReminders(String projectId) async {
    final db = await _db;
    final rows = await db.query(
      _table,
      where: 'projectId = ?',
      whereArgs: [projectId],
      orderBy: 'orderIndex ASC',
    );
    return rows.map(_reminderFromRow).toList();
  }

  Future<Reminder> createReminder(Reminder reminder) async {
    final db = await _db;
    final now = DateTime.now();
    final id = reminder.id.isEmpty ? _uuid.v4() : reminder.id;
    final withId = reminder.copyWith(id: id, updatedAt: now);
    await db.insert(_table, _reminderToRow(withId));
    await _emitReminders(reminder.projectId);
    return withId;
  }

  Future<void> updateReminder(Reminder reminder) async {
    final db = await _db;
    final updated = reminder.copyWith(updatedAt: DateTime.now());
    await db.update(
      _table,
      _reminderToRow(updated),
      where: 'projectId = ? AND id = ?',
      whereArgs: [reminder.projectId, reminder.id],
    );
    await _emitReminders(reminder.projectId);
  }

  Future<void> deleteReminder(String projectId, String reminderId) async {
    final db = await _db;
    await db.delete(
      _table,
      where: 'projectId = ? AND id = ?',
      whereArgs: [projectId, reminderId],
    );
    await _emitReminders(projectId);
  }

  Future<void> deleteProjectData(DatabaseExecutor txn, String projectId) async {
    await txn.delete(
      _table,
      where: 'projectId = ?',
      whereArgs: [projectId],
    );
  }

  // --- helpers -------------------------------------------------------------

  Future<void> _emitReminders(String projectId) async {
    try {
      final reminders = await fetchReminders(projectId);
      if (!_remindersController.isClosed) {
        _remindersController.add(reminders);
      }
    } catch (error, stackTrace) {
      _logger.e('Reminders stream error', error: error, stackTrace: stackTrace);
      if (!_remindersController.isClosed) {
        _remindersController.addError(error, stackTrace);
      }
    }
  }

  Map<String, Object?> _reminderToRow(Reminder reminder) {
    return {
      'id': reminder.id,
      'projectId': reminder.projectId,
      'title': reminder.title,
      'dueDate': reminder.dueDate?.millisecondsSinceEpoch,
      'notes': reminder.notes,
      'done': reminder.done ? 1 : 0,
      'orderIndex': reminder.orderIndex,
      'createdAt': reminder.createdAt.millisecondsSinceEpoch,
      'updatedAt': reminder.updatedAt.millisecondsSinceEpoch,
    };
  }

  Reminder _reminderFromRow(Map<String, Object?> row) {
    return Reminder(
      id: row['id']! as String,
      projectId: row['projectId']! as String,
      title: row['title']! as String,
      dueDate: row['dueDate'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(row['dueDate']! as int),
      notes: (row['notes'] as String?) ?? '',
      done: (row['done'] as int? ?? 0) != 0,
      orderIndex: row['orderIndex']! as int,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row['createdAt']! as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updatedAt']! as int),
    );
  }
}
