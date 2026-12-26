import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/pdf/pdf_export_service.dart';
import '../data/models/contact.dart';

/// Renders the cast & crew contact sheet: one table per section with
/// phone, email, and emergency contact columns.
class ContactSheetPdfExporter {
  static Future<Uint8List> build({
    required String projectName,
    required List<Contact> cast,
    required List<Contact> crew,
  }) async {
    final doc = pw.Document();

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.all(36),
        header: (context) =>
            PdfExportService.buildHeader(projectName, 'Contact Sheet'),
        footer: PdfExportService.buildFooter,
        build: (context) => buildContent(cast, crew),
      ),
    );

    return doc.save();
  }

  /// Builds the cast/crew tables without wrapping them in their own
  /// [pw.Document]/page -- lets a combined whole-project PDF embed this
  /// as one section.
  static List<pw.Widget> buildContent(
    List<Contact> cast,
    List<Contact> crew,
  ) {
    final content = <pw.Widget>[];

    if (cast.isNotEmpty) {
      content.add(_sectionTitle('Cast'));
      content.add(_buildTable(
        headers: ['Name', 'Character', 'Phone', 'Email', 'Emergency'],
        rows: [
          for (final contact in cast)
            [
              contact.name,
              contact.role,
              contact.phone,
              contact.email,
              _emergencyLabel(contact),
            ],
        ],
      ));
      content.add(pw.SizedBox(height: 16));
    }

    if (crew.isNotEmpty) {
      content.add(_sectionTitle('Crew'));
      content.add(_buildTable(
        headers: ['Position', 'Name', 'Phone', 'Email', 'Emergency'],
        rows: [
          for (final contact in crew)
            [
              contact.role,
              contact.name,
              contact.phone,
              contact.email,
              _emergencyLabel(contact),
            ],
        ],
      ));
    }

    return content;
  }

  static String _emergencyLabel(Contact contact) =>
      [contact.emergencyName, contact.emergencyPhone]
          .where((s) => s.isNotEmpty)
          .join(' ');

  static pw.Widget _sectionTitle(String title) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 6),
      child: pw.Text(
        title,
        style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
      ),
    );
  }

  static pw.Widget _buildTable({
    required List<String> headers,
    required List<List<String>> rows,
  }) {
    return pw.TableHelper.fromTextArray(
      headers: headers,
      data: rows,
      headerStyle: pw.TextStyle(
        fontSize: 9,
        fontWeight: pw.FontWeight.bold,
        color: PdfColors.white,
      ),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.grey800),
      cellStyle: const pw.TextStyle(fontSize: 9),
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 3),
      border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
      oddRowDecoration: const pw.BoxDecoration(color: PdfColors.grey100),
    );
  }
}
