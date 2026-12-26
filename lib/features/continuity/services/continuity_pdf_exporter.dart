import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/pdf/pdf_export_service.dart';
import '../data/models/continuity_entry.dart';
import '../presentation/providers/continuity_provider.dart';

/// Renders the continuity log: one section per tracked item with its
/// last-seen line and full sighting history, for on-set reference.
class ContinuityPdfExporter {
  static Future<Uint8List> build({
    required String projectName,
    required List<ContinuityItemGroup> groups,
  }) async {
    final doc = pw.Document();

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.all(36),
        header: (context) =>
            PdfExportService.buildHeader(projectName, 'Continuity Log'),
        footer: PdfExportService.buildFooter,
        build: (context) => buildContent(groups),
      ),
    );

    return doc.save();
  }

  /// Builds the per-item sections without wrapping them in their own
  /// [pw.Document]/page -- lets a combined whole-project PDF embed this as
  /// one section.
  static List<pw.Widget> buildContent(List<ContinuityItemGroup> groups) {
    return [for (final group in groups) _itemSection(group)];
  }

  static String _whereSeen(ContinuityEntry entry) {
    final parts = <String>[
      if (entry.sceneNumber.isNotEmpty) 'Scene ${entry.sceneNumber}',
      if (entry.dayNumber != null) 'Day ${entry.dayNumber}',
    ];
    return parts.isEmpty ? 'Unplaced' : parts.join(' / ');
  }

  static pw.Widget _itemSection(ContinuityItemGroup group) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Row(
          children: [
            pw.Text(
              group.itemName,
              style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
            ),
            if (group.category.isNotEmpty) ...[
              pw.SizedBox(width: 6),
              pw.Text(
                '(${group.category})',
                style:
                    const pw.TextStyle(fontSize: 9, color: PdfColors.grey600),
              ),
            ],
          ],
        ),
        pw.SizedBox(height: 4),
        for (final entry in group.entries)
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 2),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.SizedBox(
                  width: 90,
                  child: pw.Text(
                    _whereSeen(entry),
                    style: pw.TextStyle(
                        fontSize: 9.5, fontWeight: pw.FontWeight.bold),
                  ),
                ),
                pw.Expanded(
                  child: pw.Text(
                    entry.description.isEmpty ? '—' : entry.description,
                    style: const pw.TextStyle(fontSize: 9.5),
                  ),
                ),
              ],
            ),
          ),
        pw.SizedBox(height: 12),
      ],
    );
  }
}
