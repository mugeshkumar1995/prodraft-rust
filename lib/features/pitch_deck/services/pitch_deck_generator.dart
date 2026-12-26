import '../../storyboard/data/models/storyboard_panel.dart';
import '../data/models/pitch_deck_slide.dart';

/// Project facts the starter deck is built from. Passed in as plain values
/// rather than read from providers so the generator stays a pure function
/// and can be unit-tested without a database.
class PitchDeckSeed {
  final String projectId;
  final String projectName;

  /// The project description, used as the title slide's subtitle.
  final String description;

  /// The Story tab's free text. Its first paragraph becomes the logline;
  /// remaining paragraphs become body slides.
  final String storyBody;

  /// Storyboard panels with images, in board order -- the visual slides.
  final List<StoryboardPanel> panels;

  final int sceneCount;
  final int shotCount;
  final int locationCount;

  const PitchDeckSeed({
    required this.projectId,
    required this.projectName,
    this.description = '',
    this.storyBody = '',
    this.panels = const [],
    this.sceneCount = 0,
    this.shotCount = 0,
    this.locationCount = 0,
  });
}

/// Builds a first-draft pitch deck from what the project already contains.
///
/// The point is a deck that is immediately editable rather than one that is
/// correct -- every slide here is a starting point the user is expected to
/// rewrite, so sections with no underlying data are skipped entirely
/// instead of being emitted as empty placeholders.
class PitchDeckGenerator {
  /// How many storyboard panels become visual slides. Beyond this a deck
  /// stops being a pitch and starts being the storyboard again.
  static const maxVisualSlides = 6;

  static List<PitchDeckSlide> build(PitchDeckSeed seed) {
    final now = DateTime.now();
    final slides = <PitchDeckSlide>[];

    void add(
      PitchDeckSlideLayout layout, {
      String title = '',
      String body = '',
      String? imagePath,
      String speakerNotes = '',
    }) {
      slides.add(PitchDeckSlide(
        id: '',
        projectId: seed.projectId,
        layout: layout,
        title: title,
        body: body,
        imagePath: imagePath,
        speakerNotes: speakerNotes,
        orderIndex: slides.length,
        createdAt: now,
        updatedAt: now,
      ));
    }

    final paragraphs = _paragraphs(seed.storyBody);
    final logline = paragraphs.isNotEmpty ? paragraphs.first : '';

    // 1. Title.
    add(
      PitchDeckSlideLayout.titleSlide,
      title: seed.projectName,
      body: seed.description.trim(),
      speakerNotes: 'Open with the one-line hook, then your name and role.',
    );

    // 2. Logline, as a pull quote -- the slide a pitch lives or dies on.
    if (logline.isNotEmpty) {
      add(
        PitchDeckSlideLayout.quote,
        title: seed.projectName,
        body: logline,
        speakerNotes: 'Say this out loud before the audience reads it.',
      );
    }

    // 3. Remaining story paragraphs as body slides, so what's already
    //    written in the Story tab lands in the deck rather than being
    //    retyped.
    for (final paragraph in paragraphs.skip(1).take(3)) {
      add(
        PitchDeckSlideLayout.titleAndBody,
        title: _headingFor(paragraph),
        body: paragraph,
      );
    }

    // 4. Visual look, from storyboard panels that actually have art.
    final visuals =
        seed.panels.where((panel) => (panel.imagePath ?? '').isNotEmpty);
    var isFirstVisual = true;
    for (final panel in visuals.take(maxVisualSlides)) {
      final caption = panel.description.trim().isNotEmpty
          ? panel.description.trim()
          : 'Scene ${panel.sceneNumber}';
      add(
        isFirstVisual
            ? PitchDeckSlideLayout.imageAndText
            : PitchDeckSlideLayout.imageFull,
        title: isFirstVisual ? 'The look' : caption,
        body: isFirstVisual ? caption : '',
        imagePath: panel.imagePath,
        speakerNotes: panel.cameraDirection.trim(),
      );
      isFirstVisual = false;
    }

    // 5. Scope, only when there are real numbers behind it.
    final scope = <String>[
      if (seed.sceneCount > 0) '${seed.sceneCount} scenes',
      if (seed.shotCount > 0) '${seed.shotCount} planned shots',
      if (seed.locationCount > 0) '${seed.locationCount} locations',
    ];
    if (scope.isNotEmpty) {
      add(
        PitchDeckSlideLayout.bullets,
        title: 'Scope',
        body: scope.join('\n'),
        speakerNotes: 'Numbers come from the shot list and locations tabs.',
      );
    }

    // 6. Closing ask -- deliberately blank prompts, since only the user
    //    knows what they are asking for.
    add(
      PitchDeckSlideLayout.bullets,
      title: 'The ask',
      body: 'What we need\nWhat you get\nNext step',
      speakerNotes: 'Replace these with the specific ask before pitching.',
    );

    return slides;
  }

  /// Splits free text into trimmed paragraphs on blank lines.
  static List<String> _paragraphs(String text) => text
      .split(RegExp(r'\n\s*\n'))
      .map((paragraph) => paragraph.trim())
      .where((paragraph) => paragraph.isNotEmpty)
      .toList();

  /// A short heading derived from a paragraph's first few words, so
  /// generated body slides aren't all called "Story".
  static String _headingFor(String paragraph) {
    final words = paragraph.split(RegExp(r'\s+')).take(4).join(' ');
    final trimmed = words.replaceAll(RegExp(r'[.,;:!?]+$'), '');
    return trimmed.isEmpty ? 'Story' : trimmed;
  }
}
