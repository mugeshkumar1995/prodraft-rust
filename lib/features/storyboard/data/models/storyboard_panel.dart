/// A single storyboard panel, linked to a scene (and optionally a shot).
class StoryboardPanel {
  final String id;
  final String projectId;
  final String sceneNumber;
  final String? shotId;

  /// Managed relative image path (see ImageStorageService); null when the
  /// panel has no image yet.
  final String? imagePath;
  final String description;

  /// Camera/shot direction for production handoff (e.g. "Wide, slow pan
  /// left"). Free text, distinct from the shot list's structured fields.
  final String cameraDirection;

  /// Voiceover or dialogue cue to read alongside this panel.
  final String voiceover;
  final int orderIndex;
  final DateTime createdAt;
  final DateTime updatedAt;

  const StoryboardPanel({
    required this.id,
    required this.projectId,
    required this.sceneNumber,
    this.shotId,
    this.imagePath,
    this.description = '',
    this.cameraDirection = '',
    this.voiceover = '',
    required this.orderIndex,
    required this.createdAt,
    required this.updatedAt,
  });

  StoryboardPanel copyWith({
    String? id,
    String? sceneNumber,
    String? shotId,
    bool clearShotId = false,
    String? imagePath,
    bool clearImagePath = false,
    String? description,
    String? cameraDirection,
    String? voiceover,
    int? orderIndex,
    DateTime? updatedAt,
  }) {
    return StoryboardPanel(
      id: id ?? this.id,
      projectId: projectId,
      sceneNumber: sceneNumber ?? this.sceneNumber,
      shotId: clearShotId ? null : (shotId ?? this.shotId),
      imagePath: clearImagePath ? null : (imagePath ?? this.imagePath),
      description: description ?? this.description,
      cameraDirection: cameraDirection ?? this.cameraDirection,
      voiceover: voiceover ?? this.voiceover,
      orderIndex: orderIndex ?? this.orderIndex,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
