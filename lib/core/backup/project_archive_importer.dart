import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:logger/logger.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../database/app_database.dart';
import 'project_archive.dart';

/// The project created by a successful import.
class ImportedProject {
  final String projectId;
  final String name;

  const ImportedProject({required this.projectId, required this.name});
}

/// Restores a `.prodraft` backup archive (see [kProjectArchiveFormat]) as a
/// new project.
///
/// Every row id is remapped to a fresh UUID so an archive can be imported
/// alongside the project it was exported from (or imported twice) without
/// colliding, and all reference columns -- including the tag-category keys
/// inside `shots.customTagValues` -- are rewritten through the same map.
/// Managed files are copied under the new project id and the path columns
/// updated to match.
class ProjectArchiveImporter {
  final AppDatabase _appDatabase;
  final Logger _logger;
  final Uuid _uuid;

  /// Overrides the ProDraft data root (which holds `images/` and
  /// `scripts/`) so tests can point at a temp directory.
  final Directory? _rootOverride;

  ProjectArchiveImporter(this._appDatabase,
      {Logger? logger, Directory? rootOverride})
      : _logger = logger ?? Logger(),
        _uuid = const Uuid(),
        _rootOverride = rootOverride;

  Future<ImportedProject> import(Uint8List bytes) async {
    final archive = ZipDecoder().decodeBytes(bytes);
    final manifest = _readJsonEntry(archive, kManifestEntryName)
        as Map<String, dynamic>;
    _validateManifest(manifest);

    final data = _readJsonEntry(archive, kDataEntryName)
        as Map<String, dynamic>;
    final oldProjectId = manifest['projectId'] as String;

    // One global id map across all tables: every exported row gets a fresh
    // id, and any column that pointed at an exported row follows it.
    final idMap = <String, String>{};
    for (final spec in kProjectArchiveTables) {
      for (final row in _rowsOf(data, spec.table)) {
        final id = row['id'];
        if (id is String) {
          idMap[id] = _uuid.v4();
        }
      }
    }
    final newProjectId = idMap[oldProjectId];
    if (newProjectId == null) {
      throw const FormatException('Backup file has no project row');
    }

    final root = _rootOverride ?? await prodraftRootDir();
    await _extractFiles(archive, root, oldProjectId, newProjectId);

    final db = await _appDatabase.database;
    final projectName = await _availableProjectName(
        db, (manifest['projectName'] as String?) ?? 'Imported project');

    try {
      await db.transaction((txn) async {
        for (final spec in kProjectArchiveTables) {
          final columns = await _tableColumns(txn, spec.table);
          for (final raw in _rowsOf(data, spec.table)) {
            final row = _remapRow(spec, raw, idMap, newProjectId,
                oldProjectId: oldProjectId);
            if (spec.table == AppDatabase.projectsTable) {
              row['name'] = projectName;
            }
            // An older archive may lack newer columns (SQLite defaults fill
            // them in); a same-version archive never has extra ones, but
            // drop unknowns anyway rather than fail the whole restore.
            row.removeWhere((key, _) => !columns.contains(key));
            await txn.insert(spec.table, row);
          }
        }
      });
    } catch (error) {
      await _deleteExtractedFiles(root, newProjectId);
      rethrow;
    }

    _logger.i('Imported project $oldProjectId as $newProjectId');
    return ImportedProject(projectId: newProjectId, name: projectName);
  }

  void _validateManifest(Map<String, dynamic> manifest) {
    if (manifest['format'] != kProjectArchiveFormat) {
      throw const FormatException('Not a preCine backup file');
    }
    final formatVersion = manifest['formatVersion'] as int? ?? 0;
    final dbVersion = manifest['dbVersion'] as int? ?? 0;
    if (formatVersion > kProjectArchiveFormatVersion ||
        dbVersion > AppDatabase.databaseVersion) {
      throw const FormatException(
          'This backup was created by a newer version of preCine. '
          'Update the app and try again.');
    }
  }

  Object? _readJsonEntry(Archive archive, String name) {
    final entry = archive.findFile(name);
    if (entry == null) {
      throw FormatException('Backup file is missing $name');
    }
    return jsonDecode(utf8.decode(entry.content as List<int>));
  }

