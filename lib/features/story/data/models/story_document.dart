/// The project's story document: one free-form plain-text page per project
/// for loglines, themes, research, and stray ideas.
///
/// Deliberately a single blob rather than structured notes -- the Story tab
/// is a place to type, so the only state worth modelling is the text and
/// when it was last saved.
class StoryDocument {
  final String projectId;
  final String body;
  final DateTime updatedAt;

  const StoryDocument({
    required this.projectId,
    required this.body,
    required this.updatedAt,
  });

  /// The starting point for a project that has never had a story page.
  factory StoryDocument.empty(String projectId) => StoryDocument(
        projectId: projectId,
        body: '',
        updatedAt: DateTime.fromMillisecondsSinceEpoch(0),
      );

  /// True before anything has ever been saved, so the tab can tell "never
  /// written" apart from "saved, then cleared".
  bool get isUnsaved => updatedAt.millisecondsSinceEpoch == 0;

  StoryDocument copyWith({String? body, DateTime? updatedAt}) => StoryDocument(
        projectId: projectId,
        body: body ?? this.body,
        updatedAt: updatedAt ?? this.updatedAt,
      );
}
