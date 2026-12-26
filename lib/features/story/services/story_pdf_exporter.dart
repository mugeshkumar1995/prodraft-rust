import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/pdf/pdf_export_service.dart';

/// Renders the project's story page as plain flowing text, so the ideas and
/// research can travel on paper with the script.
class StoryPdfExporter {
  static Future<Uint8List> build({
    required String projectName,
    required String body,
  }) async {
    final doc = pw.Document();

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.all(36),
        header: (context) => PdfExportService.buildHeader(projectName, 'Story'),
        footer: PdfExportService.buildFooter,
        build: (context) => buildContent(body),
      ),
    );

    return doc.save();
  }

  /// Builds the story text without wrapping it in its own
  /// [pw.Document]/page -- lets a combined whole-project PDF embed this as
  /// one section.
  ///
  /// Split on blank lines so paragraphs can break across pages instead of
  /// one giant unbreakable block.
  static List<pw.Widget> buildContent(String body) {
    final paragraphs = body
        .split(RegExp(r'\n\s*\n'))
        .map((paragraph) => paragraph.trim())
        .where((paragraph) => paragraph.isNotEmpty)
        .toList();

    return [
      for (final paragraph in paragraphs)
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 8),
          child: pw.Text(
            paragraph,
            style: const pw.TextStyle(fontSize: 10, lineSpacing: 2.2),
          ),
        ),
    ];
  }
}