  List<Map<String, dynamic>> _rowsOf(Map<String, dynamic> data, String table) {
    final rows = data[table];
    if (rows is! List) {
      return const [];
    }
    return rows.cast<Map<String, dynamic>>();
  }

  Map<String, Object?> _remapRow(
    ProjectArchiveTable spec,
    Map<String, dynamic> raw,
    Map<String, String> idMap,
    String newProjectId, {
    required String oldProjectId,
  }) {
    final row = Map<String, Object?>.from(raw);
    final oldId = row['id'];
    row['id'] = oldId is String ? idMap[oldId] : _uuid.v4();
    if (row.containsKey('projectId')) {
      row['projectId'] = newProjectId;
    }
    for (final column in spec.refColumns) {
      final value = row[column];
      // A dangling reference in the source stays dangling, same as before
      // the export -- never invent a mapping for it.
      if (value is String && value.isNotEmpty) {
        row[column] = idMap[value] ?? value;
      }
    }
    for (final column in spec.pathColumns) {
      final value = row[column];
      if (value is String && isManagedRelativePath(value)) {
        row[column] = _remapPath(value, oldProjectId, newProjectId);
      }
    }
    if (spec.table == AppDatabase.shotsTable) {
      _remapCustomTagValues(row, idMap);
    }
    return row;
  }

  /// `shots.customTagValues` is a JSON map keyed by tag-category id; the
  /// keys must follow the categories to their new ids.
  void _remapCustomTagValues(
      Map<String, Object?> row, Map<String, String> idMap) {
    final raw = row['customTagValues'];
    if (raw is! String || raw.isEmpty) {
      return;
    }
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) {
      return;
    }
    row['customTagValues'] = jsonEncode({
      for (final entry in decoded.entries)
        idMap[entry.key] ?? entry.key: entry.value,
    });
  }

  /// Rewrites `images/<old>/...` / `scripts/<old>/...` to the new project
  /// id, normalizing Windows separators so the value works on any platform.
  String _remapPath(String value, String oldProjectId, String newProjectId) {
    return value
        .replaceAll(r'\', '/')
        .replaceFirst('/$oldProjectId/', '/$newProjectId/');
  }

  /// Writes the archive's `files/` entries under the new project id, before
  /// any database write so a failed restore never leaves rows pointing at
  /// missing files.
  Future<void> _extractFiles(
    Archive archive,
    Directory root,
    String oldProjectId,
    String newProjectId,
  ) async {
    for (final entry in archive.files) {
      if (!entry.isFile || !entry.name.startsWith(kFilesEntryPrefix)) {
        continue;
      }
      final relative = _remapPath(
          entry.name.substring(kFilesEntryPrefix.length),
          oldProjectId,
          newProjectId);
      final target = File(p.join(root.path, relative));
      await target.parent.create(recursive: true);
      await target.writeAsBytes(entry.content as List<int>, flush: true);
    }
  }

  /// Best-effort cleanup when the database transaction fails after files
  /// were already extracted.
  Future<void> _deleteExtractedFiles(Directory root, String projectId) async {
    for (final subDir in ['images', 'scripts']) {
      try {
        final dir = Directory(p.join(root.path, subDir, projectId));
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      } catch (error) {
        _logger.w('Failed to clean up $subDir for aborted import',
            error: error);
      }
    }
  }

  /// Keeps the original name unless it collides with an existing project,
  /// in which case " (Imported)", " (Imported 2)", ... is appended so both
  /// stay tellable apart in the project list.
  Future<String> _availableProjectName(Database db, String name) async {
    final rows =
        await db.query(AppDatabase.projectsTable, columns: ['name']);
    final existing = rows.map((row) => row['name'] as String).toSet();
    if (!existing.contains(name)) {
      return name;
    }
    var attempt = 1;
    while (true) {
      final candidate =
          attempt == 1 ? '$name (Imported)' : '$name (Imported $attempt)';
      if (!existing.contains(candidate)) {
        return candidate;
      }
      attempt++;
    }
  }

  Future<Set<String>> _tableColumns(
      DatabaseExecutor db, String table) async {
    final rows = await db.rawQuery('PRAGMA table_info($table)');
    return rows.map((row) => row['name'] as String).toSet();
  }
}
