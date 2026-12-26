import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:logger/logger.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

/// Manages the lifecycle of image files for shots, storyboard panels, and
/// the paint editor.
///
/// Images live under `<appData>/ProDraft/images/<projectId>/<uuid>.<ext>`.
/// The database stores paths *relative* to the ProDraft root
/// (e.g. `images/<projectId>/<uuid>.png`) because the absolute location can
/// change between installs on both Windows and Android. Call [init] once at
/// startup before using [resolve].
class ImageStorageService {
  /// App-wide singleton, shared between main() bootstrap and providers.
  static final ImageStorageService instance = ImageStorageService();

  static const _imagesDirName = 'images';
  static const _libraryDirName = 'library';

  /// Suffix of the paint editor's sidecar document, which stores the
  /// editable vector layers beside the flattened PNG they render to
  /// (`images/p/abc.png` -> `images/p/abc.paint.json`). Owned here because
  /// this service also has to delete and sweep them alongside the image.
  static const paintSidecarExtension = '.paint.json';

  /// Sidecar document path for a saved image path.
  static String sidecarPathFor(String imagePath) {
    final dot = imagePath.lastIndexOf('.');
    final stem = dot <= 0 ? imagePath : imagePath.substring(0, dot);
    return '$stem$paintSidecarExtension';
  }

  /// The image a sidecar belongs to, or null when [path] is not a sidecar.
  static String? imagePathForSidecar(String path) {
    if (!path.endsWith(paintSidecarExtension)) {
      return null;
    }
    return '${path.substring(0, path.length - paintSidecarExtension.length)}.png';
  }

  final Logger _logger;
  final Uuid _uuid;

  Directory? _root;

