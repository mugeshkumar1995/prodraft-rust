import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../shared/utils/export_filename.dart';

/// Loaded Courier Prime font set shared by all PDF exporters.
class PdfFonts {
  final pw.Font courier;
  final pw.Font courierBold;
  final pw.Font courierItalic;
  final pw.Font courierBoldItalic;

  const PdfFonts({
    required this.courier,
    required this.courierBold,
    required this.courierItalic,
    required this.courierBoldItalic,
  });
}

/// Shared infrastructure for all PDF exporters: font loading, common
/// header/footer styling, and writing finished documents to the exports
/// directory.
class PdfExportService {
  static final PdfExportService instance = PdfExportService();

  PdfFonts? _fonts;

  /// Loads (and caches) the bundled Courier Prime fonts.
  Future<PdfFonts> loadFonts() async {
    if (_fonts != null) {
      return _fonts!;
    }
    final regular =
        await rootBundle.load('assets/fonts/CourierPrime-Regular.ttf');
    final bold = await rootBundle.load('assets/fonts/CourierPrime-Bold.ttf');
    final italic =
        await rootBundle.load('assets/fonts/CourierPrime-Italic.ttf');
    final boldItalic =
        await rootBundle.load('assets/fonts/CourierPrime-BoldItalic.ttf');
    _fonts = PdfFonts(
      courier: pw.Font.ttf(regular),
      courierBold: pw.Font.ttf(bold),
      courierItalic: pw.Font.ttf(italic),
      courierBoldItalic: pw.Font.ttf(boldItalic),
    );
    return _fonts!;
  }

  /// Standard page header used by table-style exports (shot list,
  /// storyboard, schedule).
  static pw.Widget buildHeader(String projectName, String documentTitle) {
    return pw.Container(
      padding: const pw.EdgeInsets.only(bottom: 8),
      decoration: const pw.BoxDecoration(
        border: pw.Border(
          bottom: pw.BorderSide(color: PdfColors.grey600, width: 0.5),
        ),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            projectName,
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
          ),
          pw.Text(
            documentTitle,
            style: const pw.TextStyle(fontSize: 12, color: PdfColors.grey700),
          ),
        ],
      ),
    );
  }

  /// Standard page footer: export date and page numbering.
  static pw.Widget buildFooter(pw.Context context) {
    final date = DateFormat.yMMMd().format(DateTime.now());
    return pw.Container(
      padding: const pw.EdgeInsets.only(top: 8),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            'Exported $date',
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600),
          ),
          pw.Text(
            'Page ${context.pageNumber} of ${context.pagesCount}',
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600),
          ),
        ],
      ),
    );
  }

  /// Writes finished PDF bytes to `<appDocs>/ProDraft/exports/<filename>`.
  /// Returns the written file.
  Future<File> writeToExports(Uint8List bytes, String filename) async {
    final docDir = await getApplicationDocumentsDirectory();
    final exportsDir = Directory(p.join(docDir.path, 'ProDraft', 'exports'));
    if (!await exportsDir.exists()) {
      await exportsDir.create(recursive: true);
    }
    final file = File(p.join(exportsDir.path, filename));
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  /// Produces a filesystem-safe filename from a project name and suffix,
  /// e.g. ("My Film", "shot-list") -> "my-film-shot-list.pdf".
  static String safeFilename(String projectName, String suffix) =>
      exportFilename(projectName, suffix, 'pdf');
}
