/// The screenplay written in-app for a project (one per project), holding
/// the title page fields shown on the PDF title page; the text itself lives
/// in `ScreenplayElement` rows keyed by [id].
class ScreenplayDocument {
  final String id;
  final String projectId;
  final String title;
  final String author;
  final int copyrightYear;
  final DateTime createdAt;
  final DateTime updatedAt;

  const ScreenplayDocument({
    required this.id,
    required this.projectId,
    required this.title,
    this.author = '',
    required this.copyrightYear,
    required this.createdAt,
    required this.updatedAt,
  });

  ScreenplayDocument copyWith({
    String? id,
    String? projectId,
    String? title,
    String? author,
    int? copyrightYear,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return ScreenplayDocument(
      id: id ?? this.id,
      projectId: projectId ?? this.projectId,
      title: title ?? this.title,
      author: author ?? this.author,
      copyrightYear: copyrightYear ?? this.copyrightYear,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
