/// How a slide arranges its title, body, and image.
///
/// Every slide keeps all three fields regardless of layout, so switching
/// layout in the inspector is non-destructive -- a bullet list that becomes
/// an image slide still has its bullets when switched back.
enum PitchDeckSlideLayout {
  /// Opening slide: large centred title with the body as a subtitle.
  titleSlide,

  /// Heading with a paragraph beneath it.
  titleAndBody,

  /// Heading with each non-empty body line rendered as a bullet.
  bullets,

  /// Image filling the slide, with the title overlaid along the bottom.
  imageFull,

  /// Image on the left half, title and body on the right.
  imageAndText,

  /// Large centred pull quote, with the title used as attribution.
  quote,
}

extension PitchDeckSlideLayoutLabel on PitchDeckSlideLayout {
  String get label {
    switch (this) {
      case PitchDeckSlideLayout.titleSlide:
        return 'Title slide';
      case PitchDeckSlideLayout.titleAndBody:
        return 'Title and body';
      case PitchDeckSlideLayout.bullets:
        return 'Bullet list';
      case PitchDeckSlideLayout.imageFull:
        return 'Full-bleed image';
      case PitchDeckSlideLayout.imageAndText:
        return 'Image and text';
      case PitchDeckSlideLayout.quote:
        return 'Quote';
    }
  }

  /// Whether this layout renders [PitchDeckSlide.imagePath], so the
  /// inspector can show the image picker only where it does something.
  bool get usesImage =>
      this == PitchDeckSlideLayout.imageFull ||
      this == PitchDeckSlideLayout.imageAndText;
}

/// One slide of a project's pitch deck.
class PitchDeckSlide {
  final String id;
  final String projectId;
  final PitchDeckSlideLayout layout;
  final String title;

  /// Free text. Rendered as a paragraph, a subtitle, or -- for
  /// [PitchDeckSlideLayout.bullets] -- one bullet per non-empty line.
  final String body;

  /// Managed relative image path (see ImageStorageService), or null.
  final String? imagePath;

  /// Presenter-only notes. Carried into the PowerPoint export's notes
  /// pane and shown in present mode; never rendered on the slide itself.
  final String speakerNotes;

  final int orderIndex;
  final DateTime createdAt;
  final DateTime updatedAt;

  const PitchDeckSlide({
    required this.id,
    required this.projectId,
    this.layout = PitchDeckSlideLayout.titleAndBody,
    this.title = '',
    this.body = '',
    this.imagePath,
    this.speakerNotes = '',
    required this.orderIndex,
    required this.createdAt,
    required this.updatedAt,
  });

  /// Body split into bullet lines, blank lines dropped.
  List<String> get bulletLines => body
      .split('\n')
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .toList();

  PitchDeckSlide copyWith({
    String? id,
    PitchDeckSlideLayout? layout,
    String? title,
    String? body,
    String? imagePath,
    bool clearImagePath = false,
    String? speakerNotes,
    int? orderIndex,
    DateTime? updatedAt,
  }) {
    return PitchDeckSlide(
      id: id ?? this.id,
      projectId: projectId,
      layout: layout ?? this.layout,
      title: title ?? this.title,
      body: body ?? this.body,
      imagePath: clearImagePath ? null : (imagePath ?? this.imagePath),
      speakerNotes: speakerNotes ?? this.speakerNotes,
      orderIndex: orderIndex ?? this.orderIndex,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
