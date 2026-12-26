/// A single budgeted expense within a [BudgetCategory].
class BudgetLineItem {
  final String id;
  final String projectId;
  final String categoryId;
  final String description;
  final double budgetedAmount;
  final double actualAmount;

  /// When the actual amount was spent; feeds the burn-rate report. Null for
  /// undated actuals (still counted in totals, excluded from the timeline).
  final DateTime? actualDate;
  final String notes;
  final int orderIndex;
  final DateTime createdAt;
  final DateTime updatedAt;

  const BudgetLineItem({
    required this.id,
    required this.projectId,
    required this.categoryId,
    required this.description,
    required this.budgetedAmount,
    required this.actualAmount,
    this.actualDate,
    this.notes = '',
    required this.orderIndex,
    required this.createdAt,
    required this.updatedAt,
  });

  double get variance => budgetedAmount - actualAmount;

  BudgetLineItem copyWith({
    String? id,
    String? categoryId,
    String? description,
    double? budgetedAmount,
    double? actualAmount,
    DateTime? actualDate,
    bool clearActualDate = false,
    String? notes,
    int? orderIndex,
    DateTime? updatedAt,
  }) {
    return BudgetLineItem(
      id: id ?? this.id,
      projectId: projectId,
      categoryId: categoryId ?? this.categoryId,
      description: description ?? this.description,
      budgetedAmount: budgetedAmount ?? this.budgetedAmount,
      actualAmount: actualAmount ?? this.actualAmount,
      actualDate: clearActualDate ? null : (actualDate ?? this.actualDate),
      notes: notes ?? this.notes,
      orderIndex: orderIndex ?? this.orderIndex,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
