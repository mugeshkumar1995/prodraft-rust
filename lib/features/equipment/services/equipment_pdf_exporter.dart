import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/pdf/pdf_export_service.dart';
import '../../schedule/data/models/schedule_day.dart';
import '../data/models/equipment_item.dart';

/// Renders the gear checklist: one section per shoot day (plus General)
/// with printable checkboxes for on-set use.
class EquipmentPdfExporter {
  static Future<Uint8List> build({
    required String projectName,
    required List<ScheduleDay> days,
    required Map<String?, List<EquipmentItem>> itemsByDay,
  }) async {
    final doc = pw.Document();

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.all(36),
        header: (context) =>
            PdfExportService.buildHeader(projectName, 'Equipment Checklist'),
        footer: PdfExportService.buildFooter,
        build: (context) => buildContent(days, itemsByDay),
      ),
    );

    return doc.save();
  }

  /// Builds the per-day checklist sections without wrapping them in their
  /// own [pw.Document]/page -- lets a combined whole-project PDF embed
  /// this as one section.
  static List<pw.Widget> buildContent(
    List<ScheduleDay> days,
    Map<String?, List<EquipmentItem>> itemsByDay,
  ) {
    final sortedDays = [...days]
      ..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
    final content = <pw.Widget>[];

    for (final day in sortedDays) {
      final items = itemsByDay[day.id] ?? [];
      if (items.isEmpty) continue;
      final label = day.location.isEmpty
          ? 'Day ${day.dayNumber}'
          : 'Day ${day.dayNumber} — ${day.location}';
      content.add(_section(label, items));
    }

    final general = itemsByDay[null] ?? [];
    if (general.isNotEmpty) {
      content.add(_section('General', general));
    }

    return content;
  }

  static pw.Widget _section(String title, List<EquipmentItem> items) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          title,
          style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 5),
        for (final item in items) _itemRow(item),
        pw.SizedBox(height: 14),
      ],
    );
  }

  static pw.Widget _itemRow(EquipmentItem item) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Container(
            width: 9,
            height: 9,
            margin: const pw.EdgeInsets.only(top: 1, right: 6),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey700, width: 0.7),
              color: item.checked ? PdfColors.grey700 : null,
            ),
          ),
          pw.Expanded(
            child: pw.Text(
              item.notes.isEmpty ? item.name : '${item.name} — ${item.notes}',
              style: const pw.TextStyle(fontSize: 10),
            ),
          ),
        ],
      ),
    );
  }
}
