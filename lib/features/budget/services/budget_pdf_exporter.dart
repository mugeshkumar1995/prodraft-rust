import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/pdf/pdf_export_service.dart';
import '../data/models/budget_category.dart';
import '../data/models/budget_line_item.dart';

/// Renders the budget as a per-category table of line items with
/// budgeted/actual/variance columns and a grand total.
class BudgetPdfExporter {
  static Future<Uint8List> build({
    required String projectName,
    required List<BudgetCategory> categories,
    required List<BudgetLineItem> lineItems,
  }) async {
    final doc = pw.Document();

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.all(36),
        header: (context) => PdfExportService.buildHeader(projectName, 'Budget'),
        footer: PdfExportService.buildFooter,
        build: (context) => buildContent(categories, lineItems),
      ),
    );

    return doc.save();
  }

  /// Builds the category-by-category line item tables plus a grand total,
  /// without wrapping it in its own [pw.Document]/page -- lets a combined
  /// whole-project PDF embed this as one section.
  static List<pw.Widget> buildContent(
    List<BudgetCategory> categories,
    List<BudgetLineItem> lineItems,
  ) {
    final currency = NumberFormat.currency(symbol: '\$');
    final sortedCategories = [...categories]
      ..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));

    final content = <pw.Widget>[];
    var grandBudgeted = 0.0;
    var grandActual = 0.0;

    for (final category in sortedCategories) {
      final items = lineItems.where((i) => i.categoryId == category.id).toList()
        ..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
      if (items.isEmpty) continue;

      final categoryBudgeted = items.fold<double>(0, (sum, i) => sum + i.budgetedAmount);
      final categoryActual = items.fold<double>(0, (sum, i) => sum + i.actualAmount);
      grandBudgeted += categoryBudgeted;
      grandActual += categoryActual;

      content.add(pw.Text(
        category.name,
        style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
      ));
      content.add(pw.SizedBox(height: 4));
      content.add(_buildTableHeader());
      for (final item in items) {
        content.add(_buildItemRow(item, currency));
      }
      content.add(_buildTotalRow(
          'Category Total', categoryBudgeted, categoryActual, currency));
      content.add(pw.SizedBox(height: 14));
    }

    content.add(pw.Divider(color: PdfColors.grey600));
    content.add(_buildTotalRow('Grand Total', grandBudgeted, grandActual, currency,
        bold: true));

    return content;
  }

  static pw.Widget _buildTableHeader() {
    pw.Widget cell(String text, {pw.TextAlign align = pw.TextAlign.left}) =>
        pw.Expanded(
          child: pw.Text(
            text,
            textAlign: align,
            style: pw.TextStyle(
                fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColors.grey700),
          ),
        );
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 3),
      child: pw.Row(children: [
        pw.Expanded(flex: 3, child: cell('Description')),
        pw.Expanded(flex: 2, child: cell('Budgeted', align: pw.TextAlign.right)),
        pw.Expanded(flex: 2, child: cell('Actual', align: pw.TextAlign.right)),
        pw.Expanded(flex: 2, child: cell('Variance', align: pw.TextAlign.right)),
      ]),
    );
  }

  static pw.Widget _buildItemRow(BudgetLineItem item, NumberFormat currency) {
    pw.Widget cell(String text, {pw.TextAlign align = pw.TextAlign.left}) =>
        pw.Expanded(
          child: pw.Text(text, textAlign: align, style: const pw.TextStyle(fontSize: 10)),
        );
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(children: [
        pw.Expanded(flex: 3, child: cell(item.description)),
        pw.Expanded(
            flex: 2,
            child: cell(currency.format(item.budgetedAmount), align: pw.TextAlign.right)),
        pw.Expanded(
            flex: 2,
            child: cell(currency.format(item.actualAmount), align: pw.TextAlign.right)),
        pw.Expanded(
            flex: 2,
            child: cell(currency.format(item.variance), align: pw.TextAlign.right)),
      ]),
    );
  }

  static pw.Widget _buildTotalRow(
      String label, double budgeted, double actual, NumberFormat currency,
      {bool bold = false}) {
    final style = pw.TextStyle(
      fontSize: bold ? 11 : 9.5,
      fontWeight: pw.FontWeight.bold,
    );
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 4),
      child: pw.Row(children: [
        pw.Expanded(flex: 3, child: pw.Text(label, style: style)),
        pw.Expanded(
            flex: 2,
            child: pw.Text(currency.format(budgeted),
                textAlign: pw.TextAlign.right, style: style)),
        pw.Expanded(
            flex: 2,
            child: pw.Text(currency.format(actual),
                textAlign: pw.TextAlign.right, style: style)),
        pw.Expanded(
            flex: 2,
            child: pw.Text(currency.format(budgeted - actual),
                textAlign: pw.TextAlign.right, style: style)),
      ]),
    );
  }
}
