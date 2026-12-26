import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/pdf/pdf_export_service.dart';
import '../data/models/call_sheet.dart';
import '../data/models/call_sheet_cast_member.dart';
import '../data/models/call_sheet_crew_member.dart';
import '../data/models/call_sheet_scene.dart';

/// Renders a single day's call sheet: production/meal/weather info, the
/// scene schedule, cast call times, production notes, and crew contacts —
/// mirroring the layout of a standard printed call sheet.
class CallSheetPdfExporter {
  static Future<Uint8List> build({
    required String projectName,
    required CallSheet sheet,
    required List<CallSheetScene> scenes,
    required List<CallSheetCastMember> cast,
    required List<CallSheetCrewMember> crew,
  }) async {
    final doc = pw.Document();

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.all(36),
        header: (context) => PdfExportService.buildHeader(
          projectName,
          'Call Sheet — Day ${sheet.dayNumber}',
        ),
        footer: PdfExportService.buildFooter,
        build: (context) => buildContent(sheet, scenes, cast, crew),
      ),
    );

    return doc.save();
  }

  /// Builds the call sheet content without wrapping it in its own
  /// [pw.Document]/page, so it can be embedded in a combined project PDF.
  static List<pw.Widget> buildContent(
    CallSheet sheet,
    List<CallSheetScene> scenes,
    List<CallSheetCastMember> cast,
    List<CallSheetCrewMember> crew,
  ) {
    return [
      _buildInfoHeader(sheet),
      pw.SizedBox(height: 16),
      if (scenes.isNotEmpty) ...[
        _buildSectionTitle('Scenes'),
        _buildScenesTable(scenes),
        pw.SizedBox(height: 14),
      ],
      if (cast.isNotEmpty) ...[
        _buildSectionTitle('Cast'),
        _buildCastTable(cast),
        pw.SizedBox(height: 14),
      ],
      if (sheet.notes.isNotEmpty) ...[
        _buildSectionTitle('Production Notes'),
        pw.Container(
          padding: const pw.EdgeInsets.all(6),
          decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey600, width: 0.5)),
          child: pw.Text(sheet.notes, style: const pw.TextStyle(fontSize: 9)),
        ),
        pw.SizedBox(height: 14),
      ],
      if (crew.isNotEmpty) ...[
        _buildSectionTitle('Crew'),
        _buildCrewTable(crew),
      ],
    ];
  }

  static pw.Widget _buildSectionTitle(String title) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 4),
      child: pw.Text(title, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
    );
  }

  static pw.Widget _buildInfoHeader(CallSheet sheet) {
    final dateLabel = sheet.date != null ? DateFormat.yMMMd().format(sheet.date!) : 'No date set';

    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(
          flex: 2,
          child: _infoBox('Location', [
            dateLabel,
            sheet.location.isEmpty ? 'No location set' : sheet.location,
            if (sheet.locationNotes.isNotEmpty) sheet.locationNotes,
          ]),
        ),
        pw.SizedBox(width: 10),
        pw.Expanded(
          flex: 2,
          child: _infoBox('Meals & Weather', [
            if (sheet.breakfast.isNotEmpty) 'Breakfast: ${sheet.breakfast}',
            if (sheet.lunch.isNotEmpty) 'Lunch: ${sheet.lunch}',
            if (sheet.sunrise.isNotEmpty) 'Sunrise: ${sheet.sunrise}',
            if (sheet.sunset.isNotEmpty) 'Sunset: ${sheet.sunset}',
            if (sheet.weather.isNotEmpty) 'Weather: ${sheet.weather}',
            if (sheet.nearestHospital.isNotEmpty) 'Hospital: ${sheet.nearestHospital}',
          ]),
        ),
        pw.SizedBox(width: 10),
        pw.Expanded(
          child: pw.Container(
            height: 70,
            decoration: pw.BoxDecoration(
              shape: pw.BoxShape.circle,
              border: pw.Border.all(color: PdfColors.black, width: 1.5),
            ),
            alignment: pw.Alignment.center,
            child: pw.Column(
              mainAxisAlignment: pw.MainAxisAlignment.center,
              children: [
                pw.Text('CALL', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9)),
                pw.Text(
                  sheet.generalCallTime?.isNotEmpty == true ? sheet.generalCallTime! : '--:--',
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  static pw.Widget _infoBox(String title, List<String> lines) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(6),
      decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey600, width: 0.5)),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(title, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9)),
          pw.SizedBox(height: 4),
          for (final line in lines)
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 2),
              child: pw.Text(line, style: const pw.TextStyle(fontSize: 8)),
            ),
        ],
      ),
    );
  }

  static pw.Widget _buildScenesTable(List<CallSheetScene> scenes) {
    return pw.TableHelper.fromTextArray(
      headers: const ['Scene', 'Set and Description', 'Character #', 'D/N', 'Pages', 'Location/Notes'],
      data: [
        for (final s in scenes)
          [s.sceneNumber, s.setDescription, s.characters, s.dayNight, s.pages, s.locationNotes],
      ],
      headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9),
      cellStyle: const pw.TextStyle(fontSize: 8.5),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
      cellHeight: 20,
      border: pw.TableBorder.all(color: PdfColors.grey600, width: 0.5),
      columnWidths: const {
        0: pw.FlexColumnWidth(1),
        1: pw.FlexColumnWidth(3),
        2: pw.FlexColumnWidth(2),
        3: pw.FlexColumnWidth(1),
        4: pw.FlexColumnWidth(1),
        5: pw.FlexColumnWidth(2),
      },
    );
  }

  static pw.Widget _buildCastTable(List<CallSheetCastMember> cast) {
    return pw.TableHelper.fromTextArray(
      headers: const ['Cast', 'Character', 'Call Time', 'Special Instructions'],
      data: [
        for (final c in cast) [c.castName, c.character, c.callTime, c.specialInstructions],
      ],
      headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9),
      cellStyle: const pw.TextStyle(fontSize: 8.5),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
      cellHeight: 20,
      border: pw.TableBorder.all(color: PdfColors.grey600, width: 0.5),
      columnWidths: const {
        0: pw.FlexColumnWidth(2),
        1: pw.FlexColumnWidth(2),
        2: pw.FlexColumnWidth(1),
        3: pw.FlexColumnWidth(3),
      },
    );
  }

  static pw.Widget _buildCrewTable(List<CallSheetCrewMember> crew) {
    return pw.TableHelper.fromTextArray(
      headers: const ['Position', 'Name', 'Phone', 'Email', 'Call Time'],
      data: [
        for (final c in crew) [c.position, c.name, c.phone, c.email, c.callTime],
      ],
      headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9),
      cellStyle: const pw.TextStyle(fontSize: 8.5),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
      cellHeight: 20,
      border: pw.TableBorder.all(color: PdfColors.grey600, width: 0.5),
      columnWidths: const {
        0: pw.FlexColumnWidth(2),
        1: pw.FlexColumnWidth(2),
        2: pw.FlexColumnWidth(2),
        3: pw.FlexColumnWidth(3),
        4: pw.FlexColumnWidth(1),
      },
    );
  }
}
