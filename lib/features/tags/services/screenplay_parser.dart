import 'dart:io';

import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../../../core/native/engine.dart';
import '../../../src/rust/api.dart' as rust;
import '../../screenplay/data/models/screenplay_element.dart';

/// Locations, character names, and prop candidates pulled out of a
/// screenplay PDF.
class ScreenplayParseResult {
  final List<String> locations;
  final List<String> characters;

  /// Suggested props -- words/phrases screenwriters conventionally
  /// CAPITALIZE on first mention within an action line to flag a significant
  /// object (e.g. "He picks up the REVOLVER."). Unlike [locations] and
  /// [characters], there's no strict screenplay formatting rule for this, so
  /// treat these as suggestions to review rather than a guaranteed list.
  final List<String> props;

  const ScreenplayParseResult({
    required this.locations,
    required this.characters,
    required this.props,
  });
}

/// Extracts scene locations and character names from a screenplay PDF.
///
/// Feeds the "Autofill from Screenplay" button in the Lists & Settings tab,
/// which adds whatever this finds straight into the project's master
/// Cast/Location value lists.
class ScreenplayParser {
  ScreenplayParser._();

  /// Same heading shape as the Schedule feature's scene-heading detector
  /// (see `schedule/data/repository.dart` `_headingPattern`), extended to
  /// capture the location phrase between INT/EXT and the trailing
  /// DAY/NIGHT/etc. marker.
  static final _headingPattern = RegExp(
    r'^\s*(?:INT|EXT|INT\.?/EXT|I/E)\.?\s*[./]?\s*([A-Z0-9 ,\x27&-]+?)\s*[-–]\s*'
    r'(?:DAY|NIGHT|DAWN|DUSK|CONTINUOUS|LATER|MORNING|EVENING|SUNSET|SUNRISE)\b',
    caseSensitive: false,
  );

  /// Lines that look like a character cue but aren't (transitions, etc).
  static final _nonCharacterKeywords = {
    'CUT TO',
    'FADE IN',
    'FADE OUT',
    'FADE TO BLACK',
    'DISSOLVE TO',
    'SMASH CUT TO',
    'MATCH CUT TO',
    'THE END',
    'END OF',
    'CONTINUED',
  };

  /// A character-cue line ends with an optional parenthetical like
  /// "(V.O.)", "(O.S.)", or "(CONT'D)".
  static final _parentheticalSuffix = RegExp(r'\s*\([^)]*\)\s*$');

  /// A run of 1-3 all-caps words embedded inside an otherwise mixed-case
  /// line -- the screenwriting convention for flagging a significant prop
  /// on first mention (e.g. "He picks up the REVOLVER.").
  static final _embeddedCapsPattern = RegExp(
    r'\b[A-Z][A-Z0-9]+(?:[ -][A-Z][A-Z0-9]+){0,2}\b',
  );

  /// Common capitalized words/abbreviations that aren't props.
  static final _nonPropWords = {
    'OK',
    'TV',
    'ID',
    'ATM',
    'DVD',
    'CD',
    'PHD',
    'FBI',
    'CIA',
    'US',
    'UK',
    'CEO',
    'INT',
    'EXT',
    'V.O',
    'O.S',
    "CONT'D",
    'INSERT',
    'INTERCUT',
    'BEAT',
    'SUPER',
    'TITLE',
    'MONTAGE',
    'FLASHBACK',
  };

  /// Extracts the location phrase from a single scene-heading line (e.g.
  /// "INT. COFFEE SHOP - DAY" -> "COFFEE SHOP"), or null if nothing's left
  /// once the INT/EXT prefix and DAY/NIGHT suffix are stripped. Shared with
  /// the in-app screenplay editor's live Cast/Location/Props sync, which
  /// already knows a line is a scene heading and just needs it parsed --
  /// unlike [parseText], which has to find headings within arbitrary text.
  static String? locationFromHeading(String heading) {
    var text = heading.trim().replaceFirst(_headingLinePrefix, '');
    text = text.replaceFirst(_headingLineSuffix, '').trim();
    return text.isEmpty ? null : text.toUpperCase();
  }

  /// Extracts the plain name from a single character-cue line (e.g.
  /// "SARAH (V.O.)" -> "SARAH"), or null if nothing's left. Strips
  /// repeatedly, since a cue can stack extensions -- "SARAH (V.O.)
  /// (CONT'D)" is one name, not a second character. See
  /// [locationFromHeading].
  static String? characterFromCue(String cue) {
    var text = cue.trim();
    while (true) {
      final stripped = text.replaceFirst(_parentheticalSuffix, '').trim();
      if (stripped == text) {
        break;
      }
      text = stripped;
    }
    return text.isEmpty ? null : text.toUpperCase();
  }

