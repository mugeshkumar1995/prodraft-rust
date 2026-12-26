import 'package:pdf/widgets.dart' as pw;

import '../../../core/native/engine_images.dart';
import '../../../core/services/image_storage_service.dart';
import '../data/models/shot.dart';

/// Preloads every shot's reference image as a [pw.MemoryImage], keyed by
/// [Shot.referenceImageUrl], so PDF page-building can stay synchronous.
/// Shared by [ShotListPdfExporter] and [ShotGalleryPdfExporter].
///
/// Legacy network-URL references and missing/corrupt files are skipped --
/// callers should fall back to a placeholder when a shot's image isn't in
/// the returned map.
Future<Map<String, pw.MemoryImage>> loadShotThumbnails(
  Iterable<Shot> shots, {
  String? Function(Shot shot)? linkedImagePathFor,
}) async {
  final thumbnails = <String, pw.MemoryImage>{};
  for (final shot in shots) {
    final ownPath = shot.referenceImageUrl;
    final path = (ownPath != null && ownPath.isNotEmpty)
        ? ownPath
        : linkedImagePathFor?.call(shot);
    if (path == null || path.isEmpty || thumbnails.containsKey(path)) {
      continue;
    }
    final resolved = ImageStorageService.instance.isInitialized
        ? ImageStorageService.instance.resolve(path)
        : path;
    if (resolved.startsWith('http')) {
      continue; // legacy network URLs are skipped in exports
    }
    try {
      thumbnails[path] = pw.MemoryImage(
        await pdfImageBytes(resolved, maxEdge: 720),
      );
    } catch (_) {
      // Missing/corrupt image files simply render as a blank cell.
    }
  }
  return thumbnails;
}
