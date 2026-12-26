/// A single scene row on a call sheet's scene schedule table.
class CallSheetScene {
  final String id;
  final String callSheetId;
  final String projectId;
  final String sceneNumber;
  final String setDescription;
  final String characters;
  final String dayNight;
  final String pages;
  final String locationNotes;
  final int orderIndex;
  final DateTime createdAt;
  final DateTime updatedAt;

  const CallSheetScene({
    required this.id,
    required this.callSheetId,
    required this.projectId,
    this.sceneNumber = '',
    this.setDescription = '',
    this.characters = '',
    this.dayNight = '',
    this.pages = '',
    this.locationNotes = '',
    required this.orderIndex,
    required this.createdAt,
    required this.updatedAt,
  });

  CallSheetScene copyWith({
    String? id,
    String? sceneNumber,
    String? setDescription,
    String? characters,
    String? dayNight,
    String? pages,
    String? locationNotes,
    int? orderIndex,
    DateTime? updatedAt,
  }) {
    return CallSheetScene(
      id: id ?? this.id,
      callSheetId: callSheetId,
      projectId: projectId,
      sceneNumber: sceneNumber ?? this.sceneNumber,
      setDescription: setDescription ?? this.setDescription,
      characters: characters ?? this.characters,
      dayNight: dayNight ?? this.dayNight,
      pages: pages ?? this.pages,
      locationNotes: locationNotes ?? this.locationNotes,
      orderIndex: orderIndex ?? this.orderIndex,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
