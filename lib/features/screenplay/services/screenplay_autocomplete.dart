/// Where an accepted suggestion is inserted (replacing everything from
/// [replaceStart] to the end of the block's text) and the ordered options
/// to offer.
class AutocompleteResult {
  final int replaceStart;
  final List<String> options;

  const AutocompleteResult(this.replaceStart, this.options);
}

/// Pure suggestion logic behind the screenplay editor's autocomplete popup,
/// kept free of widget/state dependencies so it's directly unit-testable.
/// The editor supplies the dynamic candidate lists (project Cast/Location
/// values plus names already typed into the document) and applies the
/// returned [AutocompleteResult] to its text controllers.
class ScreenplayAutocomplete {
  ScreenplayAutocomplete._();

  /// Longest-first so a prefix check against "INT./EXT." wins before the
  /// shorter "INT." also matches.
  static const headingPrefixes = ['INT./EXT.', 'INT.', 'EXT.', 'I/E.'];

  static const dayNightOptions = [
    'DAY', 'NIGHT', 'CONTINUOUS', 'LATER', 'MORNING', 'EVENING',
    'DAWN', 'DUSK', 'SAME TIME',
  ];

  static const transitionOptions = [
    'CUT TO:', 'DISSOLVE TO:', 'SMASH CUT TO:', 'MATCH CUT TO:',
    'FADE OUT.', 'FADE TO BLACK.', 'WIPE TO:',
  ];

  static const parentheticalOptions = [
    '(beat)', "(CONT'D)", '(V.O.)', '(O.S.)', '(pause)', '(quietly)',
    '(overlapping)',
  ];

  /// The spaced dash separating a heading's location from its DAY/NIGHT
  /// marker. Deliberately requires surrounding spaces so hyphenated
  /// location words ("DRIVE-IN") don't end the location phase early.
  static final _spacedDash = RegExp(' [-–] ');
  static final _trailingDash = RegExp(r' [-–] ?$');

  /// Case-insensitive filter: prefix matches first (in candidate order),
  /// then contains-matches, an exact match dropped entirely -- there's
  /// nothing left to complete. Contains-matching needs a 2+ character
  /// query; a single letter is prefix intent, and matching it anywhere
  /// would drown the real suggestion in noise ("N" hitting CONTINUOUS,
  /// MORNING, EVENING...).
  static List<String> filterOptions(
    Iterable<String> candidates,
    String query, {
    int limit = 6,
  }) {
    final trimmedQuery = query.trim().toUpperCase();
    if (trimmedQuery.isEmpty) {
      return candidates.take(limit).toList();
    }
    final prefixMatches = <String>[];
    final containsMatches = <String>[];
    for (final candidate in candidates) {
      final upper = candidate.toUpperCase();
      if (upper == trimmedQuery) {
        continue;
      }
      if (upper.startsWith(trimmedQuery)) {
        prefixMatches.add(candidate);
      } else if (trimmedQuery.length >= 2 && upper.contains(trimmedQuery)) {
        containsMatches.add(candidate);
      }
    }
    return [...prefixMatches, ...containsMatches].take(limit).toList();
  }

  /// Offset right after a *complete* INT./EXT.-style prefix at the start of
  /// [text] (including any trailing spaces), or null while the prefix is
  /// still being typed.
  static int? headingPrefixEnd(String text) {
    final upper = text.toUpperCase();
    for (final prefix in headingPrefixes) {
      if (upper.startsWith(prefix)) {
        var end = prefix.length;
        while (end < text.length && text[end] == ' ') {
          end++;
        }
        return end;
      }
    }
    return null;
  }

  /// A scene heading is typed in three phases -- INT./EXT. prefix, then the
  /// location, then the DAY/NIGHT marker after a spaced dash -- each
  /// suggested from a different source. Detects which phase [text] is in.
  ///
  /// The DAY/NIGHT phase keys off the *last* spaced dash so multi-part
  /// locations ("HOUSE - UPSTAIRS - ") still get time-of-day suggestions,
  /// and a dash the user has just typed ("HOUSE -") counts too.
  static AutocompleteResult? sceneHeading(String text, List<String> locations) {
    var dashEnd = -1;
    for (final match in _spacedDash.allMatches(text)) {
      dashEnd = match.end;
    }
    if (dashEnd < 0 && _trailingDash.hasMatch(text)) {
      dashEnd = text.length;
    }
    if (dashEnd >= 0) {
      final afterDash = text.substring(dashEnd);
      final query = afterDash.trimLeft();
      final start = dashEnd + (afterDash.length - query.length);
      final options = filterOptions(dayNightOptions, query);
      return options.isEmpty ? null : AutocompleteResult(start, options);
    }

    final prefixEnd = headingPrefixEnd(text);
    if (prefixEnd == null) {
      final query = text.trimLeft();
      final start = text.length - query.length;
      final options = filterOptions(headingPrefixes, query);
      return options.isEmpty ? null : AutocompleteResult(start, options);
    }

    // "INT." also begins "INT./EXT." -- keep offering the longer prefixes
    // alongside locations until the text diverges from them ("INT. F"),
    // otherwise "INT./" would dead-end with no suggestions at all. The
    // editor's accept step replaces the whole line for a prefix pick, so
    // one replaceStart still serves both option groups.
    final trimmed = text.trimLeft().toUpperCase();
    final longerPrefixes = headingPrefixes
        .where((p) => p != trimmed && p.startsWith(trimmed))
        .toList();

    final query = text.substring(prefixEnd);
    final locationOptions = filterOptions(locations, query);
    final options = [...longerPrefixes, ...locationOptions];
    return options.isEmpty ? null : AutocompleteResult(prefixEnd, options);
  }

  static AutocompleteResult? character(String text, List<String> candidates) {
    final options = filterOptions(candidates, text);
    return options.isEmpty ? null : AutocompleteResult(0, options);
  }

  static AutocompleteResult? transition(String text) {
    final options = filterOptions(transitionOptions, text);
    return options.isEmpty ? null : AutocompleteResult(0, options);
  }

  static AutocompleteResult? parenthetical(String text) {
    final options = filterOptions(parentheticalOptions, text);
    return options.isEmpty ? null : AutocompleteResult(0, options);
  }

  /// Orders character candidates the way dialogue is actually written:
  /// speakers from [precedingCues] (cues above the caret, in document
  /// order) rank above the rest, most-recent-first -- except the single
  /// most recent speaker drops below the one before them, because dialogue
  /// alternates and the likeliest next cue is the *other* half of the
  /// conversation, not whoever just spoke.
  static List<String> rankCharacters(
    List<String> candidates,
    List<String> precedingCues,
  ) {
    final recency = <String>[];
    final seen = <String>{};
    for (final cue in precedingCues.reversed) {
      final upper = cue.trim().toUpperCase();
      if (upper.isNotEmpty && seen.add(upper)) {
        recency.add(upper);
      }
    }
    if (recency.length >= 2) {
      final mostRecent = recency.removeAt(0);
      recency.insert(1, mostRecent);
    }

    String canonical(String name) {
      for (final candidate in candidates) {
        if (candidate.toUpperCase() == name) {
          return candidate;
        }
      }
      return name;
    }

    final result = <String>[];
    final added = <String>{};
    for (final name in recency) {
      if (added.add(name)) {
        result.add(canonical(name));
      }
    }
    for (final candidate in candidates) {
      if (added.add(candidate.toUpperCase())) {
        result.add(candidate);
      }
    }
    return result;
  }
}
