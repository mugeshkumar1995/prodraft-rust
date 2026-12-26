import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:prodraft/features/screenplay/services/screenplay_spell_checker.dart';

/// Small hand-built dictionary, so the behavioural tests don't depend on
/// which words happen to be in the shipped list.
ScreenplayDictionary _testDictionary() {
  const words = [
    'a', 'and', 'at', 'belongs', 'boys', 'cat', 'could', 'day', 'did', 'do',
    'door', 'dog', 'dogs', 'don', 'definite', 'definitely', 'defiantly',
    'falls', 'he', 'house', 'int', 'is', 'it', 'kitchen', 'night', 'opens',
    'rain', 'receive', 'received', 'recipe', 'she', 'stares', 'the',
    'through', 'to', 'waits', 'walks', 'was', 'window', 'would',
  ];
  final sorted = [...words]..sort();
  // Frequency order for ranking: "definitely" is far commoner than
  // "defiantly", which is the whole point of the second file.
  const common = 'the\nand\nto\na\nit\nshe\nhe\ndefinitely\nreceive\n'
      'defiantly\n';
  return ScreenplayDictionary.fromSources('${sorted.join('\n')}\n', common);
}

ScreenplaySpellChecker _checker({Set<String> known = const {}}) =>
    ScreenplaySpellChecker(dictionary: _testDictionary(), knownWords: known);

