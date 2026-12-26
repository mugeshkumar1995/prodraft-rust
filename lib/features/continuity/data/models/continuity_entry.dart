/// One continuity observation for a tracked item (prop, wardrobe, makeup,
/// set dressing, ...): where it was last seen and in what state.
///
/// Entries for the same [itemName] form that item's continuity history;
/// the latest entry (highest day, then most recent edit) is the item's
/// "last seen" state.
class ContinuityEntry {
  final String id;
  final String projectId;

  /// The tracked item, e.g. "Detective's revolver" or "Sarah's red scarf".
  final String itemName;

  /// Free-form grouping such as Props, Wardrobe, Makeup.
  final String category;
  final String sceneNumber;
  final int? dayNumber;

  /// The item's state/notes at this point: condition, placement, damage.
  final String description;

  /// Optional managed reference photo (relative path under the ProDraft
  /// root), same storage scheme as location photos.
  final String? imagePath;
  final int orderIndex;
  final DateTime createdAt;
  final DateTime updatedAt;

  const ContinuityEntry({
    required this.id,
    required this.projectId,
    required this.itemName,
    this.category = '',
    this.sceneNumber = '',
    this.dayNumber,
    this.description = '',
    this.imagePath,
    required this.orderIndex,
    required this.createdAt,
    required this.updatedAt,
  });

  ContinuityEntry copyWith({
    String? id,
    String? itemName,
    String? category,
    String? sceneNumber,
    int? dayNumber,
    bool clearDayNumber = false,
    String? description,
    String? imagePath,
    bool clearImagePath = false,
    int? orderIndex,
    DateTime? updatedAt,
  }) {
    return ContinuityEntry(
      id: id ?? this.id,
      projectId: projectId,
      itemName: itemName ?? this.itemName,
      category: category ?? this.category,
      sceneNumber: sceneNumber ?? this.sceneNumber,
      dayNumber: clearDayNumber ? null : (dayNumber ?? this.dayNumber),
      description: description ?? this.description,
      imagePath: clearImagePath ? null : (imagePath ?? this.imagePath),
      orderIndex: orderIndex ?? this.orderIndex,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
