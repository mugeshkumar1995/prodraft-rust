import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:logger/logger.dart';
import 'package:path/path.dart' as p;

import '../../src/rust/api.dart' as rust;
import '../database/app_database.dart';
import '../native/engine.dart';
import 'project_archive.dart';

/// Builds a `.prodraft` backup archive (see [kProjectArchiveFormat]) for a
/// single project: every database row that belongs to it plus its managed
/// image and script files. The result can be restored on any machine with
/// [ProjectArchiveImporter].
class ProjectArchiveExporter {
  final AppDatabase _appDatabase;
  final Logger _logger;

  /// Overrides the ProDraft data root (which holds `images/` and
  /// `scripts/`) so tests can point at a temp directory.
  final Directory? _rootOverride;

  ProjectArchiveExporter(this._appDatabase,
      {Logger? logger, Directory? rootOverride})
      : _logger = logger ?? Logger(),
        _rootOverride = rootOverride;

  /// Desktop saves stream files directly to disk on a Rust worker.
  /// The picker on mobile requires a complete buffer, so it uses [build].
  Future<void> saveTo(String projectId, String destination) async {
    if (!await nativeReady) {
      throw StateError('The native backup writer is unavailable');
    }
    final root = _rootOverride ?? await prodraftRootDir();
    final archive = await _snapshot(projectId);
    final count = await rust.exportBackup(
      root: root.path,
      projectId: projectId,
      manifest: archive.manifest,
      data: archive.data,
      destination: destination,
    );
    _logger.i('Exported project $projectId ($count files)');
  }

  Future<({String manifest, String data})> _snapshot(String projectId) async {
    final db = await _appDatabase.database;

    final data = <String, List<Map<String, Object?>>>{};
    for (final spec in kProjectArchiveTables) {
      // `projects` has no projectId column: its own id is the project id.
      final rows = spec.table == AppDatabase.projectsTable
          ? await db.query(spec.table, where: 'id = ?', whereArgs: [projectId])
          : await db.query(spec.table,
              where: 'projectId = ?', whereArgs: [projectId]);
      data[spec.table] = rows;
    }

    final projectRows = data[AppDatabase.projectsTable]!;
    if (projectRows.isEmpty) {
      throw StateError('Project $projectId not found');
    }

    final manifest = <String, Object?>{
      'format': kProjectArchiveFormat,
      'formatVersion': kProjectArchiveFormatVersion,
      'dbVersion': AppDatabase.databaseVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'projectId': projectId,
      'projectName': projectRows.first['name'],
    };
    return Isolate.run(
      () => (manifest: jsonEncode(manifest), data: jsonEncode(data)),
    );
  }

  /// In-memory format for platforms whose save picker requires bytes.
  Future<Uint8List> build(String projectId) async {
    final snapshot = await _snapshot(projectId);
    final archive = Archive();
    void addEntry(String name, List<int> bytes) {
      archive.addFile(ArchiveFile(name, bytes.length, bytes));
    }

    addEntry(kManifestEntryName, utf8.encode(snapshot.manifest));
    addEntry(kDataEntryName, utf8.encode(snapshot.data));
    final fileCount = await _addProjectFiles(projectId, addEntry);

    final encoded = ZipEncoder().encode(archive);
    if (encoded == null) {
      throw StateError('Failed to encode backup archive');
    }
    _logger.i('Exported project $projectId ($fileCount files)');
    return Uint8List.fromList(encoded);
  }

  /// Adds everything under `images/<projectId>/` and `scripts/<projectId>/`
  /// (reference images, paint output, the image library, the script PDF)
  /// under the archive's `files/` prefix, keyed by root-relative path.
  Future<int> _addProjectFiles(
    String projectId,
    void Function(String name, List<int> bytes) addEntry,
  ) async {
    final root = _rootOverride ?? await prodraftRootDir();
    var count = 0;
    for (final subDir in ['images', 'scripts']) {
      final dir = Directory(p.join(root.path, subDir, projectId));
      if (!await dir.exists()) {
        continue;
      }
      final files = dir.list(recursive: true, followLinks: false);
      await for (final entity in files) {
        if (entity is! File) {
          continue;
        }
        final relative = p
            .relative(entity.path, from: root.path)
            .replaceAll(r'\', '/');
        addEntry('$kFilesEntryPrefix$relative', await entity.readAsBytes());
        count++;
      }
    }
    return count;
  }
}
