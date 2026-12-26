/// A budget category grouping related line items (e.g. Camera, Locations).
class BudgetCategory {
  final String id;
  final String projectId;
  final String name;
  final int orderIndex;
  final DateTime createdAt;
  final DateTime updatedAt;

  const BudgetCategory({
    required this.id,
    required this.projectId,
    required this.name,
    required this.orderIndex,
    required this.createdAt,
    required this.updatedAt,
  });

  BudgetCategory copyWith({
    String? id,
    String? name,
    int? orderIndex,
    DateTime? updatedAt,
  }) {
    return BudgetCategory(
      id: id ?? this.id,
      projectId: projectId,
      name: name ?? this.name,
      orderIndex: orderIndex ?? this.orderIndex,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
