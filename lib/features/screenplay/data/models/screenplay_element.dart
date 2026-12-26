/// The standard screenplay element types (scene heading, action, character
/// cue, parenthetical, dialogue, transition), in the order they cycle when
/// the user presses Tab in the editor.
enum ScreenplayElementType {
  sceneHeading('scene_heading', 'Scene Heading'),
  action('action', 'Action'),
  character('character', 'Character'),
  parenthetical('parenthetical', 'Parenthetical'),
  dialogue('dialogue', 'Dialogue'),
  transition('transition', 'Transition');

  final String dbValue;
  final String label;

  const ScreenplayElementType(this.dbValue, this.label);

  /// Whether screenplay convention writes this element in ALL CAPS.
  bool get isUpperCase =>
      this == sceneHeading || this == character || this == transition;

  static ScreenplayElementType fromDb(String? value) {
    for (final type in values) {
      if (type.dbValue == value) {
        return type;
      }
    }
    return action;
  }
}

/// One block of the screenplay: a single scene heading, action paragraph,
/// character cue, parenthetical, dialogue speech, or transition.
class ScreenplayElement {
  final String id;
  final String documentId;
  final String projectId;
  final ScreenplayElementType type;
  final String content;
  final int orderIndex;
  final DateTime createdAt;
  final DateTime updatedAt;

  const ScreenplayElement({
    required this.id,
    required this.documentId,
    required this.projectId,
    required this.type,
    required this.content,
    required this.orderIndex,
    required this.createdAt,
    required this.updatedAt,
  });

  ScreenplayElement copyWith({
    String? id,
    String? documentId,
    String? projectId,
    ScreenplayElementType? type,
    String? content,
    int? orderIndex,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return ScreenplayElement(
      id: id ?? this.id,
      documentId: documentId ?? this.documentId,
      projectId: projectId ?? this.projectId,
      type: type ?? this.type,
      content: content ?? this.content,
      orderIndex: orderIndex ?? this.orderIndex,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
