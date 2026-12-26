import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../services/screenplay_spell_checker.dart';

const _kSpellCheckEnabledKey = 'screenplay_spell_check_enabled';
const _kPersonalDictionaryKey = 'screenplay_personal_dictionary';

/// The bundled word list, loaded once and shared by every open script.
///
/// Not autoDispose: reading half a megabyte off disk and indexing it is
/// cheap, but doing it again every time a tab closes and reopens isn't.
final spellDictionaryProvider = FutureProvider<ScreenplayDictionary>((ref) {
  return ScreenplayDictionary.load();
});

/// Whether misspellings are underlined as you write. Persisted, so turning it
/// off stays off across sessions.
class SpellCheckEnabledNotifier extends StateNotifier<bool> {
  SpellCheckEnabledNotifier() : super(true) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getBool(_kSpellCheckEnabledKey);
    if (stored != null && mounted) {
      state = stored;
    }
  }

  Future<void> toggle() => setEnabled(!state);

  Future<void> setEnabled(bool enabled) async {
    state = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kSpellCheckEnabledKey, enabled);
  }
}

final spellCheckEnabledProvider =
    StateNotifierProvider<SpellCheckEnabledNotifier, bool>((ref) {
  return SpellCheckEnabledNotifier();
});

/// Words the writer taught the app through "Add to dictionary".
///
/// App-wide rather than per-project: a screenwriter's spelling of a term
/// doesn't change when they open a different script. Stored lowercase, which
/// is how [ScreenplaySpellChecker] looks words up.
class PersonalDictionaryNotifier extends StateNotifier<Set<String>> {
  PersonalDictionaryNotifier() : super(const {}) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getStringList(_kPersonalDictionaryKey);
    if (stored != null && mounted) {
      state = stored.toSet();
    }
  }

  Future<void> add(String word) async {
    final normalized = word.toLowerCase().replaceAll('’', "'").trim();
    if (normalized.isEmpty || state.contains(normalized)) {
      return;
    }
    state = {...state, normalized};
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kPersonalDictionaryKey, state.toList()..sort());
  }

  Future<void> remove(String word) async {
    final normalized = word.toLowerCase().replaceAll('’', "'").trim();
    if (!state.contains(normalized)) {
      return;
    }
    state = {...state}..remove(normalized);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kPersonalDictionaryKey, state.toList()..sort());
  }
}

final personalDictionaryProvider =
    StateNotifierProvider<PersonalDictionaryNotifier, Set<String>>((ref) {
  return PersonalDictionaryNotifier();
});
