import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:logger/logger.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

/// Manages the lifecycle of imported script PDF files.
///
/// PDFs live under `<appData>/ProDraft/scripts/<projectId>/<uuid>.pdf`.
/// The database stores paths *relative* to the ProDraft root
/// (e.g. `scripts/<projectId>/<uuid>.pdf`) because the absolute location can
/// change between installs on both Windows and Android. Call [init] once at
/// startup before using [resolve].
class PdfStorageService {
  /// App-wide singleton, shared between main() bootstrap and providers.
  static final PdfStorageService instance = PdfStorageService();

  static const _scriptsDirName = 'scripts';

  final Logger _logger;
  final Uuid _uuid;

  Directory? _root;

  PdfStorageService({Logger? logger})
      : _logger = logger ?? Logger(),
        _uuid = const Uuid();

  /// Resolves and caches the ProDraft data root. Safe to call repeatedly.
  /// No-op on web, where there is no filesystem to root into.
  Future<void> init() async {
    if (kIsWeb || _root != null) {
      return;
    }
    final docDir = await getApplicationDocumentsDirectory();
    final root = Directory(p.join(docDir.path, 'ProDraft'));
    if (!await root.exists()) {
      await root.create(recursive: true);
    }
    _root = root;
  }

  bool get isInitialized => _root != null;

  Directory get _rootDir {
    final root = _root;
    if (root == null) {
      throw StateError('PdfStorageService.init() has not been called');
    }
    return root;
  }

  /// Converts a relative DB path to an absolute file path.
  ///
  /// Legacy values that are already absolute paths are returned unchanged.
  String resolve(String storedPath) {
    if (p.isAbsolute(storedPath)) {
      return storedPath;
    }
    return p.join(_rootDir.path, storedPath);
  }

  /// Copies a PDF picked from disk into managed storage, replacing any
  /// previously imported script for the project. Returns the relative path
  /// to store in the database.
  Future<String> importFile(String sourcePath, String projectId) async {
    final relative = _newRelativePath(projectId);
    final target = File(p.join(_rootDir.path, relative));
    await target.parent.create(recursive: true);
    await File(sourcePath).copy(target.path);
    _logger.i('Imported script PDF to $relative');
    return relative;
  }

  /// Deletes a managed PDF file. Ignores missing files and never deletes
  /// legacy absolute paths it does not own.
  Future<void> delete(String storedPath) async {
    if (storedPath.isEmpty || p.isAbsolute(storedPath)) {
      return;
    }
    try {
      final file = File(p.join(_rootDir.path, storedPath));
      if (await file.exists()) {
        await file.delete();
      }
    } catch (error, stackTrace) {
      _logger.w('Failed to delete script PDF $storedPath',
          error: error, stackTrace: stackTrace);
    }
  }

  /// Removes the whole script directory for a project.
  Future<void> deleteProjectScripts(String projectId) async {
    try {
      final dir =
          Directory(p.join(_rootDir.path, _scriptsDirName, projectId));
      if (await dir.exists()) {
        await dir.delete(recursive: true);
        _logger.i('Deleted script directory for project $projectId');
      }
    } catch (error, stackTrace) {
      _logger.w('Failed to delete scripts for project $projectId',
          error: error, stackTrace: stackTrace);
    }
  }

  String _newRelativePath(String projectId) {
    return p.join(_scriptsDirName, projectId, '${_uuid.v4()}.pdf');
  }

  @visibleForTesting
  set rootForTesting(Directory dir) => _root = dir;
}
