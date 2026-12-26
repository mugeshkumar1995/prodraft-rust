import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/native/engine_images.dart';
import '../../../core/pdf/pdf_export_service.dart';
import '../../../core/services/image_storage_service.dart';
import '../data/models/storyboard_panel.dart';

/// Exports storyboard panels as landscape sheets, three panels per row,
/// two rows per page, with scene headers and captions.
class StoryboardPdfExporter {
  static const _panelsPerRow = 3;

  static Future<Uint8List> build({
    required String projectName,
    required Map<String, List<StoryboardPanel>> panelsByScene,
  }) async {
    final doc = pw.Document();
    final images = await loadImages(panelsByScene);

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.letter.landscape,
        margin: const pw.EdgeInsets.all(36),
        header: (context) =>
            PdfExportService.buildHeader(projectName, 'Storyboard'),
        footer: PdfExportService.buildFooter,
        build: (context) => buildContent(panelsByScene, images),
      ),
    );

    return doc.save();
  }

  /// Preloads every panel's image as a [pw.MemoryImage], keyed by
  /// [StoryboardPanel.imagePath].
  static Future<Map<String, pw.MemoryImage>> loadImages(
    Map<String, List<StoryboardPanel>> panelsByScene,
  ) async {
    final images = <String, pw.MemoryImage>{};
    for (final panels in panelsByScene.values) {
      for (final panel in panels) {
        final path = panel.imagePath;
        if (path == null || path.isEmpty || images.containsKey(path)) {
          continue;
        }
        final resolved = ImageStorageService.instance.isInitialized
            ? ImageStorageService.instance.resolve(path)
            : path;
        if (resolved.startsWith('http')) {
          continue;
        }
        try {
          images[path] = pw.MemoryImage(
            await pdfImageBytes(resolved, maxEdge: 1024),
          );
        } catch (_) {
          // Missing files render as empty frames.
        }
      }
    }
    return images;
  }

  /// Builds the scene-by-scene panel grid content, without wrapping it in
  /// its own [pw.Document]/page -- lets [ProjectPdfExporter] embed this as
  /// one section of a combined whole-project PDF.
  static List<pw.Widget> buildContent(
    Map<String, List<StoryboardPanel>> panelsByScene,
    Map<String, pw.MemoryImage> images,
  ) {
    final content = <pw.Widget>[];
    panelsByScene.forEach((sceneNumber, panels) {
      content.add(pw.SizedBox(height: 10));
      content.add(
        pw.Text(
          'SCENE $sceneNumber',
          style: pw.TextStyle(
            fontSize: 12,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
      );
      content.add(pw.SizedBox(height: 6));

      for (var i = 0; i < panels.length; i += _panelsPerRow) {
        final rowPanels = panels.sublist(
          i,
          (i + _panelsPerRow).clamp(0, panels.length),
        );
        content.add(
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              for (var j = 0; j < _panelsPerRow; j++) ...[
                if (j > 0) pw.SizedBox(width: 12),
                pw.Expanded(
                  child: j < rowPanels.length
                      ? _buildPanelCell(
                          rowPanels[j],
                          i + j + 1,
                          images,
                        )
                      : pw.SizedBox(),
                ),
              ],
            ],
          ),
        );
        content.add(pw.SizedBox(height: 12));
      }
    });
    return content;
  }

  static pw.Widget _buildPanelCell(
    StoryboardPanel panel,
    int panelNumber,
    Map<String, pw.MemoryImage> images,
  ) {
    final image =
        panel.imagePath != null ? images[panel.imagePath] : null;

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Container(
          height: 110,
          width: double.infinity,
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: PdfColors.grey600, width: 0.75),
          ),
          child: image != null
              ? pw.Image(image, fit: pw.BoxFit.contain)
              : pw.Center(
                  child: pw.Text(
                    'No image',
                    style: const pw.TextStyle(
                      fontSize: 8,
                      color: PdfColors.grey500,
                    ),
                  ),
                ),
        ),
        pw.SizedBox(height: 3),
        pw.Text(
          'Panel $panelNumber',
          style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold),
        ),
        if (panel.description.isNotEmpty)
          pw.Text(
            panel.description,
            style: const pw.TextStyle(fontSize: 8),
            maxLines: 3,
          ),
        if (panel.cameraDirection.isNotEmpty)
          pw.Text(
            'Camera: ${panel.cameraDirection}',
            style: pw.TextStyle(
              fontSize: 7,
              fontStyle: pw.FontStyle.italic,
              color: PdfColors.grey700,
            ),
            maxLines: 2,
          ),
        if (panel.voiceover.isNotEmpty)
          pw.Text(
            'VO: ${panel.voiceover}',
            style: pw.TextStyle(fontSize: 7, color: PdfColors.grey700),
            maxLines: 2,
          ),
      ],
    );
  }
}
