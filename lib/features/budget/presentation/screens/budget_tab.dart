import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../config/app_theme.dart';
import '../../../../core/pdf/pdf_export_service.dart';
import '../../../../core/pdf/pdf_preview_screen.dart';
import '../../../../shared/utils/snackbar.dart';
import '../../../../shared/widgets/empty_state.dart';
import '../../../../shared/widgets/responsive.dart';
import '../../../project/presentation/providers/project_provider.dart';
import '../../data/models/budget_category.dart';
import '../../data/models/budget_line_item.dart';
import '../../services/budget_pdf_exporter.dart';
import '../providers/budget_provider.dart';
import '../widgets/budget_report_view.dart';
import '../widgets/category_editor_sheet.dart';
import '../widgets/line_item_editor_sheet.dart';

/// The header actions, named so the narrow-width overflow menu and the
/// desktop button row drive the same handlers.
enum _BudgetAction { addCategory, refresh, exportPdf }

/// Budget tab: categories of line items with budgeted vs. actual amounts
/// and a running total/spent/remaining summary, plus a burn-rate report
/// view charting dated spend against the total budget.
class BudgetTab extends ConsumerStatefulWidget {
  final String projectId;

  const BudgetTab({Key? key, required this.projectId}) : super(key: key);

  @override
  ConsumerState<BudgetTab> createState() => _BudgetTabState();
}

class _BudgetTabState extends ConsumerState<BudgetTab> {
  bool _showReport = false;

  String get projectId => widget.projectId;

