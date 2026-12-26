/// One item on the gear checklist. [dayId] links to a schedule day
/// (null = the General list, not tied to a specific day).
class EquipmentItem {
  final String id;
  final String projectId;
  final String? dayId;
  final String name;
  final bool checked;
  final String notes;
  final int orderIndex;
  final DateTime createdAt;
  final DateTime updatedAt;

  const EquipmentItem({
    required this.id,
    required this.projectId,
    this.dayId,
    required this.name,
    this.checked = false,
    this.notes = '',
    required this.orderIndex,
    required this.createdAt,
    required this.updatedAt,
  });

  EquipmentItem copyWith({
    String? id,
    String? dayId,
    bool clearDayId = false,
    String? name,
    bool? checked,
    String? notes,
    int? orderIndex,
    DateTime? updatedAt,
  }) {
    return EquipmentItem(
      id: id ?? this.id,
      projectId: projectId,
      dayId: clearDayId ? null : (dayId ?? this.dayId),
      name: name ?? this.name,
      checked: checked ?? this.checked,
      notes: notes ?? this.notes,
      orderIndex: orderIndex ?? this.orderIndex,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
