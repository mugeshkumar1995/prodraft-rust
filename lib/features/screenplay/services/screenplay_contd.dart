import '../data/models/screenplay_element.dart';

/// One block reduced to what the (CONT'D) rule needs to see.
typedef ContdLine = ({ScreenplayElementType type, String text});

/// The screenplay convention for a character whose speech resumes after an
/// interruption: the second cue repeats the name with "(CONT'D)" appended,
///
///     HERO 1
///     Dialogue.
///
///     He crosses the room.
///
///     HERO 1 (CONT'D)
///     More dialogue.
///
/// so a reader knows the same person is still talking. The mark is dropped
/// again the moment it stops being true -- another character speaks in
/// between, a new scene starts, or the cue is renamed -- which is why the
/// editor derives every mark from the script rather than trusting what is
/// already typed.
///
/// Pure logic, free of widget/state dependencies so it's directly
/// unit-testable; the editor applies [corrections] to its text controllers.
class ScreenplayContd {
  ScreenplayContd._();

  static const marker = "(CONT'D)";

  /// A trailing continuation mark in the spellings writers actually type --
  /// "(CONT'D)", "(CONTD)", "(cont'd.)", curly apostrophe included.
  static final _contdSuffix = RegExp(
    r"""\s*\(\s*CONT[’']?\s*D\.?\s*\)\s*$""",
    caseSensitive: false,
  );

  /// Any trailing parenthetical, e.g. the "(V.O.)" of "SARAH (V.O.)".
  static final _parentheticalSuffix = RegExp(r'\s*\([^)]*\)\s*$');

  /// The cue with its continuation mark (if any) removed.
  static String strip(String cue) => cue.replaceFirst(_contdSuffix, '');

  /// The cue carrying exactly one continuation mark, in the canonical
  /// spelling and after any other extension: "SARAH (V.O.)" becomes
  /// "SARAH (V.O.) (CONT'D)".
  static String apply(String cue) {
    final base = strip(cue).trimRight();
    return base.isEmpty ? base : '$base $marker';
  }

  /// The speaking character in a cue line -- the name with every extension
  /// ("(V.O.)", "(CONT'D)", ...) peeled off and upper-cased for comparison,
  /// or null when nothing is left, as while a fresh cue is still empty.
  static String? speaker(String cue) {
    var text = cue.trim();
    // Loop: a cue can carry more than one extension at once.
    while (true) {
      final stripped = text.replaceFirst(_parentheticalSuffix, '').trim();
      if (stripped == text) {
        break;
      }
      text = stripped;
    }
    return text.isEmpty ? null : text.toUpperCase();
  }

  /// Whether the cue at [index] resumes the speech of the character who
  /// spoke last -- true only while nothing has intervened but the same
  /// character's own dialogue, parentheticals, and action. Another
  /// character's cue ends the continuation, and so does a scene heading or
  /// transition, since a new scene starts the conversation over.
  static bool continuesSpeaker(List<ContdLine> lines, int index) {
    if (index < 0 || index >= lines.length) {
      return false;
    }
    final line = lines[index];
    if (line.type != ScreenplayElementType.character) {
      return false;
    }
    final name = speaker(line.text);
    if (name == null) {
      return false;
    }
    for (var i = index - 1; i >= 0; i--) {
      final previous = lines[i];
      if (previous.type == ScreenplayElementType.sceneHeading ||
          previous.type == ScreenplayElementType.transition) {
        return false;
      }
      if (previous.type == ScreenplayElementType.character) {
        return speaker(previous.text) == name;
      }
    }
    return false;
  }

  /// The character cues in [lines] whose text is out of step with the rule,
  /// as block index -> corrected text. Cues that are already right (and
  /// every non-cue line) are left out, so an empty result means the script
  /// needs no rewriting at all.
  static Map<int, String> corrections(List<ContdLine> lines) {
    final result = <int, String>{};
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (line.type != ScreenplayElementType.character) {
        continue;
      }
      // An empty cue is one the writer is still starting; marking it would
      // put "(CONT'D)" where the name has yet to be typed.
      if (speaker(line.text) == null) {
        continue;
      }
      final corrected =
          continuesSpeaker(lines, i) ? apply(line.text) : strip(line.text);
      if (corrected != line.text) {
        result[i] = corrected;
      }
    }
    return result;
  }
}
