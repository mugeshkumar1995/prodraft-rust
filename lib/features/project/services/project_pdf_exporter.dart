import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/pdf/pdf_export_service.dart';
import '../../budget/data/models/budget_category.dart';
import '../../budget/data/models/budget_line_item.dart';
import '../../budget/services/budget_pdf_exporter.dart';
import '../../schedule/data/models/schedule_day.dart';
import '../../schedule/data/models/schedule_strip.dart';
import '../../schedule/services/schedule_pdf_exporter.dart';
import '../../shot_list/data/models/option_value.dart';
import '../../shot_list/data/models/shot.dart';
import '../../shot_list/services/shot_list_pdf_exporter.dart';
import '../../shot_list/services/shot_pdf_thumbnails.dart';
import '../../storyboard/data/models/storyboard_panel.dart';
import '../../storyboard/services/storyboard_pdf_exporter.dart';
import '../data/models/project.dart';

/// Builds a single combined PDF for a whole project: a cover page of
/// production stats, followed by the Shot List, Storyboard, and Schedule
/// sections (each only included when it has content). Reuses the section
/// exporters' [ShotListPdfExporter.buildContent]/etc so the whole-project
/// PDF stays in sync with each feature's standalone export.
class ProjectPdfExporter {
  static Future<Uint8List> build({
    required Project project,
    required Map<String, List<Shot>> shotsByScene,
    required ShotOptionLookups shotOptions,
    required int totalDurationSeconds,
    required List<String> locations,
    required List<int> shootDays,
    required Map<String, int> statusCounts,
    required Map<String, List<StoryboardPanel>> panelsByScene,
    required List<ScheduleDay> scheduleDays,
    required List<ScheduleStrip> scheduleStrips,
    required Map<String, int> durationsByStripId,
    List<BudgetCategory> budgetCategories = const [],
    List<BudgetLineItem> budgetLineItems = const [],
    String? Function(Shot shot)? linkedImagePathFor,
  }) async {
    final doc = pw.Document();
    final totalShots =
        shotsByScene.values.fold<int>(0, (sum, shots) => sum + shots.length);

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.all(36),
        build: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: _buildCoverPage(
            project: project,
            totalShots: totalShots,
            totalDurationSeconds: totalDurationSeconds,
            locations: locations,
            shootDays: shootDays,
            statusCounts: statusCounts,
          ),
        ),
      ),
    );

    if (shotsByScene.isNotEmpty) {
      final thumbnails = await loadShotThumbnails(
        shotsByScene.values.expand((s) => s),
        linkedImagePathFor: linkedImagePathFor,
      );
      doc.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.letter.landscape,
          margin: const pw.EdgeInsets.all(36),
          header: (context) =>
              PdfExportService.buildHeader(project.name, 'Shot List'),
          footer: PdfExportService.buildFooter,
          build: (context) => ShotListPdfExporter.buildContent(
            shotsByScene,
            thumbnails,
            shotOptions,
            kDefaultShotPdfColumns,
            true,
            linkedImagePathFor,
          ),
        ),
      );
    }

    if (panelsByScene.isNotEmpty) {
      final images = await StoryboardPdfExporter.loadImages(panelsByScene);
      doc.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.letter.landscape,
          margin: const pw.EdgeInsets.all(36),
          header: (context) =>
              PdfExportService.buildHeader(project.name, 'Storyboard'),
          footer: PdfExportService.buildFooter,
          build: (context) =>
              StoryboardPdfExporter.buildContent(panelsByScene, images),
        ),
      );
    }

    if (scheduleDays.isNotEmpty) {
      doc.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.letter,
          margin: const pw.EdgeInsets.all(36),
          header: (context) => PdfExportService.buildHeader(
              project.name, 'One-Line Schedule'),
          footer: PdfExportService.buildFooter,
          build: (context) => SchedulePdfExporter.buildContent(
              scheduleDays, scheduleStrips, durationsByStripId),
        ),
      );
    }

    if (budgetCategories.isNotEmpty) {
      doc.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.letter,
          margin: const pw.EdgeInsets.all(36),
          header: (context) => PdfExportService.buildHeader(project.name, 'Budget'),
          footer: PdfExportService.buildFooter,
          build: (context) =>
              BudgetPdfExporter.buildContent(budgetCategories, budgetLineItems),
        ),
      );
    }

    return doc.save();
  }

  static List<pw.Widget> _buildCoverPage({
    required Project project,
    required int totalShots,
    required int totalDurationSeconds,
    required List<String> locations,
    required List<int> shootDays,
    required Map<String, int> statusCounts,
  }) {
    final durationMin = (totalDurationSeconds / 60).toStringAsFixed(1);
    final createdLabel = DateFormat.yMMMd().format(project.createdAt);
    final exportedLabel = DateFormat.yMMMd().format(DateTime.now());

    pw.Widget statCell(String label, String value) => pw.Expanded(
          child: pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey400, width: 0.5),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(label,
                    style: const pw.TextStyle(
                        fontSize: 9, color: PdfColors.grey600)),
                pw.SizedBox(height: 4),
                pw.Text(value,
                    style: pw.TextStyle(
                        fontSize: 16, fontWeight: pw.FontWeight.bold)),
              ],
            ),
          ),
        );

    pw.Widget statusRow(String label, int count) => pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 3),
          child: pw.Row(
            children: [
              pw.SizedBox(
                width: 110,
                child: pw.Text(label, style: const pw.TextStyle(fontSize: 10)),
              ),
              pw.Text('$count',
                  style:
                      pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
            ],
          ),
        );

    return [
      pw.Text(
        project.name,
        style: pw.TextStyle(fontSize: 26, fontWeight: pw.FontWeight.bold),
      ),
      pw.SizedBox(height: 4),
      pw.Text('Created $createdLabel',
          style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600)),
      pw.SizedBox(height: 18),
      if (project.description.isNotEmpty) ...[
        pw.Container(
          padding: const pw.EdgeInsets.all(10),
          decoration: pw.BoxDecoration(
            color: PdfColors.grey100,
            border: pw.Border.all(color: PdfColors.grey400, width: 0.5),
          ),
          child: pw.Text(project.description,
              style: const pw.TextStyle(fontSize: 10)),
        ),
        pw.SizedBox(height: 20),
      ],
      pw.Text('Production Summary',
          style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 8),
      pw.Row(children: [
        statCell('TOTAL SHOTS', '$totalShots'),
        pw.SizedBox(width: 8),
        statCell('EST. DURATION', '$durationMin min'),
      ]),
      pw.SizedBox(height: 8),
      pw.Row(children: [
        statCell('LOCATIONS', '${locations.length}'),
        pw.SizedBox(width: 8),
        statCell('SHOOT DAYS', '${shootDays.length}'),
      ]),
      pw.SizedBox(height: 20),
      pw.Text('Workflow Status',
          style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 8),
      statusRow('Planned', statusCounts['Planned'] ?? 0),
      statusRow('In Progress', statusCounts['In Progress'] ?? 0),
      statusRow('Completed', statusCounts['Completed'] ?? 0),
      pw.SizedBox(height: 24),
      pw.Text('Exported $exportedLabel',
          style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey500)),
    ];
  }
}
