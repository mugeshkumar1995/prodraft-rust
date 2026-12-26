import 'package:flutter_test/flutter_test.dart';
import 'package:prodraft/features/pitch_deck/data/models/pitch_deck_slide.dart';
import 'package:prodraft/features/pitch_deck/services/pitch_deck_generator.dart';
import 'package:prodraft/features/storyboard/data/models/storyboard_panel.dart';

StoryboardPanel _panel(
  String id, {
  String? imagePath,
  String description = '',
  String sceneNumber = '1',
  String cameraDirection = '',
}) {
  final now = DateTime(2026, 8, 1);
  return StoryboardPanel(
    id: id,
    projectId: 'p1',
    sceneNumber: sceneNumber,
    imagePath: imagePath,
    description: description,
    cameraDirection: cameraDirection,
    orderIndex: 0,
    createdAt: now,
    updatedAt: now,
  );
}

void main() {
  group('PitchDeckGenerator', () {
    test('a bare project still gets a title slide and a closing ask', () {
      final slides = PitchDeckGenerator.build(const PitchDeckSeed(
        projectId: 'p1',
        projectName: 'The Three Hundred',
      ));

      expect(slides.first.layout, PitchDeckSlideLayout.titleSlide);
      expect(slides.first.title, 'The Three Hundred');
      expect(slides.last.title, 'The ask');
      // Nothing else to say yet, so no empty filler slides in between.
      expect(slides, hasLength(2));
    });

    test('the first story paragraph becomes the logline quote', () {
      final slides = PitchDeckGenerator.build(const PitchDeckSeed(
        projectId: 'p1',
        projectName: 'Film',
        storyBody: 'A projectionist keeps every reel she was told to burn.\n'
            '\n'
            'The second paragraph explains the world and its rules.',
      ));

      final quote = slides[1];
      expect(quote.layout, PitchDeckSlideLayout.quote);
      expect(quote.body,
          'A projectionist keeps every reel she was told to burn.');

      // Later paragraphs land as body slides with a derived heading.
      final body = slides.firstWhere(
          (slide) => slide.layout == PitchDeckSlideLayout.titleAndBody);
      expect(body.title, 'The second paragraph explains');
      expect(body.body, contains('the world and its rules'));
    });

    test('only storyboard panels with art become visual slides', () {
      final slides = PitchDeckGenerator.build(PitchDeckSeed(
        projectId: 'p1',
        projectName: 'Film',
        panels: [
          _panel('a', imagePath: 'images/a.png', description: 'Rain on glass'),
          _panel('b'),
          _panel('c', imagePath: ''),
          _panel('d', imagePath: 'images/d.png', sceneNumber: '4'),
        ],
      ));

      final visuals =
          slides.where((slide) => slide.layout.usesImage).toList();
      expect(visuals, hasLength(2));
      expect(visuals.first.layout, PitchDeckSlideLayout.imageAndText);
      expect(visuals.first.title, 'The look');
      expect(visuals.first.body, 'Rain on glass');
      // A panel with no description falls back to naming its scene.
      expect(visuals.last.layout, PitchDeckSlideLayout.imageFull);
      expect(visuals.last.title, 'Scene 4');
    });

    test('visual slides are capped so the deck stays a pitch', () {
      final slides = PitchDeckGenerator.build(PitchDeckSeed(
        projectId: 'p1',
        projectName: 'Film',
        panels: [
          for (var i = 0; i < 20; i++)
            _panel('panel$i', imagePath: 'images/$i.png'),
        ],
      ));

      expect(slides.where((slide) => slide.layout.usesImage),
          hasLength(PitchDeckGenerator.maxVisualSlides));
    });

    test('the scope slide only appears when there are numbers behind it', () {
      final without = PitchDeckGenerator.build(const PitchDeckSeed(
        projectId: 'p1',
        projectName: 'Film',
      ));
      expect(without.where((slide) => slide.title == 'Scope'), isEmpty);

      final with_ = PitchDeckGenerator.build(const PitchDeckSeed(
        projectId: 'p1',
        projectName: 'Film',
        sceneCount: 12,
        shotCount: 40,
        locationCount: 0,
      ));
      final scope = with_.firstWhere((slide) => slide.title == 'Scope');
      expect(scope.layout, PitchDeckSlideLayout.bullets);
      // Zero-valued facts are left out rather than shown as "0 locations".
      expect(scope.bulletLines, ['12 scenes', '40 planned shots']);
    });

    test('slides come back in a contiguous order ready to insert', () {
      final slides = PitchDeckGenerator.build(const PitchDeckSeed(
        projectId: 'p1',
        projectName: 'Film',
        description: 'A short film',
        storyBody: 'One.\n\nTwo.\n\nThree.',
        sceneCount: 3,
      ));

      for (var i = 0; i < slides.length; i++) {
        expect(slides[i].orderIndex, i);
        expect(slides[i].projectId, 'p1');
        // Ids are assigned by the repository on insert.
        expect(slides[i].id, isEmpty);
      }
    });
  });

  group('PitchDeckSlide', () {
    test('bulletLines drops blank lines and trims the rest', () {
      final slide = PitchDeckSlide(
        id: 'x',
        projectId: 'p1',
        layout: PitchDeckSlideLayout.bullets,
        body: '  one  \n\n\n two\n   \nthree',
        orderIndex: 0,
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );
      expect(slide.bulletLines, ['one', 'two', 'three']);
    });

    test('switching layout keeps text and image that layout does not use', () {
      final slide = PitchDeckSlide(
        id: 'x',
        projectId: 'p1',
        layout: PitchDeckSlideLayout.imageFull,
        title: 'Kept',
        body: 'Also kept',
        imagePath: 'images/a.png',
        orderIndex: 0,
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );

      final asBullets =
          slide.copyWith(layout: PitchDeckSlideLayout.bullets);
      expect(asBullets.imagePath, 'images/a.png');
      expect(asBullets.title, 'Kept');
      expect(asBullets.body, 'Also kept');

      // Clearing is explicit, so it never happens as a side effect.
      expect(asBullets.copyWith(clearImagePath: true).imagePath, isNull);
    });
  });
}
