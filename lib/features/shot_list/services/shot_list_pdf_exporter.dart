import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/pdf/pdf_export_service.dart';
import '../data/models/option_value.dart';
import '../data/models/shot.dart';
import 'shot_list_data_exporter.dart';
import 'shot_pdf_thumbnails.dart';

/// The columns shown by default when the user hasn't customized the PDF
/// table export.
const List<ShotExportColumn> kDefaultShotPdfColumns = [
  ShotExportColumn.shot,
  ShotExportColumn.shotType,
  ShotExportColumn.cameraAngle,
  ShotExportColumn.movement,
  ShotExportColumn.description,
  ShotExportColumn.location,
  ShotExportColumn.duration,
  ShotExportColumn.status,
];

/// Builds a landscape shot-list PDF grouped by scene.
class ShotListPdfExporter {
  /// [shotsByScene] must already be grouped and ordered
  /// (use shotsBySceneProvider's output). [options] resolves each shot's
  /// Shot Size/Shot Type/Movement/Status keys to display labels. [columns]
  /// controls which fields appear (and in what order); defaults to
  /// [kDefaultShotPdfColumns]. [linkedImagePathFor] lets callers fall back to
  /// a linked storyboard panel's image when the shot has no reference image
  /// of its own -- the same fallback used by the Gallery PDF export -- so the
  /// IMAGE column isn't blank for shots whose only image lives on a panel.
  static Future<Uint8List> build({
    required String projectName,
    required Map<String, List<Shot>> shotsByScene,
    required ShotOptionLookups options,
    List<ShotExportColumn> columns = kDefaultShotPdfColumns,
    bool includeImage = true,
    String? Function(Shot shot)? linkedImagePathFor,
  }) async {
    final doc = pw.Document();

    // Preload reference images so page building stays synchronous.
    final thumbnails = await loadShotThumbnails(
      shotsByScene.values.expand((s) => s),
      linkedImagePathFor: linkedImagePathFor,
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.letter.landscape,
        margin: const pw.EdgeInsets.all(36),
        header: (context) =>
            PdfExportService.buildHeader(projectName, 'Shot List'),
        footer: PdfExportService.buildFooter,
        build: (context) => buildContent(shotsByScene, thumbnails, options,
            columns, includeImage, linkedImagePathFor),
      ),
    );

    return doc.save();
  }

  /// Builds the scene-by-scene table content, without wrapping it in its
  /// own [pw.Document]/page -- lets [ProjectPdfExporter] embed this as one
  /// section of a combined whole-project PDF.
  static List<pw.Widget> buildContent(
    Map<String, List<Shot>> shotsByScene,
    Map<String, pw.MemoryImage> thumbnails,
    ShotOptionLookups options,
    List<ShotExportColumn> columns,
    bool includeImage,
    String? Function(Shot shot)? linkedImagePathFor,
  ) {
    final content = <pw.Widget>[];
    shotsByScene.forEach((sceneNumber, shots) {
      content.add(pw.SizedBox(height: 12));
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
      content.add(_buildSceneTable(
          shots, thumbnails, options, columns, includeImage, linkedImagePathFor));
    });
    return content;
  }

  static pw.Widget _buildSceneTable(
    List<Shot> shots,
    Map<String, pw.MemoryImage> thumbnails,
    ShotOptionLookups options,
    List<ShotExportColumn> columns,
    bool includeImage,
    String? Function(Shot shot)? linkedImagePathFor,
  ) {
    final headerStyle = pw.TextStyle(
      fontSize: 8,
      fontWeight: pw.FontWeight.bold,
      color: PdfColors.grey700,
    );
    const cellStyle = pw.TextStyle(fontSize: 8);

    pw.Widget headerCell(String text) => pw.Padding(
          padding: const pw.EdgeInsets.all(4),
          child: pw.Text(text, style: headerStyle),
        );
    pw.Widget cell(String text) => pw.Padding(
          padding: const pw.EdgeInsets.all(4),
          child: pw.Text(text, style: cellStyle),
        );

    final columnWidths = <int, pw.TableColumnWidth>{};
    var index = 0;
    if (includeImage) {
      columnWidths[index++] = const pw.FixedColumnWidth(64);
    }
    for (final column in columns) {
      columnWidths[index++] = column == ShotExportColumn.description
          ? const pw.FlexColumnWidth(3)
          : const pw.FlexColumnWidth(1);
    }

    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
      columnWidths: columnWidths,
      children: [
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: PdfColors.grey200),
          children: [
            if (includeImage) headerCell('IMAGE'),
            for (final column in columns)
              headerCell(column.label.toUpperCase()),
          ],
        ),
        ...shots.map((shot) {
          final image = includeImage
              ? _resolveImage(shot, thumbnails, linkedImagePathFor)
              : null;
          return pw.TableRow(
            verticalAlignment: pw.TableCellVerticalAlignment.middle,
            children: [
              if (includeImage)
                pw.Padding(
                  padding: const pw.EdgeInsets.all(2),
                  child: image != null
                      ? pw.Image(image, height: 34, fit: pw.BoxFit.cover)
                      : pw.SizedBox(height: 34),
                ),
              for (final column in columns)
                cell(_formatValue(column, column.valueFor(shot, options))),
            ],
          );
        }),
      ],
    );
  }

  static pw.MemoryImage? _resolveImage(
    Shot shot,
    Map<String, pw.MemoryImage> thumbnails,
    String? Function(Shot shot)? linkedImagePathFor,
  ) {
    final ownPath = shot.referenceImageUrl;
    final path = (ownPath != null && ownPath.isNotEmpty)
        ? ownPath
        : linkedImagePathFor?.call(shot);
    return path == null ? null : thumbnails[path];
  }

  static String _formatValue(ShotExportColumn column, dynamic value) {
    if (column == ShotExportColumn.duration) return '${value}s';
    return value.toString();
  }
}
