/// A single cast row on a call sheet, with that actor's individual call
/// time and any special instructions (pickup, wardrobe fitting, etc.).
class CallSheetCastMember {
  final String id;
  final String callSheetId;
  final String projectId;
  final String castName;
  final String character;
  final String callTime;
  final String specialInstructions;
  final int orderIndex;
  final DateTime createdAt;
  final DateTime updatedAt;

  const CallSheetCastMember({
    required this.id,
    required this.callSheetId,
    required this.projectId,
    this.castName = '',
    this.character = '',
    this.callTime = '',
    this.specialInstructions = '',
    required this.orderIndex,
    required this.createdAt,
    required this.updatedAt,
  });

  CallSheetCastMember copyWith({
    String? id,
    String? castName,
    String? character,
    String? callTime,
    String? specialInstructions,
    int? orderIndex,
    DateTime? updatedAt,
  }) {
    return CallSheetCastMember(
      id: id ?? this.id,
      callSheetId: callSheetId,
      projectId: projectId,
      castName: castName ?? this.castName,
      character: character ?? this.character,
      callTime: callTime ?? this.callTime,
      specialInstructions: specialInstructions ?? this.specialInstructions,
      orderIndex: orderIndex ?? this.orderIndex,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
