/// A scouting photo attached to a location. [imagePath] is a relative
/// managed-storage path (ImageStorageService convention).
class LocationPhoto {
  final String id;
  final String projectId;
  final String locationId;
  final String imagePath;
  final int orderIndex;
  final DateTime createdAt;
  final DateTime updatedAt;

  const LocationPhoto({
    required this.id,
    required this.projectId,
    required this.locationId,
    required this.imagePath,
    required this.orderIndex,
    required this.createdAt,
    required this.updatedAt,
  });

  LocationPhoto copyWith({
    String? id,
    DateTime? updatedAt,
  }) {
    return LocationPhoto(
      id: id ?? this.id,
      projectId: projectId,
      locationId: locationId,
      imagePath: imagePath,
      orderIndex: orderIndex,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
