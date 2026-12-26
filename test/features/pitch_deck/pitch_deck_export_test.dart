import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prodraft/core/services/image_storage_service.dart';
import 'package:prodraft/features/pitch_deck/data/models/pitch_deck_slide.dart';
import 'package:prodraft/features/pitch_deck/services/pitch_deck_html_exporter.dart';
import 'package:prodraft/features/pitch_deck/services/pitch_deck_pdf_exporter.dart';
import 'package:prodraft/features/pitch_deck/services/pitch_deck_pptx_exporter.dart';
import 'package:xml/xml.dart';

/// A 1x2 PNG, so the exporters have real image bytes (and a known aspect
/// ratio) to crop and embed.
final _pngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAACCAYAAACgL6qbAAAAEklEQVR4nGP8//'
  '8/AzJgYkAD5AsAAP//DBoBjwn8vjcAAAAASUVORK5CYII=',
);

PitchDeckSlide _slide(
  PitchDeckSlideLayout layout, {
  String title = '',
  String body = '',
  String? imagePath,
  String notes = '',
  int order = 0,
}) {
  final now = DateTime(2026, 8, 1);
  return PitchDeckSlide(
    id: 'slide-$order',
    projectId: 'project-1',
    layout: layout,
    title: title,
    body: body,
    imagePath: imagePath,
    speakerNotes: notes,
    orderIndex: order,
    createdAt: now,
    updatedAt: now,
  );
}

