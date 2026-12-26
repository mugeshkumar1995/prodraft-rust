import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/pdf/pdf_export_service.dart';
import '../data/models/schedule_day.dart';
import '../data/models/schedule_enums.dart';
import '../data/models/schedule_strip.dart';

/// Renders a one-line shooting schedule: per day, a header row followed
/// by a colored row per strip and a day total.
class SchedulePdfExporter {
  static Future<Uint8List> build({
    required String projectName,
    required List<ScheduleDay> days,
    required List<ScheduleStrip> strips,
    required Map<String, int> durationsByStripId,
  }) async {
    final doc = pw.Document();

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.all(36),
        header: (context) =>
            PdfExportService.buildHeader(projectName, 'One-Line Schedule'),
        footer: PdfExportService.buildFooter,
        build: (context) =>
            buildContent(days, strips, durationsByStripId),
      ),
    );

    return doc.save();
  }

  /// Builds the day-by-day strip list content, without wrapping it in its
  /// own [pw.Document]/page -- lets [ProjectPdfExporter] embed this as one
  /// section of a combined whole-project PDF.
  static List<pw.Widget> buildContent(
    List<ScheduleDay> days,
    List<ScheduleStrip> strips,
    Map<String, int> durationsByStripId,
  ) {
    final sortedDays = [...days]..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
    final content = <pw.Widget>[];
    for (final day in sortedDays) {
      final dayStrips = strips.where((s) => s.dayId == day.id).toList()
        ..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
      final total = dayStrips.fold<int>(
        0,
        (sum, strip) => sum + (durationsByStripId[strip.id] ?? 0),
      );

      content.add(_buildDayHeader(day, total));
      content.add(pw.SizedBox(height: 4));
      for (final strip in dayStrips) {
        content.add(_buildStripRow(strip, durationsByStripId[strip.id] ?? 0));
      }
      content.add(pw.SizedBox(height: 14));
    }
    return content;
  }

  static pw.Widget _buildDayHeader(ScheduleDay day, int totalMinutes) {
    final dateLabel =
        day.date != null ? DateFormat.yMMMd().format(day.date!) : 'No date set';
    final hours = totalMinutes ~/ 60;
    final minutes = totalMinutes % 60;

    return pw.Container(
      color: PdfColors.grey300,
      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            'DAY ${day.dayNumber} — $dateLabel'
            '${day.callTime != null ? ' — Call ${day.callTime}' : ''}'
            '${day.location.isNotEmpty ? ' — ${day.location}' : ''}',
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11),
          ),
          pw.Text(
            '${hours}h ${minutes}m',
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11),
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildStripRow(ScheduleStrip strip, int minutes) {
    final color = stripColorFor(strip.intExt, strip.dayNight);
    return pw.Container(
      margin: const pw.EdgeInsets.only(top: 2),
      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: pw.BoxDecoration(
        color: PdfColor.fromInt(color.value),
        border: pw.Border.all(color: PdfColors.grey600, width: 0.5),
      ),
      child: pw.Row(
        children: [
          pw.SizedBox(
            width: 40,
            child: pw.Text('SC ${strip.sceneNumber}',
                style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9)),
          ),
          pw.SizedBox(
            width: 60,
            child: pw.Text('${strip.intExt.label}/${strip.dayNight.label}',
                style: const pw.TextStyle(fontSize: 9)),
          ),
          pw.Expanded(
            child: pw.Text(strip.description, style: const pw.TextStyle(fontSize: 9)),
          ),
          pw.SizedBox(
            width: 40,
            child: pw.Text('${minutes}m',
                style: const pw.TextStyle(fontSize: 9), textAlign: pw.TextAlign.right),
          ),
        ],
      ),
    );
  }
}
