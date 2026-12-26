import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/pdf/pdf_export_service.dart';
import '../data/models/screenplay_element.dart';

/// Renders the in-app screenplay in industry format: Courier 12pt on US
/// Letter with a 1.5" left / 1" right margin and the standard per-element
/// indents (character 2.2", dialogue 1"-4.5", parenthetical 1.6", right-
/// aligned transitions), preceded by a centered title page.
class ScreenplayPdfExporter {
  /// Standard screenplay content column is 6" wide; indents below are in
  /// points (72pt = 1") measured from the content's left edge.
  static const _characterIndent = 158.0; // 2.2"
  static const _parentheticalIndent = 115.0; // 1.6"
  static const _parentheticalRightInset = 144.0; // column ends at 5.5"
  static const _dialogueIndent = 72.0; // 1.0"
  static const _dialogueRightInset = 108.0; // column ends at 6.0"

  static Future<Uint8List> build({
    required String title,
    required List<ScreenplayElement> elements,
    String author = '',
    int? copyrightYear,
  }) async {
    final fonts = await PdfExportService.instance.loadFonts();
    final base = pw.TextStyle(font: fonts.courier, fontSize: 12);
    final bold = pw.TextStyle(font: fonts.courierBold, fontSize: 12);

    final doc = pw.Document();

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.all(72),
        build: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            pw.Spacer(flex: 3),
            pw.Text(
              title.toUpperCase(),
              style: bold.copyWith(fontSize: 14, decoration: pw.TextDecoration.underline),
              textAlign: pw.TextAlign.center,
            ),
            pw.SizedBox(height: 36),
            pw.Text('Written by', style: base, textAlign: pw.TextAlign.center),
            pw.SizedBox(height: 6),
            pw.Text(
              author.isEmpty ? "Author's Name" : author,
              style: base,
              textAlign: pw.TextAlign.center,
            ),
            pw.Spacer(flex: 4),
            if (copyrightYear != null)
              pw.Align(
                alignment: pw.Alignment.centerLeft,
                child: pw.Text('Copyright (c) $copyrightYear', style: base),
              ),
          ],
        ),
      ),
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.fromLTRB(108, 72, 72, 72),
        header: (context) => pw.Align(
          alignment: pw.Alignment.topRight,
          // The title page is document page 1 but stays unnumbered.
          child: pw.Text('${context.pageNumber - 1}.', style: base),
        ),
        build: (context) => _buildElements(elements, base, bold),
      ),
    );

    return doc.save();
  }

  static List<pw.Widget> _buildElements(
    List<ScreenplayElement> elements,
    pw.TextStyle base,
    pw.TextStyle bold,
  ) {
    final widgets = <pw.Widget>[];
    var sceneNumber = 0;
    var first = true;

    for (final element in elements) {
      var text = element.content.trim();
      if (text.isEmpty) {
        continue;
      }
      if (element.type.isUpperCase) {
        text = text.toUpperCase();
      }

      switch (element.type) {
        case ScreenplayElementType.sceneHeading:
          sceneNumber++;
          widgets.add(pw.Paragraph(
            text: '$sceneNumber.  $text',
            style: bold,
            textAlign: pw.TextAlign.left,
            margin: pw.EdgeInsets.only(top: first ? 0 : 12, bottom: 12),
          ));
          break;
        case ScreenplayElementType.action:
          widgets.add(pw.Paragraph(
            text: text,
            style: base,
            textAlign: pw.TextAlign.left,
            margin: const pw.EdgeInsets.only(bottom: 12),
          ));
          break;
        case ScreenplayElementType.character:
          widgets.add(pw.Paragraph(
            text: text,
            style: base,
            textAlign: pw.TextAlign.left,
            margin: const pw.EdgeInsets.only(left: _characterIndent),
          ));
          break;
        case ScreenplayElementType.parenthetical:
          widgets.add(pw.Paragraph(
            text: text,
            style: base,
            textAlign: pw.TextAlign.left,
            margin: const pw.EdgeInsets.only(
              left: _parentheticalIndent,
              right: _parentheticalRightInset,
            ),
          ));
          break;
        case ScreenplayElementType.dialogue:
          widgets.add(pw.Paragraph(
            text: text,
            style: base,
            textAlign: pw.TextAlign.left,
            margin: const pw.EdgeInsets.only(
              left: _dialogueIndent,
              right: _dialogueRightInset,
              bottom: 12,
            ),
          ));
          break;
        case ScreenplayElementType.transition:
          widgets.add(pw.Paragraph(
            text: text,
            style: base,
            textAlign: pw.TextAlign.right,
            margin: const pw.EdgeInsets.only(bottom: 12),
          ));
          break;
      }
      first = false;
    }
    return widgets;
  }
}
