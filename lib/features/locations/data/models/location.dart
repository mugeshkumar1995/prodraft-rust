/// Permit/clearance status of a scouted location.
enum PermitStatus { none, pending, approved }

/// A scouted filming location: address, permit status, and notes.
/// Photos live in [LocationPhoto] rows keyed by the location id.
class Location {
  final String id;
  final String projectId;
  final String name;
  final String address;
  final PermitStatus permitStatus;

  /// When the permit (or permit window) runs out; drives expiry alerts on
  /// the Overview tab.
  final DateTime? permitExpiresAt;
  final String notes;
  final int orderIndex;
  final DateTime createdAt;
  final DateTime updatedAt;

  const Location({
    required this.id,
    required this.projectId,
    required this.name,
    this.address = '',
    this.permitStatus = PermitStatus.none,
    this.permitExpiresAt,
    this.notes = '',
    required this.orderIndex,
    required this.createdAt,
    required this.updatedAt,
  });

  Location copyWith({
    String? id,
    String? name,
    String? address,
    PermitStatus? permitStatus,
    DateTime? permitExpiresAt,
    bool clearPermitExpiresAt = false,
    String? notes,
    int? orderIndex,
    DateTime? updatedAt,
  }) {
    return Location(
      id: id ?? this.id,
      projectId: projectId,
      name: name ?? this.name,
      address: address ?? this.address,
      permitStatus: permitStatus ?? this.permitStatus,
      permitExpiresAt: clearPermitExpiresAt
          ? null
          : (permitExpiresAt ?? this.permitExpiresAt),
      notes: notes ?? this.notes,
      orderIndex: orderIndex ?? this.orderIndex,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