void main() {
  group('ScreenplayDictionary', () {
    test('finds every word it was built from, and nothing else', () {
      final dictionary = _testDictionary();
      expect(dictionary.contains('kitchen'), isTrue);
      expect(dictionary.contains('a'), isTrue);
      expect(dictionary.contains('would'), isTrue);
      expect(dictionary.contains('kitchn'), isFalse);
      expect(dictionary.contains(''), isFalse);
      expect(dictionary.contains('kitchens'), isFalse);
    });

    test('word count and indexed access line up', () {
      final dictionary = _testDictionary();
      expect(dictionary.wordCount, 40);
      expect(dictionary.wordAt(0), 'a');
      expect(dictionary.wordAt(dictionary.wordCount - 1), 'would');
    });

    test('tolerates a final line with no trailing newline', () {
      final dictionary = ScreenplayDictionary.fromSources('ant\nbee', '');
      expect(dictionary.wordCount, 2);
      expect(dictionary.contains('bee'), isTrue);
    });

    test('ranks suggestions by frequency, not alphabetically', () {
      final dictionary = _testDictionary();
      expect(dictionary.suggest('definately').first, 'definitely');
      expect(dictionary.suggest('recieve').first, 'receive');
    });

    test('short words allow only a single edit', () {
      final dictionary = _testDictionary();
      // "cat" -> "cot" is one edit away from nothing in this dictionary, and
      // two-edit matches like "could" must not be offered.
      expect(dictionary.suggest('cot'), contains('cat'));
      expect(dictionary.suggest('cot'), isNot(contains('could')));
    });

    test('catches transposed letters', () {
      final dictionary = _testDictionary();
      expect(dictionary.suggest('teh'), contains('the'));
    });
  });

  group('ScreenplaySpellChecker.check', () {
    test('reports the exact span of a misspelled word', () {
      final issues = _checker().check('She stares through the windwo.');
      expect(issues, hasLength(1));
      expect(issues.single.word, 'windwo');
      expect(issues.single.start, 23);
      expect(issues.single.end, 29);
    });

    test('says nothing about text that is entirely spelled correctly', () {
      expect(_checker().check('She waits and stares through the window.'),
          isEmpty);
    });

    test('accepts words the writer has taught it', () {
      final checker = _checker(known: {'meera'});
      expect(checker.check('meera waits'), isEmpty);
      expect(checker.check('meerra waits'), hasLength(1));
    });

    test('treats a capital mid-sentence as a name, not a typo', () {
      final checker = _checker();
      expect(checker.check('The dog belongs to Kavitha.'), isEmpty);
      // The same unknown word in lowercase is a spelling error.
      expect(checker.check('The dog belongs to kavitha.'), hasLength(1));
    });

    test('still checks a capitalised word that opens a sentence', () {
      // "Rain" opens the text and "Windwo" opens the second sentence; both
      // are checked, and only the misspelling comes back.
      final issues = _checker().check('Rain falls. Windwo opens.');
      expect(issues.map((issue) => issue.word), ['Windwo']);
    });

    test('checks every word of an all-caps element', () {
      // Scene headings carry no case information, so the proper-noun
      // shortcut has to be switched off for them.
      final issues = _checker().check('INT. KITCHN - NIGHT', allCaps: true);
      expect(issues.map((issue) => issue.word), ['KITCHN']);
    });

    test('resolves contractions and possessives to their stem', () {
      final checker = _checker();
      expect(checker.check("It's the boys' dog and he didn't do it"), isEmpty);
      expect(checker.check("She could've, and she would've"), isEmpty);
      expect(checker.check("He can't and she won't"), isEmpty);
      expect(checker.check('The dog’s door'), isEmpty);
    });

    test('leaves numbers, part-numbers and inner capitals alone', () {
      expect(_checker().check('The B17 stares at 3 dogs and McCoy'), isEmpty);
    });

    test('ignores single letters and punctuation runs', () {
      expect(_checker().check('A dog -- a cat -- "the door"!'), isEmpty);
    });

    test('reports issues in document order', () {
      final issues = _checker().check('the windwo and the doorr');
      expect(issues.map((issue) => issue.word), ['windwo', 'doorr']);
    });
  });

  group('ScreenplaySpellChecker suggestions', () {
    test('matches the case the word was typed in', () {
      final checker = _checker();
      expect(checker.suggestionsFor('recieve').first, 'receive');
      expect(checker.suggestionsFor('Recieve').first, 'Receive');
      expect(checker.suggestionsFor('RECIEVE').first, 'RECEIVE');
    });

    test('issueAt finds the issue under the caret and only that one', () {
      final issues = _checker().check('the windwo and the doorr');
      expect(ScreenplaySpellChecker.issueAt(issues, 6)?.word, 'windwo');
      expect(ScreenplaySpellChecker.issueAt(issues, 21)?.word, 'doorr');
      expect(ScreenplaySpellChecker.issueAt(issues, 12), isNull);
    });
  });

  group('the shipped dictionary', () {
    // Reads the asset off disk rather than through rootBundle: this is a
    // plain unit test, and the file it asserts about is the one that ships.
    late ScreenplaySpellChecker checker;

    setUpAll(() {
      final words = File('assets/dictionaries/en_words.txt').readAsStringSync();
      final common =
          File('assets/dictionaries/en_common.txt').readAsStringSync();
      checker = ScreenplaySpellChecker(
        dictionary: ScreenplayDictionary.fromSources(words, common),
      );
    });

    test('is the size the build script produces', () {
      expect(checker.dictionary.wordCount, greaterThan(50000));
      expect(checker.dictionary.wordCount, lessThan(80000));
    });

    test('accepts ordinary screenplay prose', () {
      const action = 'She hurries through the rain, shoulders hunched, and '
          "shoves the crumpled envelope into her coat before anyone notices "
          "what she's carrying.";
      expect(checker.check(action), isEmpty);
    });

    test('accepts the informal spellings dialogue is written in', () {
      const line = "Yeah, okay, I'm gonna grab my phone, hang on, shh, "
          "you gotta let me finish, alright?";
      expect(checker.check(line), isEmpty);
    });

    test('flags the misspellings that are also archaic dictionary words', () {
      // These are why the word list is filtered rather than taken whole from
      // a 370k-entry dump, where all of them count as real words.
      for (final typo in ['wich', 'untill', 'calender', 'enviroment']) {
        expect(checker.check('the $typo is here').map((i) => i.word), [typo],
            reason: '$typo should be flagged');
      }
    });

    test('flags common typos and suggests the intended word', () {
      const cases = {
        'recieve': 'receive',
        'definately': 'definitely',
        'seperate': 'separate',
        'teh': 'the',
        'occured': 'occurred',
      };
      cases.forEach((typo, expected) {
        expect(checker.check('we $typo it').map((i) => i.word), [typo],
            reason: '$typo should be flagged');
        expect(checker.suggestionsFor(typo), contains(expected),
            reason: '$typo should suggest $expected');
      });
    });
  });
}
