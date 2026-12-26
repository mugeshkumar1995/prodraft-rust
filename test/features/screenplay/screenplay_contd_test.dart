import 'package:flutter_test/flutter_test.dart';
import 'package:prodraft/features/screenplay/data/models/screenplay_element.dart';
import 'package:prodraft/features/screenplay/services/screenplay_contd.dart';

ContdLine _heading(String text) =>
    (type: ScreenplayElementType.sceneHeading, text: text);
ContdLine _action(String text) =>
    (type: ScreenplayElementType.action, text: text);
ContdLine _cue(String text) =>
    (type: ScreenplayElementType.character, text: text);
ContdLine _dialogue(String text) =>
    (type: ScreenplayElementType.dialogue, text: text);
ContdLine _parenthetical(String text) =>
    (type: ScreenplayElementType.parenthetical, text: text);
ContdLine _transition(String text) =>
    (type: ScreenplayElementType.transition, text: text);

void main() {
  group('speaker', () {
    test('peels off every extension a cue can stack', () {
      expect(ScreenplayContd.speaker('HERO 1'), 'HERO 1');
      expect(ScreenplayContd.speaker("HERO 1 (CONT'D)"), 'HERO 1');
      expect(ScreenplayContd.speaker('SARAH (V.O.)'), 'SARAH');
      expect(ScreenplayContd.speaker("SARAH (V.O.) (CONT'D)"), 'SARAH');
    });

    test('is null when there is no name yet', () {
      expect(ScreenplayContd.speaker(''), isNull);
      expect(ScreenplayContd.speaker('   '), isNull);
      expect(ScreenplayContd.speaker("(CONT'D)"), isNull);
    });
  });

  group('strip / apply', () {
    test('strip removes the mark in the spellings writers type', () {
      expect(ScreenplayContd.strip("HERO 1 (CONT'D)"), 'HERO 1');
      expect(ScreenplayContd.strip('HERO 1 (CONTD)'), 'HERO 1');
      expect(ScreenplayContd.strip("HERO 1 (cont'd.)"), 'HERO 1');
      expect(ScreenplayContd.strip('HERO 1 (CONT’D)'), 'HERO 1');
    });

    test('strip leaves other extensions alone', () {
      expect(ScreenplayContd.strip('SARAH (V.O.)'), 'SARAH (V.O.)');
      expect(ScreenplayContd.strip("SARAH (V.O.) (CONT'D)"), 'SARAH (V.O.)');
    });

    test('apply adds exactly one mark, after any other extension', () {
      expect(ScreenplayContd.apply('HERO 1'), "HERO 1 (CONT'D)");
      expect(ScreenplayContd.apply("HERO 1 (CONT'D)"), "HERO 1 (CONT'D)");
      expect(ScreenplayContd.apply('HERO 1 (cont’d)'), "HERO 1 (CONT'D)");
      expect(ScreenplayContd.apply('SARAH (O.S.)'), "SARAH (O.S.) (CONT'D)");
    });
  });

  group('corrections', () {
    test('marks a cue whose speech resumes after action', () {
      final lines = [
        _heading('INT. ROOM - DAY'),
        _cue('HERO 1'),
        _dialogue('dialogue'),
        _action('He crosses the room.'),
        _cue('HERO 1'),
        _dialogue('More dialogue.'),
      ];
      expect(ScreenplayContd.corrections(lines), {4: "HERO 1 (CONT'D)"});
    });

    test('marks back-to-back cues for the same character', () {
      final lines = [
        _cue('HERO 1'),
        _dialogue('dialogue'),
        _cue('HERO 1'),
      ];
      expect(ScreenplayContd.corrections(lines), {2: "HERO 1 (CONT'D)"});
    });

    test('leaves a different speaker unmarked', () {
      final lines = [
        _cue('HERO 1'),
        _dialogue('dialogue'),
        _cue('SARAH'),
        _dialogue('reply'),
        _cue('HERO 1'),
      ];
      expect(ScreenplayContd.corrections(lines), isEmpty);
    });

    test('a scene heading or transition starts over', () {
      expect(
        ScreenplayContd.corrections([
          _cue('HERO 1'),
          _dialogue('dialogue'),
          _heading('INT. HALL - NIGHT'),
          _cue('HERO 1'),
        ]),
        isEmpty,
      );
      expect(
        ScreenplayContd.corrections([
          _cue('HERO 1'),
          _dialogue('dialogue'),
          _transition('CUT TO:'),
          _cue('HERO 1'),
        ]),
        isEmpty,
      );
    });

    test('the speaker survives a parenthetical between the cues', () {
      final lines = [
        _cue('HERO 1'),
        _parenthetical('(beat)'),
        _dialogue('dialogue'),
        _action('He waits.'),
        _cue('HERO 1'),
      ];
      expect(ScreenplayContd.corrections(lines), {4: "HERO 1 (CONT'D)"});
    });

    test('extensions do not split a character in two', () {
      final lines = [
        _cue('SARAH'),
        _dialogue('dialogue'),
        _action('She turns away.'),
        _cue('SARAH (V.O.)'),
      ];
      expect(
          ScreenplayContd.corrections(lines), {3: "SARAH (V.O.) (CONT'D)"});
    });

    test('removes a mark that is no longer true', () {
      final lines = [
        _cue('HERO 1'),
        _dialogue('dialogue'),
        _cue('SARAH'),
        _dialogue('reply'),
        _cue("HERO 1 (CONT'D)"),
      ];
      expect(ScreenplayContd.corrections(lines), {4: 'HERO 1'});
    });

    test('removes a mark left stranded by a new scene', () {
      final lines = [
        _cue('HERO 1'),
        _dialogue('dialogue'),
        _heading('EXT. STREET - DAY'),
        _cue("HERO 1 (CONT'D)"),
      ];
      expect(ScreenplayContd.corrections(lines), {3: 'HERO 1'});
    });

    test('normalises a hand-typed mark that is otherwise correct', () {
      final lines = [
        _cue('HERO 1'),
        _dialogue('dialogue'),
        _action('He waits.'),
        _cue('HERO 1 (CONTD)'),
      ];
      expect(ScreenplayContd.corrections(lines), {3: "HERO 1 (CONT'D)"});
    });

    test('an empty cue in progress is left alone', () {
      final lines = [
        _cue('HERO 1'),
        _dialogue('dialogue'),
        _action('He waits.'),
        _cue(''),
      ];
      expect(ScreenplayContd.corrections(lines), isEmpty);
    });

    test('a correct script needs no rewriting', () {
      final lines = [
        _heading('INT. ROOM - DAY'),
        _cue('HERO 1'),
        _dialogue('dialogue'),
        _action('He crosses the room.'),
        _cue("HERO 1 (CONT'D)"),
        _dialogue('More dialogue.'),
      ];
      expect(ScreenplayContd.corrections(lines), isEmpty);
    });
  });
}