void main() {
  late Directory tempDir;
  late String imagePath;

  // rootBundle isn't touched by these exporters, but the pdf package wants
  // a binding for its font fallbacks.
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('prodraft_deck');
    ImageStorageService.instance.rootForTesting = tempDir;
    final file = File('${tempDir.path}/slide.png');
    await file.writeAsBytes(_pngBytes, flush: true);
    imagePath = 'slide.png';
  });

  tearDownAll(() async {
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {
      // Windows occasionally holds the handle briefly; harmless.
    }
  });

  /// One slide of every layout, so each export path is exercised.
  List<PitchDeckSlide> everyLayout() => [
        _slide(PitchDeckSlideLayout.titleSlide,
            title: 'The Three Hundred',
            body: 'A feature by <Mugesh> & co',
            notes: 'Open with the hook',
            order: 0),
        _slide(PitchDeckSlideLayout.quote,
            title: 'Anju', body: 'Tell me one true thing.', order: 1),
        _slide(PitchDeckSlideLayout.titleAndBody,
            title: 'Story', body: 'Line one\nLine two', order: 2),
        _slide(PitchDeckSlideLayout.bullets,
            title: 'Scope', body: '12 scenes\n40 shots\n\n3 locations',
            order: 3),
        _slide(PitchDeckSlideLayout.imageFull,
            title: 'The look', imagePath: imagePath, order: 4),
        _slide(PitchDeckSlideLayout.imageAndText,
            title: 'Tone',
            body: 'Handheld, available light',
            imagePath: imagePath,
            order: 5),
      ];

  group('PowerPoint export', () {
    late Archive archive;
    late Map<String, ArchiveFile> parts;

    setUpAll(() async {
      final bytes = await PitchDeckPptxExporter.build(
        projectName: 'The Three Hundred',
        slides: everyLayout(),
      );
      archive = ZipDecoder().decodeBytes(bytes);
      parts = {for (final file in archive.files) file.name: file};
    });

    test('produces a zip containing the required OOXML parts', () {
      expect(parts.keys, contains('[Content_Types].xml'));
      expect(parts.keys, contains('_rels/.rels'));
      expect(parts.keys, contains('ppt/presentation.xml'));
      expect(parts.keys, contains('ppt/slideMasters/slideMaster1.xml'));
      expect(parts.keys, contains('ppt/slideLayouts/slideLayout1.xml'));
      expect(parts.keys, contains('ppt/notesMasters/notesMaster1.xml'));
      expect(parts.keys, contains('ppt/theme/theme1.xml'));
      for (var i = 1; i <= 6; i++) {
        expect(parts.keys, contains('ppt/slides/slide$i.xml'));
        expect(parts.keys, contains('ppt/slides/_rels/slide$i.xml.rels'));
        expect(parts.keys, contains('ppt/notesSlides/notesSlide$i.xml'));
      }
    });

    test('every XML part is well-formed', () {
      for (final file in archive.files) {
        if (!file.name.endsWith('.xml') && !file.name.endsWith('.rels')) {
          continue;
        }
        final content = utf8.decode(file.content as List<int>);
        expect(
          () => XmlDocument.parse(content),
          returnsNormally,
          reason: '${file.name} is not well-formed XML',
        );
      }
    });

    test('every relationship target resolves to a part in the package', () {
      for (final file in archive.files) {
        if (!file.name.endsWith('.rels')) continue;
        final doc = XmlDocument.parse(utf8.decode(file.content as List<int>));
        // "a/b/_rels/c.xml.rels" describes the part "a/b/c.xml", so targets
        // resolve relative to "a/b".
        final base = file.name
            .replaceAll(RegExp(r'_rels/[^/]+$'), '')
            .replaceAll(RegExp(r'/$'), '');

        for (final rel in doc.findAllElements('Relationship')) {
          if (rel.getAttribute('TargetMode') == 'External') continue;
          final target = rel.getAttribute('Target')!;
          final resolved = _normalize(base.isEmpty ? target : '$base/$target');
          expect(
            parts.keys,
            contains(resolved),
            reason: '${file.name} points at missing part $resolved',
          );
        }
      }
    });

    test('every part declared in [Content_Types] exists', () {
      final doc = XmlDocument.parse(
          utf8.decode(parts['[Content_Types].xml']!.content as List<int>));
      for (final override in doc.findAllElements('Override')) {
        final partName = override.getAttribute('PartName')!.substring(1);
        expect(parts.keys, contains(partName),
            reason: 'declared but missing: $partName');
      }
      // And the reverse: every XML part is declared or covered by a Default.
      final declared = {
        for (final override in doc.findAllElements('Override'))
          override.getAttribute('PartName')!.substring(1),
      };
      for (final file in archive.files) {
        if (!file.name.endsWith('.xml') || file.name.contains('_rels/')) {
          continue;
        }
        if (file.name == '[Content_Types].xml') continue;
        expect(declared, contains(file.name),
            reason: '${file.name} has no content type');
      }
    });

    test('presentation lists one slide id per slide, in order', () {
      final doc = XmlDocument.parse(
          utf8.decode(parts['ppt/presentation.xml']!.content as List<int>));
      final ids = doc.findAllElements('p:sldId').toList();
      expect(ids, hasLength(6));
      for (var i = 0; i < ids.length; i++) {
        expect(ids[i].getAttribute('r:id'), 'rId${i + 3}');
      }
      final size = doc.findAllElements('p:sldSz').single;
      expect(size.getAttribute('cx'), '12192000');
      expect(size.getAttribute('cy'), '6858000');
    });

    test('slide text is escaped rather than injected as markup', () {
      final slide1 =
          utf8.decode(parts['ppt/slides/slide1.xml']!.content as List<int>);
      expect(slide1, contains('&lt;Mugesh&gt; &amp; co'));
      expect(slide1, isNot(contains('<Mugesh>')));
    });

    test('image slides embed the picture and crop it to the box', () {
      final rels = utf8.decode(
          parts['ppt/slides/_rels/slide5.xml.rels']!.content as List<int>);
      expect(rels, contains('../media/image1.png'));

      final slide5 =
          utf8.decode(parts['ppt/slides/slide5.xml']!.content as List<int>);
      expect(slide5, contains('<p:pic>'));
      expect(slide5, contains('r:embed="rId2"'));
      // The 1x2 source is far taller than the 16:9 box, so cover-fit has to
      // trim the top and bottom rather than stretch.
      expect(slide5, contains('<a:srcRect t='));
    });

    test('the same image is stored once and shared between slides', () {
      final media =
          parts.keys.where((name) => name.startsWith('ppt/media/')).toList();
      expect(media, hasLength(1));
    });

    test('speaker notes reach the notes slide', () {
      final notes = utf8
          .decode(parts['ppt/notesSlides/notesSlide1.xml']!.content as List<int>);
      expect(notes, contains('Open with the hook'));
    });
  });

  group('PDF export', () {
    test('renders one page per slide', () async {
      final bytes = await PitchDeckPdfExporter.build(
        projectName: 'The Three Hundred',
        slides: everyLayout(),
      );
      expect(_countPdfPages(bytes), 6);
      expect(bytes.lengthInBytes, greaterThan(0));
    });

    test('falls back to a real font for glyphs Helvetica lacks', () async {
      final bytes = await PitchDeckPdfExporter.build(
        projectName: 'Curly',
        slides: [
          // Curly quotes and an em dash are outside the standard PDF font
          // set, so these only survive if the bundled TTF is embedded.
          _slide(PitchDeckSlideLayout.titleAndBody,
              title: 'Anju’s kitchen', body: 'A pause — then rain.'),
        ],
      );
      final text = String.fromCharCodes(bytes);
      expect(text, contains('CourierPrime'),
          reason: 'the fallback font was not embedded');
    });

    test('an empty deck still produces a readable one-page PDF', () async {
      final bytes = await PitchDeckPdfExporter.build(
        projectName: 'Empty',
        slides: const [],
      );
      expect(_countPdfPages(bytes), 1);
    });
  });

  group('HTML export', () {
    test('is one self-contained file with a section per slide', () async {
      final html = await PitchDeckHtmlExporter.build(
        projectName: 'The Three Hundred',
        slides: everyLayout(),
      );
      expect('<section '.allMatches(html).length, 6);
      // Images inlined, nothing fetched from disk or network at view time.
      expect(html, contains('data:image/png;base64,'));
      expect(html, isNot(contains('src="slide.png"')));
      expect(html, isNot(contains('<script src=')));
      expect(html, isNot(contains('<link ')));
    });

    test('escapes slide text into the markup', () async {
      final html = await PitchDeckHtmlExporter.build(
        projectName: 'The Three Hundred',
        slides: everyLayout(),
      );
      expect(html, contains('&lt;Mugesh&gt; &amp; co'));
      expect(html, isNot(contains('<Mugesh>')));
    });

    test('bullets drop blank lines', () async {
      final html = await PitchDeckHtmlExporter.build(
        projectName: 'x',
        slides: [
          _slide(PitchDeckSlideLayout.bullets,
              title: 'Scope', body: 'one\n\n\ntwo'),
        ],
      );
      expect('<li>'.allMatches(html).length, 2);
    });
  });
}

/// Collapses `a/b/../c` so relationship targets can be compared with the
/// archive's flat part names.
String _normalize(String path) {
  final segments = <String>[];
  for (final segment in path.split('/')) {
    if (segment == '.' || segment.isEmpty) continue;
    if (segment == '..') {
      if (segments.isNotEmpty) segments.removeLast();
      continue;
    }
    segments.add(segment);
  }
  return segments.join('/');
}

int _countPdfPages(Uint8List bytes) {
  final text = String.fromCharCodes(bytes);
  return RegExp(r'/Type\s*/Page(?![a-zA-Z])').allMatches(text).length;
}