  @override
  Widget build(BuildContext context) {
    final notion = context.notion;
    final categories =
        ref.watch(budgetCategoriesProvider(projectId)).valueOrNull ?? [];
    final itemsByCategory = ref.watch(lineItemsByCategoryProvider(projectId));
    final totalBudgeted = ref.watch(totalBudgetedProvider(projectId));
    final totalActual = ref.watch(totalActualProvider(projectId));
    final remaining = ref.watch(budgetRemainingProvider(projectId));
    final currency = NumberFormat.currency(symbol: '\$');

    final desktop = isDesktop(context);

    final viewToggle = SegmentedButton<bool>(
      segments: const [
        ButtonSegment(
          value: false,
          label: Text('Line Items'),
          icon: Icon(Icons.list_alt_outlined, size: 12),
        ),
        ButtonSegment(
          value: true,
          label: Text('Report'),
          icon: Icon(Icons.show_chart, size: 12),
        ),
      ],
      selected: {_showReport},
      showSelectedIcon: false,
      style: const ButtonStyle(
        visualDensity: VisualDensity.compact,
        textStyle: WidgetStatePropertyAll(TextStyle(fontSize: 12)),
      ),
      onSelectionChanged: (selection) =>
          setState(() => _showReport = selection.first),
    );

    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
            child: Row(
              children: [
                const Text(
                  'Budget',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.normal),
                ),
                const Spacer(),
                // The toggle measures ~260dp with both labels -- alongside
                // the title and the menu button that is more than a phone
                // has, so on narrow it drops to its own row below.
                if (desktop) ...[
                  viewToggle,
                  const SizedBox(width: 8),
                ],
                // The toggle switches the whole body, so it stays visible at
                // every width; the three actions after it are what collapse
                // into an overflow menu on a phone.
                if (desktop) ...[
                  TextButton.icon(
                    onPressed: () => showCategoryEditorSheet(
                      context,
                      projectId: projectId,
                    ),
                    icon: const Icon(Icons.add, size: 12),
                    label: const Text('Add Category'),
                  ),
                  IconButton(
                    icon: const Icon(Icons.refresh),
                    tooltip: 'Refresh',
                    onPressed: () => _refresh(context),
                  ),
                  IconButton(
                    icon: const Icon(Icons.picture_as_pdf),
                    tooltip: 'Share PDF',
                    onPressed: categories.isEmpty
                        ? null
                        : () => _exportPdf(context, categories),
                  ),
                ] else
                  PopupMenuButton<_BudgetAction>(
                    tooltip: 'Budget actions',
                    icon: const Icon(Icons.more_vert),
                    onSelected: (action) => switch (action) {
                      _BudgetAction.addCategory => showCategoryEditorSheet(
                          context,
                          projectId: projectId,
                        ),
                      _BudgetAction.refresh => _refresh(context),
                      _BudgetAction.exportPdf => _exportPdf(context, categories),
                    },
                    itemBuilder: (context) => [
                      const PopupMenuItem(
                        value: _BudgetAction.addCategory,
                        child: ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.add, size: 18),
                          title: Text('Add Category'),
                        ),
                      ),
                      const PopupMenuItem(
                        value: _BudgetAction.refresh,
                        child: ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.refresh, size: 18),
                          title: Text('Refresh'),
                        ),
                      ),
                      PopupMenuItem(
                        value: _BudgetAction.exportPdf,
                        enabled: categories.isNotEmpty,
                        child: const ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.picture_as_pdf, size: 18),
                          title: Text('Share PDF'),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          if (!desktop)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                // scaleDown is a no-op at normal text sizes and only kicks
                // in for large accessibility scales, where the toggle would
                // otherwise run past the screen edge.
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: viewToggle,
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: LayoutBuilder(builder: (context, constraints) {
              final wide = constraints.maxWidth > 560;
              final cards = [
                _SummaryCard(
                  title: 'Total Budget',
                  value: currency.format(totalBudgeted),
                  icon: Icons.savings_outlined,
                  color: const Color(0xFF2F8FE6),
                ),
                _SummaryCard(
                  title: 'Spent',
                  value: currency.format(totalActual),
                  icon: Icons.receipt_long_outlined,
                  color: const Color(0xFFC77D1E),
                ),
                _SummaryCard(
                  title: remaining < 0 ? 'Over Budget' : 'Remaining',
                  value: currency.format(remaining.abs()),
                  icon: remaining < 0
                      ? Icons.warning_amber_outlined
                      : Icons.check_circle_outline,
                  color: remaining < 0
                      ? const Color(0xFFE0524A)
                      : const Color(0xFF1D9D76),
                ),
              ];
              if (wide) {
                return Row(
                  children: [
                    for (final card in cards) ...[
                      Expanded(child: card),
                      if (card != cards.last) const SizedBox(width: 12),
                    ],
                  ],
                );
              }
              return Column(
                children: [
                  for (final card in cards)
                    Padding(
                      padding: EdgeInsets.only(bottom: card != cards.last ? 12 : 0),
                      child: card,
                    ),
                ],
              );
            }),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _showReport
                ? BudgetReportView(projectId: projectId)
                : categories.isEmpty
                ? EmptyState(
                    icon: Icons.attach_money,
                    title: 'No budget categories yet',
                    message:
                        'Add a category (e.g. Camera, Locations, Cast) then add '
                        'line items with budgeted and actual amounts.',
                    actionLabel: 'Add Category',
                    onAction: () => showCategoryEditorSheet(
                      context,
                      projectId: projectId,
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    itemCount: categories.length,
                    itemBuilder: (context, index) {
                      final category = categories[index];
                      final items = itemsByCategory[category.id] ?? [];
                      return _CategoryCard(
                        projectId: projectId,
                        category: category,
                        items: items,
                        notion: notion,
                        currency: currency,
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _refresh(BuildContext context) async {
    await ref.read(budgetRepositoryProvider).refresh(projectId);
    if (context.mounted) {
      showInfoSnackBar(context, 'Budget refreshed');
    }
  }

  Future<void> _exportPdf(
    BuildContext context,
    List<BudgetCategory> categories,
  ) async {
    final project = ref.read(projectProvider(projectId));
    if (project == null) return;

    final items = ref.read(budgetLineItemsProvider(projectId)).valueOrNull ?? [];

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PdfPreviewScreen(
          title: 'Budget PDF',
          filename: PdfExportService.safeFilename(project.name, 'budget'),
          buildPdf: (format) => BudgetPdfExporter.build(
            projectName: project.name,
            categories: categories,
            lineItems: items,
          ),
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;

  const _SummaryCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final notion = context.notion;
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        border: Border.all(color: notion.border),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: color.withOpacity(0.15),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Icon(icon, size: 12, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(fontSize: 12, color: notion.muted)),
                const SizedBox(height: 3),
                Text(
                  value,
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.normal, letterSpacing: -0.2),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryCard extends ConsumerWidget {
  final String projectId;
  final BudgetCategory category;
  final List<BudgetLineItem> items;
  final NotionColors notion;
  final NumberFormat currency;

  const _CategoryCard({
    required this.projectId,
    required this.category,
    required this.items,
    required this.notion,
    required this.currency,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final budgeted = items.fold<double>(0, (sum, i) => sum + i.budgetedAmount);
    final actual = items.fold<double>(0, (sum, i) => sum + i.actualAmount);

    return Container(
      margin: const EdgeInsets.only(top: 12),
      decoration: BoxDecoration(
        border: Border.all(color: notion.border),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    category.name,
                    style: const TextStyle(fontWeight: FontWeight.normal, fontSize: 12),
                  ),
                ),
                Flexible(
                  child: Text(
                    '${currency.format(actual)} / ${currency.format(budgeted)}',
                    style: TextStyle(fontSize: 12, color: notion.muted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.add, size: 12),
                  tooltip: 'Add Line Item',
                  onPressed: () => showLineItemEditorSheet(
                    context,
                    projectId: projectId,
                    categoryId: category.id,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.edit_outlined, size: 12),
                  tooltip: 'Edit Category',
                  onPressed: () => showCategoryEditorSheet(
                    context,
                    projectId: projectId,
                    category: category,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline, size: 12),
                  tooltip: 'Delete Category',
                  onPressed: () => _confirmDeleteCategory(context, ref),
                ),
              ],
            ),
          ),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: Text(
                'No line items yet.',
                style: TextStyle(color: notion.faint, fontSize: 12),
              ),
            )
          else
            for (final item in items)
              _LineItemRow(
                projectId: projectId,
                item: item,
                notion: notion,
                currency: currency,
                showDivider: item != items.last,
              ),
          const SizedBox(height: 4),
        ],
      ),
    );
  }

  void _confirmDeleteCategory(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Delete "${category.name}"?'),
        content: const Text('This also deletes all its line items.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              ref
                  .read(budgetRepositoryProvider)
                  .deleteCategory(projectId, category.id);
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }
}

class _LineItemRow extends ConsumerWidget {
  final String projectId;
  final BudgetLineItem item;
  final NotionColors notion;
  final NumberFormat currency;
  final bool showDivider;

  const _LineItemRow({
    required this.projectId,
    required this.item,
    required this.notion,
    required this.currency,
    required this.showDivider,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overBudget = item.variance < 0;
    return InkWell(
      onTap: () => showLineItemEditorSheet(
        context,
        projectId: projectId,
        categoryId: item.categoryId,
        item: item,
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          border: showDivider
              ? Border(top: BorderSide(color: notion.border))
              : null,
        ),
        child: Row(
          children: [
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.description,
                      style: const TextStyle(fontSize: 12)),
                  if (item.actualDate != null)
                    Text(
                      'Spent ${DateFormat.yMMMd().format(item.actualDate!)}',
                      style: TextStyle(fontSize: 12, color: notion.faint),
                    ),
                ],
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(
                currency.format(item.budgetedAmount),
                textAlign: TextAlign.right,
                style: TextStyle(fontSize: 12, color: notion.muted),
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(
                currency.format(item.actualAmount),
                textAlign: TextAlign.right,
                style: const TextStyle(fontSize: 12),
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(
                currency.format(item.variance),
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.normal,
                  color: overBudget ? const Color(0xFFE0524A) : const Color(0xFF1D9D76),
                ),
              ),
            ),
            SizedBox(
              width: 32,
              child: IconButton(
                icon: const Icon(Icons.delete_outline, size: 12),
                tooltip: 'Delete',
                padding: EdgeInsets.zero,
                onPressed: () => ref
                    .read(budgetRepositoryProvider)
                    .deleteLineItem(projectId, item.id),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
