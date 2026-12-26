import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../config/app_theme.dart';
import '../providers/budget_provider.dart';

const _spentColor = Color(0xFFC77D1E);
const _budgetColor = Color(0xFF2F8FE6);
const _overColor = Color(0xFFE0524A);

/// Burn-rate report body for the Budget tab: cumulative actual spend over
/// time against the total budget, plus a per-day breakdown table.
class BudgetReportView extends ConsumerWidget {
  final String projectId;

  const BudgetReportView({Key? key, required this.projectId})
      : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notion = context.notion;
    final series = ref.watch(budgetBurnSeriesProvider(projectId));
    final totalBudgeted = ref.watch(totalBudgetedProvider(projectId));
    final undated = ref.watch(undatedActualTotalProvider(projectId));
    final currency = NumberFormat.currency(symbol: '\$');
    final dateFormat = DateFormat.yMMMd();

    if (series.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'No dated spending yet. Set "Spent on" dates on budget line '
            'items to chart spending over time.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: notion.muted),
          ),
        ),
      );
    }

    final totalDated = series.last.cumulative;
    final dayCount = series.length;
    final avgPerDay = totalDated / dayCount;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        Container(
          height: 220,
          padding: const EdgeInsets.fromLTRB(8, 14, 14, 8),
          decoration: BoxDecoration(
            border: Border.all(color: notion.border),
            borderRadius: BorderRadius.circular(9),
          ),
          child: CustomPaint(
            painter: _BurnChartPainter(
              series: series,
              totalBudget: totalBudgeted,
              gridColor: notion.border,
              labelColor: notion.muted,
              labelStyle: TextStyle(fontSize: 12, color: notion.muted),
            ),
            child: const SizedBox.expand(),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            _legendDot(_spentColor, 'Cumulative spent', notion),
            const SizedBox(width: 14),
            _legendDot(_budgetColor, 'Total budget', notion),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _statTile(
                notion,
                'Avg / spend day',
                currency.format(avgPerDay),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _statTile(
                notion,
                'Dated spend',
                currency.format(totalDated),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _statTile(
                notion,
                'Budget used',
                totalBudgeted <= 0
                    ? '—'
                    : '${(100 * (totalDated + undated) / totalBudgeted).toStringAsFixed(0)}%',
              ),
            ),
          ],
        ),
        if (undated > 0)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              '${currency.format(undated)} of actual spend has no "Spent on" '
              'date and is not on the timeline above.',
              style: TextStyle(fontSize: 12, color: notion.muted),
            ),
          ),
        const SizedBox(height: 18),
        Container(
          decoration: BoxDecoration(
            border: Border.all(color: notion.border),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Column(
            children: [
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Text('Date',
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.normal,
                              color: notion.muted)),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text('Spent',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.normal,
                              color: notion.muted)),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text('Cumulative',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.normal,
                              color: notion.muted)),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text('% of budget',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.normal,
                              color: notion.muted)),
                    ),
                  ],
                ),
              ),
              for (final point in series.reversed)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: notion.border)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: Text(dateFormat.format(point.date),
                            style: const TextStyle(fontSize: 12)),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text(currency.format(point.spent),
                            textAlign: TextAlign.right,
                            style: const TextStyle(fontSize: 12)),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text(currency.format(point.cumulative),
                            textAlign: TextAlign.right,
                            style:
                                const TextStyle(fontSize: 12, fontWeight: FontWeight.normal)),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text(
                          totalBudgeted <= 0
                              ? '—'
                              : '${(100 * point.cumulative / totalBudgeted).toStringAsFixed(0)}%',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            fontSize: 12,
                            color: totalBudgeted > 0 &&
                                    point.cumulative > totalBudgeted
                                ? _overColor
                                : notion.muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _legendDot(Color color, String label, NotionColors notion) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: TextStyle(fontSize: 12, color: notion.muted)),
      ],
    );
  }

  Widget _statTile(NotionColors notion, String title, String value) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: notion.border),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(fontSize: 12, color: notion.muted)),
          const SizedBox(height: 3),
          Text(
            value,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.normal),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

/// Step line of cumulative spend across the dated range, with a dashed
/// horizontal line marking the total budget.
class _BurnChartPainter extends CustomPainter {
  final List<BudgetBurnPoint> series;
  final double totalBudget;
  final Color gridColor;
  final Color labelColor;
  final TextStyle labelStyle;

