import 'dart:typed_data';

/// The bundled English word list, held as one big sorted string rather than a
/// `Set<String>`.
///
/// 64k separate Dart strings cost several megabytes of heap and take a
/// noticeable pause to build at startup; the packed form is the asset itself
/// plus an offset table (~250 KB total) and needs no per-word allocation to
/// load. Lookups binary-search the offsets and compare code units in place.
///
/// See `tool/build_spell_dictionary.py` for how the assets are generated.
class PackedDictionary {
  PackedDictionary._(this._packed, this._starts, this._rank);

  /// Builds a dictionary from raw asset text. Exposed for tests, which need a
  /// small hand-written word list rather than the shipped one.
  factory PackedDictionary.fromSources(String packed, String common) {
    packed = packed.replaceAll('\r\n', '\n');
    final starts = <int>[0];
    for (var i = 0; i < packed.length; i++) {
      if (packed.codeUnitAt(i) == 0x0A) {
        starts.add(i + 1);
      }
    }
    // A file not ending in a newline still has a last word to close off.
    if (starts.last <= packed.length && packed.isNotEmpty) {
      if (packed.codeUnitAt(packed.length - 1) != 0x0A) {
        starts.add(packed.length + 1);
      }
    }

    final rank = <String, int>{};
    var index = 0;
    for (final line in common.split('\n')) {
      final word = line.trim();
      if (word.isNotEmpty) {
        rank[word] = index++;
      }
    }

    return PackedDictionary._(packed, Uint32List.fromList(starts), rank);
  }

  /// Every word, sorted, each followed by a newline.
  final String _packed;

  /// `_starts[i]` is where word `i` begins; the extra final entry marks the
  /// end of the last word, so `end(i) == _starts[i + 1] - 1` holds for all i.
  final Uint32List _starts;

  /// Frequency order for the most common words, used only to rank
  /// suggestions -- "definitely" should outrank "defiantly" for "definately".
  final Map<String, int> _rank;

  int get wordCount => _starts.length - 1;

  /// Compares word [index] against [query], both lowercase, without
  /// materialising the stored word.
  int _compare(int index, String query) {
    final start = _starts[index];
    final end = _starts[index + 1] - 1;
    final length = end - start;
    final shortest = length < query.length ? length : query.length;
    for (var i = 0; i < shortest; i++) {
      final diff = _packed.codeUnitAt(start + i) - query.codeUnitAt(i);
      if (diff != 0) {
        return diff;
      }
    }
    return length - query.length;
  }

  String wordAt(int index) =>
      _packed.substring(_starts[index], _starts[index + 1] - 1);

  /// Whether [word] (lowercase) is in the dictionary.
  bool contains(String word) {
    if (word.isEmpty) {
      return false;
    }
    var low = 0;
    var high = wordCount - 1;
    while (low <= high) {
      final mid = (low + high) >> 1;
      final cmp = _compare(mid, word);
      if (cmp == 0) {
        return true;
      }
      if (cmp < 0) {
        low = mid + 1;
      } else {
        high = mid - 1;
      }
    }
    return false;
  }

  /// Dictionary words within a small edit distance of [word] (lowercase),
  /// best first: closest edit distance, then most common.
  ///
  /// Short words allow only one edit -- at distance two, three-letter words
  /// match half the language.
  List<String> suggest(String word, {int limit = 5}) {
    if (word.length < 2) {
      return const [];
    }
    final maxDistance = word.length <= 4 ? 1 : 2;
    final candidates = <({String word, int distance, int rank})>[];

    for (var i = 0; i < wordCount; i++) {
      final start = _starts[i];
      final length = _starts[i + 1] - 1 - start;
      if ((length - word.length).abs() > maxDistance) {
        continue;
      }
      final candidate = _packed.substring(start, start + length);
      final distance = _boundedDistance(word, candidate, maxDistance);
      if (distance <= maxDistance) {
        candidates.add((
          word: candidate,
          distance: distance,
          rank: _rank[candidate] ?? 1 << 20,
        ));
      }
    }

    candidates.sort((a, b) {
      if (a.distance != b.distance) {
        return a.distance - b.distance;
      }
      if (a.rank != b.rank) {
        return a.rank - b.rank;
      }
      return a.word.compareTo(b.word);
    });
    return [for (final c in candidates.take(limit)) c.word];
  }

  /// Damerau-Levenshtein distance (optimal string alignment), abandoned as
  /// soon as every cell in a row exceeds [max] -- which is the common case,
  /// since almost every dictionary word is nothing like the query.
  static int _boundedDistance(String a, String b, int max) {
    final la = a.length;
    final lb = b.length;
    if ((la - lb).abs() > max) {
      return max + 1;
    }
    var twoBack = List<int>.filled(lb + 1, 0);
    var previous = List<int>.filled(lb + 1, 0);
    var current = List<int>.filled(lb + 1, 0);
    for (var j = 0; j <= lb; j++) {
      previous[j] = j;
    }

    for (var i = 1; i <= la; i++) {
      current[0] = i;
      var rowBest = current[0];
      for (var j = 1; j <= lb; j++) {
        final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
        var value = previous[j] + 1;
        final insert = current[j - 1] + 1;
        if (insert < value) {
          value = insert;
        }
        final substitute = previous[j - 1] + cost;
        if (substitute < value) {
          value = substitute;
        }
        if (i > 1 &&
            j > 1 &&
            a.codeUnitAt(i - 1) == b.codeUnitAt(j - 2) &&
            a.codeUnitAt(i - 2) == b.codeUnitAt(j - 1)) {
          final transpose = twoBack[j - 2] + 1;
          if (transpose < value) {
            value = transpose;
          }
        }
        current[j] = value;
        if (value < rowBest) {
          rowBest = value;
        }
      }
      if (rowBest > max) {
        return max + 1;
      }
      final rotated = twoBack;
      twoBack = previous;
      previous = current;
      current = rotated;
    }
    return previous[lb];
  }
}
