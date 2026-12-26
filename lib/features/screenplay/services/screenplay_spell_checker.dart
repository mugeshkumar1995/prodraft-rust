import 'package:flutter/services.dart';

import '../../../core/native/engine.dart';
import '../../../src/rust/api.dart' as rust;
import 'packed_dictionary.dart';

/// One misspelled run inside an element's text: `[start, end)` in code units,
/// plus the word exactly as the writer typed it.
class SpellIssue {
  final int start;
  final int end;
  final String word;

  const SpellIssue({
    required this.start,
    required this.end,
    required this.word,
  });

  @override
  bool operator ==(Object other) =>
      other is SpellIssue &&
      other.start == start &&
      other.end == end &&
      other.word == word;

  @override
  int get hashCode => Object.hash(start, end, word);

  @override
  String toString() => 'SpellIssue($start, $end, "$word")';
}

/// Dart keeps inexpensive membership checks local. Only suggestion searches
/// on the bundled English dictionary use the native index.
class ScreenplayDictionary {
  ScreenplayDictionary._(this._dictionary, this._native);

  ScreenplayDictionary.fromSources(String packed, String common)
      : this._(PackedDictionary.fromSources(packed, common), null);

  static const wordsAsset = 'assets/dictionaries/en_words.txt';
  static const commonAsset = 'assets/dictionaries/en_common.txt';

  final PackedDictionary _dictionary;
  final rust.SuggestionIndex? _native;

  int get wordCount => _dictionary.wordCount;
  String wordAt(int index) => _dictionary.wordAt(index);
  bool contains(String word) => _dictionary.contains(word);

  static Future<ScreenplayDictionary> load({AssetBundle? bundle}) async {
    final assets = bundle ?? rootBundle;
    final words = await assets.loadString(wordsAsset, cache: false);
    final common = await assets.loadString(commonAsset, cache: false);
    final dictionary = PackedDictionary.fromSources(words, common);
    final native = await nativeReady && words.codeUnits.every((c) => c < 128)
        ? await rust.SuggestionIndex.build(words: words, common: common)
        : null;
    return ScreenplayDictionary._(dictionary, native);
  }

  List<String> suggest(String word, {int limit = 5}) {
    final native = _native;
    if (native != null && limit >= 0 && limit <= 0xffffffff &&
        word.codeUnits.every((unit) => unit < 128)) {
      return native.suggest(word: word, limit: limit);
    }
    return _dictionary.suggest(word, limit: limit);
  }
}

/// Finds misspellings in screenplay text.
///
/// Screenplays are full of words no dictionary has -- character names,
/// invented places, brand names -- so a plain dictionary lookup would
/// underline half the page. Three rules keep it quiet:
///
///  * [knownWords] carries the writer's own vocabulary: the project's Cast
///    and Location lists, every character cue in the document, and anything
///    added through "Add to dictionary".
///  * A capitalised word that isn't starting a sentence is taken for a proper
///    noun and left alone.
///  * Contractions and possessives are resolved to their base word, which is
///    what the dictionary actually stores.
class ScreenplaySpellChecker {
  final ScreenplayDictionary dictionary;

  /// Lowercased words to accept regardless of the dictionary.
  final Set<String> knownWords;

  /// Bumped whenever [knownWords] changes, so callers caching per-text
  /// results know to recompute.
  final int version;

  const ScreenplaySpellChecker({
    required this.dictionary,
    this.knownWords = const {},
    this.version = 0,
  });

  /// Contractions whose stem isn't a word on its own.
  static const _contractions = {
    "can't", "won't", "shan't", "ain't", "y'all", "o'clock", "ma'am",
    "'em", "'til", "'tis", "'twas", "'cause", "'round", "'bout", "ne'er",
    "e'er", "c'mon", "cont'd", "rock'n'roll", "jack-o'-lantern",
  };

  /// Suffixes that may follow an apostrophe once the stem checks out:
  /// possessive 's, and the contracted forms of is/are/have/will/would/am.
  static const _apostropheSuffixes = {'s', 're', 've', 'll', 'd', 'm', ''};

  /// Misspellings in [text], in document order.
  ///
  /// [allCaps] disables the proper-noun heuristic for elements screenplay
  /// convention writes in capitals (scene headings), where capitalisation
  /// carries no information about which words are names.
  List<SpellIssue> check(String text, {bool allCaps = false}) {
    if (text.isEmpty) {
      return const [];
    }
    final issues = <SpellIssue>[];
    var index = 0;
    while (index < text.length) {
      if (!_isWordChar(text.codeUnitAt(index))) {
        index++;
        continue;
      }
      var end = index;
      while (end < text.length && _isWordChar(text.codeUnitAt(end))) {
        end++;
      }
      // Trailing apostrophes belong to the punctuation, not the word:
      // "the boys' room" and a quoted 'word'.
      while (end > index && _isApostrophe(text.codeUnitAt(end - 1))) {
        end--;
      }
      final word = text.substring(index, end);
      if (word.isNotEmpty &&
          !_isAcceptable(word, text, index, allCaps: allCaps)) {
        issues.add(SpellIssue(start: index, end: end, word: word));
      }
      index = end == index ? index + 1 : end;
    }
    return issues;
  }

