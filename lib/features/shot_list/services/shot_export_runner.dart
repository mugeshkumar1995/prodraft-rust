import 'dart:isolate';
import 'dart:typed_data';

import '../../../core/services/image_storage_service.dart';
import '../data/models/option_value.dart';
import '../data/models/shot.dart';
import 'shot_gallery_pdf_exporter.dart';
import 'shot_list_data_exporter.dart';
import 'shot_list_pdf_exporter.dart';

/// Which artifact an export produces.
enum ShotExportFormat { tablePdf, galleryPdf, excel, csv, json }

/// A shot list export, described entirely with values that can cross an
/// isolate boundary.
///
/// Build one with [ShotExportRequest.prepare] on the UI isolate: the two
/// things a worker cannot be handed are resolved there, and neither fails
/// loudly if it isn't.
///
///  * The caller's `linkedImagePathFor` closure. Closures can't be sent, so
///    it is flattened into [linkedImageByShotId] and rebuilt inside the
///    worker.
///  * [ImageStorageService.instance], which stores image paths relative to
///    the app data root. Its singleton starts uninitialized in a fresh
///    isolate and `init()` needs platform channels, so paths are resolved to
///    absolute up front. `loadShotThumbnails` passes an already-absolute
///    path through untouched, so pre-resolving is transparent to it.
class ShotExportRequest {
  const ShotExportRequest({
    required this.format,
    required this.projectName,
    required this.shotsByScene,
    required this.options,
    required this.columns,
    required this.includeImage,
    required this.linkedImageByShotId,
  });

  final ShotExportFormat format;
  final String projectName;

  /// Grouped and ordered, as `shotsBySceneProvider` produces. Each shot's
  /// `referenceImageUrl` is an absolute path (or null).
  final Map<String, List<Shot>> shotsByScene;

  final ShotOptionLookups options;
  final List<ShotExportColumn> columns;
  final bool includeImage;

  /// Absolute path of the storyboard panel linked to a shot, by shot id --
  /// the fallback used when a shot has no reference image of its own.
  final Map<String, String> linkedImageByShotId;

  /// Resolves [shotsByScene] and [linkedImagePathFor] into a sendable
  /// request. Must be called on the isolate that owns [ImageStorageService].
  static ShotExportRequest prepare({
    required ShotExportFormat format,
    required String projectName,
    required Map<String, List<Shot>> shotsByScene,
    required ShotOptionLookups options,
    List<ShotExportColumn> columns = kDefaultShotPdfColumns,
    bool includeImage = true,
    String? Function(Shot shot)? linkedImagePathFor,
  }) {
    final storage = ImageStorageService.instance;
    String? absolute(String? stored) {
      if (stored == null || stored.isEmpty) return null;
      return storage.isInitialized ? storage.resolve(stored) : stored;
    }

    final linked = <String, String>{};
    final resolved = <String, List<Shot>>{};

    for (final entry in shotsByScene.entries) {
      resolved[entry.key] = [
        for (final shot in entry.value)
          shot.copyWith(referenceImageUrl: absolute(shot.referenceImageUrl)),
      ];
      for (final shot in entry.value) {
        final linkedPath = absolute(linkedImagePathFor?.call(shot));
        if (linkedPath != null) {
          linked[shot.id] = linkedPath;
        }
      }
    }

    return ShotExportRequest(
      format: format,
      projectName: projectName,
      shotsByScene: resolved,
      options: options,
      columns: columns,
      includeImage: includeImage,
      linkedImageByShotId: linked,
    );
  }

  /// Total shots across every group.
  int get shotCount =>
      shotsByScene.values.fold(0, (sum, shots) => sum + shots.length);
}

/// Builds [request] on a background isolate, so a big export can't freeze
/// the UI.
///
/// A 2,000-shot list takes well over a second to lay out as a PDF (and about
/// as long as an Excel workbook) -- entirely on the UI isolate before this,
/// which meant a frozen window for the whole build. The worker costs a few
/// tens of milliseconds to spawn, far below anything visible, so every
/// export takes this path rather than only the ones predicted to be slow.
Future<Uint8List> buildShotExport(ShotExportRequest request) =>
    Isolate.run(() => buildShotExportHere(request));

/// The build itself, on whatever isolate calls it. Exposed for tests, which
/// need to assert on the bytes without a worker in the way.
Future<Uint8List> buildShotExportHere(ShotExportRequest request) async {
  // Rebuilt here rather than sent: a closure can't cross to a worker.
  String? linkedImageFor(Shot shot) => request.linkedImageByShotId[shot.id];

  switch (request.format) {
    case ShotExportFormat.tablePdf:
      return ShotListPdfExporter.build(
        projectName: request.projectName,
        shotsByScene: request.shotsByScene,
        options: request.options,
        columns: request.columns,
        includeImage: request.includeImage,
        linkedImagePathFor: linkedImageFor,
      );
    case ShotExportFormat.galleryPdf:
      return ShotGalleryPdfExporter.build(
        projectName: request.projectName,
        shotsByScene: request.shotsByScene,
        shotSizeOptions: request.options.shotSize,
        linkedImagePathFor: linkedImageFor,
      );
    case ShotExportFormat.excel:
      return ShotListDataExporter.buildExcel(
        shotsByScene: request.shotsByScene,
        options: request.options,
        columns: request.columns,
      );
    case ShotExportFormat.csv:
      return ShotListDataExporter.buildCsv(
        shotsByScene: request.shotsByScene,
        options: request.options,
        columns: request.columns,
      );
    case ShotExportFormat.json:
      return ShotListDataExporter.buildJson(
        projectName: request.projectName,
        shotsByScene: request.shotsByScene,
        options: request.options,
      );
  }
}
