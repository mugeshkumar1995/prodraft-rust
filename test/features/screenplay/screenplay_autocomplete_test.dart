import 'package:flutter_test/flutter_test.dart';
import 'package:prodraft/features/screenplay/services/screenplay_autocomplete.dart';

void main() {
  group('filterOptions', () {
    test('empty query returns candidates up to the limit', () {
      expect(
        ScreenplayAutocomplete.filterOptions(['A', 'B', 'C'], ''),
        ['A', 'B', 'C'],
      );
      expect(
        ScreenplayAutocomplete.filterOptions(
            ['1', '2', '3', '4', '5', '6', '7'], ''),
        hasLength(6),
      );
    });

    test('is case-insensitive and ranks prefix matches above contains', () {
      final options = ScreenplayAutocomplete.filterOptions(
        ['WORKSHOP', 'COFFEE SHOP', 'SHOPPING MALL'],
        'shop',
      );
      expect(options, ['SHOPPING MALL', 'WORKSHOP', 'COFFEE SHOP']);
    });

    test('drops an exact match -- nothing left to complete', () {
      expect(
        ScreenplayAutocomplete.filterOptions(
            ['CUT TO:', 'SMASH CUT TO:'], 'CUT TO:'),
        ['SMASH CUT TO:'],
      );
      expect(ScreenplayAutocomplete.filterOptions(['DAY'], 'DAY'), isEmpty);
    });
  });

  group('sceneHeading: prefix phase', () {
    test('empty heading offers all INT/EXT prefixes from offset 0', () {
      final result = ScreenplayAutocomplete.sceneHeading('', []);
      expect(result, isNotNull);
      expect(result!.replaceStart, 0);
      expect(result.options, ScreenplayAutocomplete.headingPrefixes);
    });

    test('"I" filters to the I-prefixes, case-insensitively', () {
      final result = ScreenplayAutocomplete.sceneHeading('i', []);
      expect(result!.options, ['INT./EXT.', 'INT.', 'I/E.']);
    });

    test('"INT./" still completes to INT./EXT. instead of dead-ending', () {
      final result = ScreenplayAutocomplete.sceneHeading('INT./', []);
      expect(result, isNotNull);
      expect(result!.options, contains('INT./EXT.'));
    });

    test('"INT." offers the longer prefix alongside locations', () {
      final result =
          ScreenplayAutocomplete.sceneHeading('INT.', ['COFFEE SHOP']);
      expect(result!.options, ['INT./EXT.', 'COFFEE SHOP']);
    });
  });

  group('sceneHeading: location phase', () {
    test('after a complete prefix, offers locations from after the prefix',
        () {
      final result = ScreenplayAutocomplete.sceneHeading(
          'INT. ', ['COFFEE SHOP', 'WAREHOUSE']);
      expect(result!.replaceStart, 5);
      expect(result.options, ['COFFEE SHOP', 'WAREHOUSE']);
    });

    test('filters locations by the typed fragment', () {
      final result = ScreenplayAutocomplete.sceneHeading(
          'INT. COF', ['COFFEE SHOP', 'WAREHOUSE']);
      expect(result!.options, ['COFFEE SHOP']);
    });

    test('contains-matching finds locations by inner words', () {
      final result =
          ScreenplayAutocomplete.sceneHeading('INT. SHOP', ['COFFEE SHOP']);
      expect(result!.options, ['COFFEE SHOP']);
    });

    test('a fully typed heading location yields no suggestions', () {
      expect(
        ScreenplayAutocomplete.sceneHeading('INT. COFFEE SHOP', ['COFFEE SHOP']),
        isNull,
      );
    });

    test('hyphen inside a location word does not start the day/night phase',
        () {
      final result = ScreenplayAutocomplete.sceneHeading(
          'INT. DRIVE-IN', ['DRIVE-IN THEATER']);
      expect(result!.options, ['DRIVE-IN THEATER']);
    });
  });

  group('sceneHeading: day/night phase', () {
    test('a spaced dash switches to time-of-day suggestions', () {
      final result =
          ScreenplayAutocomplete.sceneHeading('INT. COFFEE SHOP - ', []);
      expect(result!.replaceStart, 'INT. COFFEE SHOP - '.length);
      expect(result.options.first, 'DAY');
    });

    test('a dash just typed (no trailing space yet) already counts', () {
      final result =
          ScreenplayAutocomplete.sceneHeading('INT. COFFEE SHOP -', []);
      expect(result, isNotNull);
      expect(result!.options, contains('NIGHT'));
    });

    test('filters by the typed fragment', () {
      final result =
          ScreenplayAutocomplete.sceneHeading('INT. COFFEE SHOP - D', []);
      expect(result!.options, ['DAY', 'DAWN', 'DUSK']);
    });

    test('multi-part locations key off the last spaced dash', () {
      final result = ScreenplayAutocomplete.sceneHeading(
          'INT. HOUSE - UPSTAIRS - N', []);
      expect(result!.options, ['NIGHT']);
      expect(result.replaceStart, 'INT. HOUSE - UPSTAIRS - '.length);
    });
  });

  group('headingPrefixEnd', () {
    test('returns the offset after a complete prefix and trailing spaces', () {
      expect(ScreenplayAutocomplete.headingPrefixEnd('INT. '), 5);
      expect(ScreenplayAutocomplete.headingPrefixEnd('EXT.HOUSE'), 4);
      expect(ScreenplayAutocomplete.headingPrefixEnd('INT./EXT. X'), 10);
    });

    test('returns null while the prefix is incomplete', () {
      expect(ScreenplayAutocomplete.headingPrefixEnd('IN'), isNull);
      expect(ScreenplayAutocomplete.headingPrefixEnd(''), isNull);
    });
  });

  group('character', () {
    test('replaces from offset 0 with matching names', () {
      final result =
          ScreenplayAutocomplete.character('B', ['ALICE', 'BOB', 'CHARLIE']);
      expect(result!.replaceStart, 0);
      expect(result.options, ['BOB']);
    });

    test('empty text offers the whole ranked list', () {
      final result =
          ScreenplayAutocomplete.character('', ['ALICE', 'BOB', 'CHARLIE']);
      expect(result!.options, ['ALICE', 'BOB', 'CHARLIE']);
    });
  });

  group('rankCharacters', () {
    test('no preceding cues keeps candidate order', () {
      expect(
        ScreenplayAutocomplete.rankCharacters(['ALICE', 'BOB', 'CHARLIE'], []),
        ['ALICE', 'BOB', 'CHARLIE'],
      );
    });

    test('the ping-pong partner outranks whoever just spoke', () {
      // BOB spoke last, so ALICE (the other half of the conversation) is
      // the likeliest next cue.
      expect(
        ScreenplayAutocomplete.rankCharacters(
            ['ALICE', 'BOB', 'CHARLIE'], ['ALICE', 'BOB']),
        ['ALICE', 'BOB', 'CHARLIE'],
      );
      expect(
        ScreenplayAutocomplete.rankCharacters(
            ['ALICE', 'BOB', 'CHARLIE'], ['BOB', 'ALICE']),
        ['BOB', 'ALICE', 'CHARLIE'],
      );
    });

    test('recent speakers rank above never-used cast members', () {
      expect(
        ScreenplayAutocomplete.rankCharacters(
            ['ALICE', 'BOB', 'CHARLIE', 'DANA'], ['CHARLIE', 'DANA', 'CHARLIE']),
        ['DANA', 'CHARLIE', 'ALICE', 'BOB'],
      );
    });

    test('cue casing maps back to the candidate spelling', () {
      expect(
        ScreenplayAutocomplete.rankCharacters(['Alice', 'Bob'], ['ALICE']),
        ['Alice', 'Bob'],
      );
    });
  });

  group('transition and parenthetical', () {
    test('transition suggests by prefix and contains', () {
      expect(
        ScreenplayAutocomplete.transition('C')!.options.first,
        'CUT TO:',
      );
      expect(
        ScreenplayAutocomplete.transition('FADE')!.options,
        ['FADE OUT.', 'FADE TO BLACK.'],
      );
    });

    test('parenthetical matches without requiring the opening paren', () {
      expect(
        ScreenplayAutocomplete.parenthetical('(V')!.options,
        ['(V.O.)'],
      );
      expect(
        ScreenplayAutocomplete.parenthetical('beat')!.options,
        ['(beat)'],
      );
    });

    test('a fully typed transition only offers its longer variants', () {
      expect(
        ScreenplayAutocomplete.transition('CUT TO:')!.options,
        ['SMASH CUT TO:', 'MATCH CUT TO:'],
      );
      expect(ScreenplayAutocomplete.transition('FADE OUT.'), isNull);
    });
  });
}
