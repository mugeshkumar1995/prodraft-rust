import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/database_provider.dart';
import '../../data/models/budget_category.dart';
import '../../data/models/budget_line_item.dart';
import '../../data/repository.dart';

/// Provider for the singleton BudgetRepository.
final budgetRepositoryProvider = Provider<BudgetRepository>((ref) {
  return BudgetRepository(appDatabase: ref.watch(appDatabaseProvider));
});

/// Real-time stream of budget categories for a project.
final budgetCategoriesProvider =
    StreamProvider.family<List<BudgetCategory>, String>((ref, projectId) {
  final repository = ref.watch(budgetRepositoryProvider);
  return repository.watchCategories(projectId);
});

/// Real-time stream of budget line items for a project.
final budgetLineItemsProvider =
    StreamProvider.family<List<BudgetLineItem>, String>((ref, projectId) {
  final repository = ref.watch(budgetRepositoryProvider);
  return repository.watchLineItems(projectId);
});

/// Sum of budgeted amounts across every line item in the project.
final totalBudgetedProvider = Provider.family<double, String>((ref, projectId) {
  final items = ref.watch(budgetLineItemsProvider(projectId)).valueOrNull ?? [];
  return items.fold<double>(0, (sum, item) => sum + item.budgetedAmount);
});

/// Sum of actual amounts across every line item in the project.
final totalActualProvider = Provider.family<double, String>((ref, projectId) {
  final items = ref.watch(budgetLineItemsProvider(projectId)).valueOrNull ?? [];
  return items.fold<double>(0, (sum, item) => sum + item.actualAmount);
});

/// Total budgeted minus total actual (can be negative if over budget).
final budgetRemainingProvider = Provider.family<double, String>((ref, projectId) {
  return ref.watch(totalBudgetedProvider(projectId)) -
      ref.watch(totalActualProvider(projectId));
});

/// One day on the burn-rate timeline: what was spent that date and the
/// running total up to and including it.
class BudgetBurnPoint {
  final DateTime date;
  final double spent;
  final double cumulative;

  const BudgetBurnPoint({
    required this.date,
    required this.spent,
    required this.cumulative,
  });
}

/// Dated actual spend rolled up per calendar day, oldest first, with a
/// running cumulative total — the data behind the burn-rate report.
final budgetBurnSeriesProvider =
    Provider.family<List<BudgetBurnPoint>, String>((ref, projectId) {
  final items = ref.watch(budgetLineItemsProvider(projectId)).valueOrNull ?? [];

  final spentByDay = <DateTime, double>{};
  for (final item in items) {
    final date = item.actualDate;
    if (date == null || item.actualAmount == 0) continue;
    final day = DateTime(date.year, date.month, date.day);
    spentByDay[day] = (spentByDay[day] ?? 0) + item.actualAmount;
  }

  final days = spentByDay.keys.toList()..sort();
  var running = 0.0;
  return [
    for (final day in days)
      BudgetBurnPoint(
        date: day,
        spent: spentByDay[day]!,
        cumulative: running += spentByDay[day]!,
      ),
  ];
});

/// Actual spend with no date set — counted in totals but not on the
/// burn-rate timeline; the report calls it out so it isn't overlooked.
final undatedActualTotalProvider =
    Provider.family<double, String>((ref, projectId) {
  final items = ref.watch(budgetLineItemsProvider(projectId)).valueOrNull ?? [];
  return items
      .where((item) => item.actualDate == null)
      .fold<double>(0, (sum, item) => sum + item.actualAmount);
});

/// Line items grouped by their category id, for rendering the category
/// list in [BudgetTab].
final lineItemsByCategoryProvider =
    Provider.family<Map<String, List<BudgetLineItem>>, String>((ref, projectId) {
  final items = ref.watch(budgetLineItemsProvider(projectId)).valueOrNull ?? [];
  final byCategory = <String, List<BudgetLineItem>>{};
  for (final item in items) {
    byCategory.putIfAbsent(item.categoryId, () => []).add(item);
  }
  for (final list in byCategory.values) {
    list.sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
  }
  return byCategory;
});
