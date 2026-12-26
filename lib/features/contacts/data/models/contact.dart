/// Whether a contact belongs to the cast or crew section.
enum ContactType { cast, crew }

/// A cast or crew member in the project's contact sheet.
class Contact {
  final String id;
  final String projectId;
  final String name;
  final ContactType type;

  /// Character name for cast; position/department for crew.
  final String role;
  final String phone;
  final String email;
  final String emergencyName;
  final String emergencyPhone;
  final String notes;

  /// Calendar dates (time-of-day ignored) this person is not available to
  /// shoot. Checked against schedule day and call sheet dates to surface
  /// booking conflicts.
  final List<DateTime> unavailableDates;
  final int orderIndex;
  final DateTime createdAt;
  final DateTime updatedAt;

  const Contact({
    required this.id,
    required this.projectId,
    required this.name,
    required this.type,
    this.role = '',
    this.phone = '',
    this.email = '',
    this.emergencyName = '',
    this.emergencyPhone = '',
    this.notes = '',
    this.unavailableDates = const [],
    required this.orderIndex,
    required this.createdAt,
    required this.updatedAt,
  });

  /// True if this contact is marked unavailable on [date]'s calendar day.
  bool isUnavailableOn(DateTime date) {
    return unavailableDates.any((d) =>
        d.year == date.year && d.month == date.month && d.day == date.day);
  }

  Contact copyWith({
    String? id,
    String? name,
    ContactType? type,
    String? role,
    String? phone,
    String? email,
    String? emergencyName,
    String? emergencyPhone,
    String? notes,
    List<DateTime>? unavailableDates,
    int? orderIndex,
    DateTime? updatedAt,
  }) {
    return Contact(
      id: id ?? this.id,
      projectId: projectId,
      name: name ?? this.name,
      type: type ?? this.type,
      role: role ?? this.role,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      emergencyName: emergencyName ?? this.emergencyName,
      emergencyPhone: emergencyPhone ?? this.emergencyPhone,
      notes: notes ?? this.notes,
      unavailableDates: unavailableDates ?? this.unavailableDates,
      orderIndex: orderIndex ?? this.orderIndex,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