  _BurnChartPainter({
    required this.series,
    required this.totalBudget,
    required this.gridColor,
    required this.labelColor,
    required this.labelStyle,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const leftPad = 48.0;
    const bottomPad = 22.0;
    final plot = Rect.fromLTRB(leftPad, 4, size.width - 4, size.height - bottomPad);

    final maxSpent = series.last.cumulative;
    final maxY = [maxSpent, totalBudget].reduce((a, b) => a > b ? a : b) * 1.1;
    if (maxY <= 0) return;

    final firstDay = series.first.date;
    final lastDay = series.last.date;
    final spanDays = lastDay.difference(firstDay).inDays;

    double xFor(DateTime date) {
      if (spanDays == 0) return plot.center.dx;
      return plot.left +
          plot.width * date.difference(firstDay).inDays / spanDays;
    }

    double yFor(double value) => plot.bottom - plot.height * value / maxY;

    // Horizontal gridlines + value labels.
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 0.7;
    const gridSteps = 4;
    for (var i = 0; i <= gridSteps; i++) {
      final value = maxY * i / gridSteps;
      final y = yFor(value);
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), gridPaint);
      _drawLabel(
        canvas,
        _compactCurrency(value),
        Offset(leftPad - 6, y),
        alignRight: true,
        centerY: true,
      );
    }

    // Budget line (dashed).
    if (totalBudget > 0) {
      final y = yFor(totalBudget);
      final dashPaint = Paint()
        ..color = _budgetColor
        ..strokeWidth = 1.4;
      const dashWidth = 6.0;
      const dashGap = 4.0;
      var x = plot.left;
      while (x < plot.right) {
        canvas.drawLine(
          Offset(x, y),
          Offset((x + dashWidth).clamp(plot.left, plot.right), y),
          dashPaint,
        );
        x += dashWidth + dashGap;
      }
    }

    // Cumulative spend as a step line with dots.
    final linePaint = Paint()
      ..color = _spentColor
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    final path = Path();
    for (var i = 0; i < series.length; i++) {
      final point = series[i];
      final x = xFor(point.date);
      final y = yFor(point.cumulative);
      if (i == 0) {
        path.moveTo(x, yFor(point.cumulative - point.spent));
        path.lineTo(x, y);
      } else {
        path.lineTo(x, yFor(series[i - 1].cumulative));
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(path, linePaint);

    final dotPaint = Paint()..color = _spentColor;
    for (final point in series) {
      canvas.drawCircle(
          Offset(xFor(point.date), yFor(point.cumulative)), 3, dotPaint);
    }

    // First/last date labels.
    final dateFormat = DateFormat.MMMd();
    _drawLabel(
      canvas,
      dateFormat.format(firstDay),
      Offset(plot.left, plot.bottom + 4),
      centerX: spanDays == 0,
    );
    if (spanDays > 0) {
      _drawLabel(
        canvas,
        dateFormat.format(lastDay),
        Offset(plot.right, plot.bottom + 4),
        alignRight: true,
      );
    }
  }

  String _compactCurrency(double value) {
    if (value >= 1000000) {
      return '\$${(value / 1000000).toStringAsFixed(1)}M';
    }
    if (value >= 1000) {
      return '\$${(value / 1000).toStringAsFixed(1)}k';
    }
    return '\$${value.toStringAsFixed(0)}';
  }

  void _drawLabel(
    Canvas canvas,
    String text,
    Offset anchor, {
    bool alignRight = false,
    bool centerX = false,
    bool centerY = false,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: labelStyle),
      textDirection: ui.TextDirection.ltr,
    )..layout();
    var dx = anchor.dx;
    if (alignRight) dx -= painter.width;
    if (centerX) dx -= painter.width / 2;
    var dy = anchor.dy;
    if (centerY) dy -= painter.height / 2;
    painter.paint(canvas, Offset(dx, dy));
  }

  @override
  bool shouldRepaint(covariant _BurnChartPainter oldDelegate) {
    return oldDelegate.series != series ||
        oldDelegate.totalBudget != totalBudget ||
        oldDelegate.gridColor != gridColor;
  }
}