  /// The issue covering [offset], if the caret or click landed on one.
  static SpellIssue? issueAt(List<SpellIssue> issues, int offset) {
    for (final issue in issues) {
      if (offset >= issue.start && offset <= issue.end) {
        return issue;
      }
    }
    return null;
  }

  /// Replacements for [word], cased to match how it was typed: ALL CAPS in a
  /// scene heading stays ALL CAPS, a capitalised word stays capitalised.
  List<String> suggestionsFor(String word, {int limit = 5}) {
    final normalized = _normalize(word);
    final raw = dictionary.suggest(normalized, limit: limit);
    if (raw.isEmpty) {
      return const [];
    }
    final letters = word.replaceAll(RegExp(r"[^A-Za-z]"), '');
    final isUpper = letters.length > 1 && letters == letters.toUpperCase();
    final isCapitalized = !isUpper &&
        word.isNotEmpty &&
        _isUpperCode(word.codeUnitAt(0));
    return [
      for (final option in raw)
        if (isUpper)
          option.toUpperCase()
        else if (isCapitalized)
          option[0].toUpperCase() + option.substring(1)
        else
          option,
    ];
  }

  bool _isAcceptable(
    String word,
    String text,
    int start, {
    required bool allCaps,
  }) {
    if (word.length < 2) {
      return true;
    }
    var hasLetter = false;
    var hasDigit = false;
    var innerUpper = false;
    for (var i = 0; i < word.length; i++) {
      final code = word.codeUnitAt(i);
      if (code >= 0x30 && code <= 0x39) {
        hasDigit = true;
      } else if (_isUpperCode(code)) {
        hasLetter = true;
        if (i > 0) {
          innerUpper = true;
        }
      } else if (_isLowerCode(code)) {
        hasLetter = true;
      }
    }
    // "24th", "B-17", "3D" are not spelling errors, and neither are
    // deliberate inner capitals like "McCoy" or "iPhone".
    if (!hasLetter || hasDigit) {
      return true;
    }
    if (!allCaps && innerUpper) {
      return true;
    }

    final normalized = _normalize(word);
    if (knownWords.contains(normalized)) {
      return true;
    }
    // In mixed-case text a capital mid-sentence means a name, not a typo.
    if (!allCaps &&
        _isUpperCode(word.codeUnitAt(0)) &&
        !_startsSentence(text, start)) {
      return true;
    }
    return _isKnownWord(normalized);
  }

  bool _isKnownWord(String word) {
    if (knownWords.contains(word) || dictionary.contains(word)) {
      return true;
    }
    if (!word.contains("'")) {
      return false;
    }
    if (_contractions.contains(word)) {
      return true;
    }
    // "didn't" -> "did"; the "n" belongs to the contraction, not the stem.
    if (word.endsWith("n't")) {
      final stem = word.substring(0, word.length - 3);
      if (dictionary.contains(stem) || knownWords.contains(stem)) {
        return true;
      }
    }
    final apostrophe = word.lastIndexOf("'");
    if (apostrophe <= 0) {
      return false;
    }
    final stem = word.substring(0, apostrophe);
    final suffix = word.substring(apostrophe + 1);
    if (!_apostropheSuffixes.contains(suffix)) {
      return false;
    }
    return dictionary.contains(stem) || knownWords.contains(stem);
  }

  /// Whether the word at [start] opens a sentence -- nothing but opening
  /// punctuation between it and the start of the text or the previous
  /// sentence's terminator.
  static bool _startsSentence(String text, int start) {
    for (var i = start - 1; i >= 0; i--) {
      final code = text.codeUnitAt(i);
      if (code == 0x20 || code == 0x09) {
        continue;
      }
      // Quotes, brackets and dashes can sit in front of the first word.
      if (code == 0x22 || code == 0x27 || code == 0x28 || code == 0x5B ||
          code == 0x2D || code == 0x2018 || code == 0x201C) {
        continue;
      }
      return code == 0x2E || // .
          code == 0x21 || // !
          code == 0x3F || // ?
          code == 0x0A || // newline
          code == 0x3A || // :
          code == 0x2026; // …
    }
    return true;
  }

  /// Lowercases and folds typographic apostrophes to the plain ASCII one the
  /// contraction rules are written against.
  static String _normalize(String word) =>
      word.toLowerCase().replaceAll('’', "'");

  static bool _isWordChar(int code) =>
      _isUpperCode(code) ||
      _isLowerCode(code) ||
      (code >= 0x30 && code <= 0x39) ||
      _isApostrophe(code);

  static bool _isApostrophe(int code) => code == 0x27 || code == 0x2019;

  static bool _isUpperCode(int code) => code >= 0x41 && code <= 0x5A;

  static bool _isLowerCode(int code) => code >= 0x61 && code <= 0x7A;
}
