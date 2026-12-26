import 'dart:async';
import 'dart:convert';

import 'package:logger/logger.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import 'models/contact.dart';

/// Repository for the project's cast & crew contacts.
class ContactRepository {
  static const _table = AppDatabase.contactsTable;
  static const _uuid = Uuid();

  final AppDatabase _appDatabase;
  final Logger _logger;
  final StreamController<List<Contact>> _contactsController =
      StreamController<List<Contact>>.broadcast();

  ContactRepository({required AppDatabase appDatabase, Logger? logger})
      : _appDatabase = appDatabase,
        _logger = logger ?? Logger();

  Future<Database> get _db => _appDatabase.database;

  Stream<List<Contact>> watchContacts(String projectId) {
    _emitContacts(projectId);
    return _contactsController.stream;
  }

  /// Re-runs the query and re-emits, picking up rows written by another
  /// app instance (the stream otherwise only updates on local writes).
  Future<void> refresh(String projectId) async {
    await _emitContacts(projectId);
  }

  Future<List<Contact>> fetchContacts(String projectId) async {
    final db = await _db;
    final rows = await db.query(
      _table,
      where: 'projectId = ?',
      whereArgs: [projectId],
      orderBy: 'orderIndex ASC',
    );
    return rows.map(_contactFromRow).toList();
  }

  Future<Contact> createContact(Contact contact) async {
    final db = await _db;
    final now = DateTime.now();
    final id = contact.id.isEmpty ? _uuid.v4() : contact.id;
    final withId = contact.copyWith(id: id, updatedAt: now);
    await db.insert(_table, _contactToRow(withId));
    await _emitContacts(contact.projectId);
    return withId;
  }

  Future<void> updateContact(Contact contact) async {
    final db = await _db;
    final updated = contact.copyWith(updatedAt: DateTime.now());
    await db.update(
      _table,
      _contactToRow(updated),
      where: 'projectId = ? AND id = ?',
      whereArgs: [contact.projectId, contact.id],
    );
    await _emitContacts(contact.projectId);
  }

  Future<void> deleteContact(String projectId, String contactId) async {
    final db = await _db;
    await db.delete(
      _table,
      where: 'projectId = ? AND id = ?',
      whereArgs: [projectId, contactId],
    );
    await _emitContacts(projectId);
  }

  Future<void> deleteProjectData(DatabaseExecutor txn, String projectId) async {
    await txn.delete(
      _table,
      where: 'projectId = ?',
      whereArgs: [projectId],
    );
  }

  // --- helpers -------------------------------------------------------------

  Future<void> _emitContacts(String projectId) async {
    try {
      final contacts = await fetchContacts(projectId);
      if (!_contactsController.isClosed) {
        _contactsController.add(contacts);
      }
    } catch (error, stackTrace) {
      _logger.e('Contacts stream error', error: error, stackTrace: stackTrace);
      if (!_contactsController.isClosed) {
        _contactsController.addError(error, stackTrace);
      }
    }
  }

  Map<String, Object?> _contactToRow(Contact contact) {
    return {
      'id': contact.id,
      'projectId': contact.projectId,
      'name': contact.name,
      'type': contact.type.name,
      'role': contact.role,
      'phone': contact.phone,
      'email': contact.email,
      'emergencyName': contact.emergencyName,
      'emergencyPhone': contact.emergencyPhone,
      'notes': contact.notes,
      'unavailableDates': jsonEncode([
        for (final date in contact.unavailableDates)
          '${date.year.toString().padLeft(4, '0')}-'
              '${date.month.toString().padLeft(2, '0')}-'
              '${date.day.toString().padLeft(2, '0')}',
      ]),
      'orderIndex': contact.orderIndex,
      'createdAt': contact.createdAt.millisecondsSinceEpoch,
      'updatedAt': contact.updatedAt.millisecondsSinceEpoch,
    };
  }

  Contact _contactFromRow(Map<String, Object?> row) {
    return Contact(
      id: row['id']! as String,
      projectId: row['projectId']! as String,
      name: row['name']! as String,
      type: ContactType.values
          .firstWhere((v) => v.name == row['type']! as String),
      role: (row['role'] as String?) ?? '',
      phone: (row['phone'] as String?) ?? '',
      email: (row['email'] as String?) ?? '',
      emergencyName: (row['emergencyName'] as String?) ?? '',
      emergencyPhone: (row['emergencyPhone'] as String?) ?? '',
      notes: (row['notes'] as String?) ?? '',
      unavailableDates: _datesFromJson(row['unavailableDates'] as String?),
      orderIndex: row['orderIndex']! as int,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row['createdAt']! as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updatedAt']! as int),
    );
  }

  List<DateTime> _datesFromJson(String? raw) {
    if (raw == null || raw.isEmpty) {
      return const [];
    }
    final decoded = jsonDecode(raw);
    if (decoded is! List) {
      return const [];
    }
    final dates = <DateTime>[];
    for (final value in decoded) {
      final parsed = DateTime.tryParse(value.toString());
      if (parsed != null) {
        dates.add(DateTime(parsed.year, parsed.month, parsed.day));
      }
    }
    dates.sort();
    return dates;
  }
}
