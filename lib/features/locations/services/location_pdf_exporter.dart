import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/pdf/pdf_export_service.dart';
import '../data/models/location.dart';

/// Renders the scouted location list: one block per location with
/// permit status, address, and notes.
class LocationPdfExporter {
  static Future<Uint8List> build({
    required String projectName,
    required List<Location> locations,
  }) async {
    final doc = pw.Document();

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.all(36),
        header: (context) =>
            PdfExportService.buildHeader(projectName, 'Locations'),
        footer: PdfExportService.buildFooter,
        build: (context) => buildContent(locations),
      ),
    );

    return doc.save();
  }

  /// Builds the per-location blocks without wrapping them in their own
  /// [pw.Document]/page -- lets a combined whole-project PDF embed this
  /// as one section.
  static List<pw.Widget> buildContent(List<Location> locations) {
    final content = <pw.Widget>[];
    for (final location in locations) {
      content.add(
        pw.Container(
          margin: const pw.EdgeInsets.only(bottom: 10),
          padding: const pw.EdgeInsets.all(10),
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: PdfColors.grey400, width: 0.5),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    location.name,
                    style: pw.TextStyle(
                        fontSize: 12, fontWeight: pw.FontWeight.bold),
                  ),
                  pw.Text(
                    _permitLabel(location.permitStatus),
                    style: const pw.TextStyle(
                        fontSize: 9, color: PdfColors.grey700),
                  ),
                ],
              ),
              if (location.address.isNotEmpty) ...[
                pw.SizedBox(height: 3),
                pw.Text(location.address,
                    style: const pw.TextStyle(fontSize: 10)),
              ],
              if (location.notes.isNotEmpty) ...[
                pw.SizedBox(height: 3),
                pw.Text(
                  location.notes,
                  style: const pw.TextStyle(
                      fontSize: 9, color: PdfColors.grey700),
                ),
              ],
            ],
          ),
        ),
      );
    }
    return content;
  }

  static String _permitLabel(PermitStatus status) => switch (status) {
        PermitStatus.none => 'NO PERMIT NEEDED',
        PermitStatus.pending => 'PERMIT PENDING',
        PermitStatus.approved => 'PERMIT APPROVED',
      };
}