  ImageStorageService({Logger? logger})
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
      throw StateError('ImageStorageService.init() has not been called');
    }
    return root;
  }

  /// Converts a relative DB path to an absolute file path.
  ///
  /// Legacy values that are already absolute paths or network URLs are
  /// returned unchanged.
  String resolve(String storedPath) {
    if (storedPath.startsWith('http://') ||
        storedPath.startsWith('https://') ||
        p.isAbsolute(storedPath)) {
      return storedPath;
    }
    return p.join(_rootDir.path, storedPath);
  }

  /// Copies an image picked via image_picker into managed storage.
  /// Returns the relative path to store in the database.
  Future<String> importPicked(XFile picked, String projectId) async {
    final extension = p.extension(picked.path).isNotEmpty
        ? p.extension(picked.path)
        : '.png';
    final relative = _newRelativePath(projectId, extension);
    final target = File(p.join(_rootDir.path, relative));
    await target.parent.create(recursive: true);
    await picked.saveTo(target.path);
    _logger.i('Imported image to $relative');
    return relative;
  }

  /// Copies a local image file into the project's reference library under
  /// the given shot-type [category] (a [ShotType] option key such as
  /// 'twoShot'). Library images are offered as suggestions when attaching
  /// a reference image to a shot of that type. Returns the relative path.
  Future<String> importLibraryFile(
    String sourcePath,
    String projectId,
    String category,
  ) async {
    final extension = p.extension(sourcePath).isNotEmpty
        ? p.extension(sourcePath)
        : '.png';
    final relative = p.join(_imagesDirName, projectId, _libraryDirName,
        category, '${_uuid.v4()}$extension');
    final target = File(p.join(_rootDir.path, relative));
    await target.parent.create(recursive: true);
    await File(sourcePath).copy(target.path);
    _logger.i('Imported library image to $relative');
    return relative;
  }

  /// Lists the project's library images, keyed by shot-type category.
  /// Values are relative paths (forward-slash separated).
  Future<Map<String, List<String>>> listLibraryImages(String projectId) async {
    final dir = Directory(
        p.join(_rootDir.path, _imagesDirName, projectId, _libraryDirName));
    if (!await dir.exists()) {
      return {};
    }
    final result = <String, List<String>>{};
    await for (final categoryEntity in dir.list()) {
      if (categoryEntity is! Directory) {
        continue;
      }
      final paths = <String>[];
      await for (final entity in categoryEntity.list()) {
        if (entity is File) {
          paths.add(p
              .relative(entity.path, from: _rootDir.path)
              .replaceAll(r'\', '/'));
        }
      }
      if (paths.isNotEmpty) {
        paths.sort();
        result[p.basename(categoryEntity.path)] = paths;
      }
    }
    return result;
  }

  /// Copies a library image into normal managed storage so the shot owns
  /// an independent copy (removing either one never breaks the other).
  /// Returns the relative path to store in the database.
  Future<String> copyFromLibrary(
    String libraryRelativePath,
    String projectId,
  ) async {
    final source = File(p.join(_rootDir.path, libraryRelativePath));
    final relative =
        _newRelativePath(projectId, p.extension(libraryRelativePath));
    final target = File(p.join(_rootDir.path, relative));
    await target.parent.create(recursive: true);
    await source.copy(target.path);
    return relative;
  }

  /// Downloads an image from [url] into managed storage (e.g. a reference
  /// still suggestion). Returns the relative path to store in the database.
  Future<String> importUrl(String url, String projectId) async {
    final uri = Uri.parse(url);
    final urlExtension = p.extension(uri.path).toLowerCase();
    final extension = const {'.jpg', '.jpeg', '.png', '.gif', '.webp'}
            .contains(urlExtension)
        ? urlExtension
        : '.jpg';
    final client = HttpClient();
    try {
      final request = await client.getUrl(uri);
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException(
            'HTTP ${response.statusCode} downloading image', uri: uri);
      }
      final bytes = await consolidateHttpClientResponseBytes(response);
      final relative = _newRelativePath(projectId, extension);
      final target = File(p.join(_rootDir.path, relative));
      await target.parent.create(recursive: true);
      await target.writeAsBytes(bytes, flush: true);
      _logger.i('Downloaded image from $url to $relative');
      return relative;
    } finally {
      client.close();
    }
  }

  /// Writes PNG bytes (e.g. paint editor output) into managed storage.
  /// Returns the relative path to store in the database.
  Future<String> savePng(Uint8List bytes, String projectId) async {
    final relative = _newRelativePath(projectId, '.png');
    final target = File(p.join(_rootDir.path, relative));
    await target.parent.create(recursive: true);
    await target.writeAsBytes(bytes, flush: true);
    _logger.i('Saved image to $relative');
    return relative;
  }

  /// Writes the paint editor's sidecar document for [imageRelativePath].
  /// Returns the sidecar's relative path.
  Future<String> saveSidecar(
    String imageRelativePath,
    String contents,
  ) async {
    final relative = sidecarPathFor(imageRelativePath);
    final target = File(p.join(_rootDir.path, relative));
    await target.parent.create(recursive: true);
    await target.writeAsString(contents, flush: true);
    return relative;
  }

  /// Reads the sidecar document for [imageRelativePath], or null when the
  /// image has none (a legacy flattened PNG, or an imported photo).
  Future<String?> readSidecar(String imageRelativePath) async {
    try {
      final file =
          File(p.join(_rootDir.path, sidecarPathFor(imageRelativePath)));
      if (!await file.exists()) {
        return null;
      }
      return await file.readAsString();
    } catch (error) {
      _logger.w('Failed to read sidecar for $imageRelativePath', error: error);
      return null;
    }
  }

  /// Deletes a managed image file and its sidecar, if any. Ignores missing
  /// files and never deletes legacy absolute paths or URLs it does not own.
  Future<void> delete(String storedPath) async {
    if (storedPath.isEmpty ||
        storedPath.startsWith('http://') ||
        storedPath.startsWith('https://') ||
        p.isAbsolute(storedPath)) {
      return;
    }
    for (final relative in [storedPath, sidecarPathFor(storedPath)]) {
      try {
        final file = File(p.join(_rootDir.path, relative));
        if (await file.exists()) {
          await file.delete();
        }
      } catch (error, stackTrace) {
        _logger.w('Failed to delete $relative',
            error: error, stackTrace: stackTrace);
      }
    }
  }

  /// Removes the whole image directory for a project.
  Future<void> deleteProjectImages(String projectId) async {
    try {
      final dir =
          Directory(p.join(_rootDir.path, _imagesDirName, projectId));
      if (await dir.exists()) {
        await dir.delete(recursive: true);
        _logger.i('Deleted image directory for project $projectId');
      }
    } catch (error, stackTrace) {
      _logger.w('Failed to delete images for project $projectId',
          error: error, stackTrace: stackTrace);
    }
  }

  /// Deletes managed image files that no database row references.
  /// [referencedPaths] holds relative paths as stored in the database.
  /// Returns the number of files removed.
  Future<int> sweepOrphans(Set<String> referencedPaths) async {
    final imagesDir = Directory(p.join(_rootDir.path, _imagesDirName));
    if (!await imagesDir.exists()) {
      return 0;
    }

    final normalizedRefs =
        referencedPaths.map((path) => path.replaceAll(r'\', '/')).toSet();

    var removed = 0;
    await for (final entity in imagesDir.list(recursive: true)) {
      if (entity is! File) {
        continue;
      }
      final relative =
          p.relative(entity.path, from: _rootDir.path).replaceAll(r'\', '/');
      // Reference-library images are never referenced by database rows;
      // they are managed by the user via the library UI instead.
      if (relative.contains('/$_libraryDirName/')) {
        continue;
      }
      // A sidecar is owned by its image rather than by a row of its own, so
      // it survives exactly as long as that image is still referenced.
      final ownerImage = imagePathForSidecar(relative);
      if (ownerImage != null) {
        if (!normalizedRefs.contains(ownerImage)) {
          try {
            await entity.delete();
            removed++;
          } catch (error) {
            _logger.w('Failed to sweep orphan $relative', error: error);
          }
        }
        continue;
      }
      if (!normalizedRefs.contains(relative)) {
        try {
          await entity.delete();
          removed++;
        } catch (error) {
          _logger.w('Failed to sweep orphan $relative', error: error);
        }
      }
    }
    if (removed > 0) {
      _logger.i('Swept $removed orphaned image file(s)');
    }
    return removed;
  }

  String _newRelativePath(String projectId, String extension) {
    return p.join(_imagesDirName, projectId, '${_uuid.v4()}$extension');
  }

  @visibleForTesting
  set rootForTesting(Directory dir) => _root = dir;
}