  /// Suggested prop candidates from a single mixed-case action line -- see
  /// [ScreenplayParseResult.props] for the convention. See
  /// [locationFromHeading].
  static Iterable<String> propsFrom(String actionLine) => _propsFrom(actionLine);

  static final _headingLinePrefix = RegExp(
    r'^\s*(?:INT|EXT|EST|I/E|INT/EXT)\.?\s*[./]?\s*',
    caseSensitive: false,
  );
  static final _headingLineSuffix = RegExp(
    r'\s*[-–]\s*(?:DAY|NIGHT|DAWN|DUSK|CONTINUOUS|LATER|MORNING|EVENING|SUNSET|SUNRISE)\b.*$',
    caseSensitive: false,
  );

  static Future<ScreenplayParseResult> parseFile(String absolutePdfPath) async {
    final bytes = await File(absolutePdfPath).readAsBytes();
    final document = PdfDocument(inputBytes: bytes);
    try {
      final text = PdfTextExtractor(document).extractText();
      return breakdown(text);
    } finally {
      document.dispose();
    }
  }

  static ScreenplayParseResult _result(rust.Breakdown result) =>
      ScreenplayParseResult(
        locations: result.locations,
        characters: result.characters,
        props: result.props,
      );

  static Future<ScreenplayParseResult> breakdown(String text) async {
    if (await nativeReady) {
      return _result(await rust.parseScreenplay(text: text));
    }
    return parseText(text);
  }

  /// Typed editor blocks use different rules from text extracted from a PDF.
  static Future<ScreenplayParseResult> breakdownElements(
      List<ScreenplayElement> elements) async {
    final headings = <String>[];
    final cues = <String>[];
    final actions = <String>[];
    for (final element in elements) {
      switch (element.type) {
        case ScreenplayElementType.sceneHeading:
          headings.add(element.content);
        case ScreenplayElementType.character:
          cues.add(element.content);
        case ScreenplayElementType.action:
          actions.add(element.content);
        default:
          break;
      }
    }
    if (await nativeReady) {
      return _result(await rust.parseBlocks(
        headings: headings,
        cues: cues,
        actions: actions,
      ));
    }
    return ScreenplayParseResult(
      locations: headings
          .map(locationFromHeading)
          .whereType<String>()
          .toSet()
          .toList(),
      characters:
          cues.map(characterFromCue).whereType<String>().toSet().toList(),
      props: actions.expand(propsFrom).toSet().toList(),
    );
  }

  static ScreenplayParseResult parseText(String text) {
    final lines = text.split(RegExp(r'\r?\n'));

    final locations = <String>[];
    final seenLocations = <String>{};
    final characters = <String>[];
    final seenCharacters = <String>{};
    final props = <String>[];
    final seenProps = <String>{};

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;

      final headingMatch = _headingPattern.firstMatch(line);
      if (headingMatch != null) {
        final location = headingMatch.group(1)!.trim().toUpperCase();
        if (location.isNotEmpty && seenLocations.add(location)) {
          locations.add(location);
        }
        continue;
      }

      final character = _characterCueFrom(line);
      if (character != null) {
        if (seenCharacters.add(character)) {
          characters.add(character);
        }
        continue;
      }

      // Only mixed-case lines (action/dialogue) can contain an embedded
      // prop mention -- an entire all-caps line is a character cue or
      // transition, not an action line with a flagged prop.
      if (line.toUpperCase() != line) {
        for (final name in _propsFrom(line)) {
          if (seenProps.add(name)) props.add(name);
        }
      }
    }

    return ScreenplayParseResult(
      locations: locations,
      characters: characters,
      props: props,
    );
  }

  static Iterable<String> _propsFrom(String line) sync* {
    for (final match in _embeddedCapsPattern.allMatches(line)) {
      final candidate = match.group(0)!.trim();
      if (candidate.length < 2) continue;
      if (_nonPropWords.contains(candidate)) continue;
      if (_nonCharacterKeywords.any((kw) => candidate.contains(kw))) continue;
      yield candidate;
    }
  }

  static String? _characterCueFrom(String line) {
    if (line.length > 35) return null;

    final withoutParenthetical = line.replaceAll(_parentheticalSuffix, '').trim();
    if (withoutParenthetical.isEmpty) return null;

    // Must be all-caps letters/numbers/spaces/punctuation typical of a name.
    if (!RegExp(r"^[A-Z0-9 .'&-]+$").hasMatch(withoutParenthetical)) return null;
    // Must contain at least one letter (excludes stray numbers/punctuation lines).
    if (!RegExp(r'[A-Z]').hasMatch(withoutParenthetical)) return null;

    if (_nonCharacterKeywords.any((kw) => withoutParenthetical.contains(kw))) {
      return null;
    }
    if (_headingPattern.hasMatch(line)) return null;
    if (RegExp(r'^(INT|EXT|I/E)\b', caseSensitive: false).hasMatch(line)) {
      return null;
    }

    return withoutParenthetical;
  }
}
