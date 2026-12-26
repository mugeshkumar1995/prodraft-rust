/// A single crew row on a call sheet's contact list (position, name,
/// phone, email, and that person's individual call time).
class CallSheetCrewMember {
  final String id;
  final String callSheetId;
  final String projectId;
  final String position;
  final String name;
  final String phone;
  final String email;
  final String callTime;
  final int orderIndex;
  final DateTime createdAt;
  final DateTime updatedAt;

  const CallSheetCrewMember({
    required this.id,
    required this.callSheetId,
    required this.projectId,
    this.position = '',
    this.name = '',
    this.phone = '',
    this.email = '',
    this.callTime = '',
    required this.orderIndex,
    required this.createdAt,
    required this.updatedAt,
  });

  CallSheetCrewMember copyWith({
    String? id,
    String? position,
    String? name,
    String? phone,
    String? email,
    String? callTime,
    int? orderIndex,
    DateTime? updatedAt,
  }) {
    return CallSheetCrewMember(
      id: id ?? this.id,
      callSheetId: callSheetId,
      projectId: projectId,
      position: position ?? this.position,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      callTime: callTime ?? this.callTime,
      orderIndex: orderIndex ?? this.orderIndex,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
