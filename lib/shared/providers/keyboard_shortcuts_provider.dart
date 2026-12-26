import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/shortcut_action.dart';

const _kKeyboardShortcutsPrefsKey = 'keyboard_shortcuts.map';

/// User-customizable keyboard shortcut bindings, backed by
/// [SharedPreferences] so reassignments survive app restarts. Starts from
/// [kDefaultShortcutBindings] and only persists actions the user has
/// explicitly reassigned or reset.
class KeyboardShortcutsNotifier
    extends StateNotifier<Map<ShortcutAction, ShortcutBinding>> {
  KeyboardShortcutsNotifier() : super(Map.of(kDefaultShortcutBindings)) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_kKeyboardShortcutsPrefsKey);
    if (stored == null) return;
    try {
      final decoded = jsonDecode(stored) as Map<String, Object?>;
      final merged = Map.of(kDefaultShortcutBindings);
      for (final action in ShortcutAction.values) {
        final binding = ShortcutBinding.fromJson(decoded[action.name]);
        if (binding != null) merged[action] = binding;
      }
      state = merged;
    } catch (_) {
      // Corrupt/old prefs value -- fall back to defaults already in state.
    }
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = {
      for (final entry in state.entries) entry.key.name: entry.value.toJson(),
    };
    await prefs.setString(_kKeyboardShortcutsPrefsKey, jsonEncode(encoded));
  }

  /// Reassigns [action] to [binding]. Returns false without changing
  /// anything if [binding] is already used by another action in the same
  /// [ShortcutGroup] (two actions in the same screen can't share a combo).
  bool setBinding(ShortcutAction action, ShortcutBinding binding) {
    final conflict = state.entries.any((entry) =>
        entry.key != action &&
        entry.key.group == action.group &&
        entry.value == binding);
    if (conflict) return false;
    state = {...state, action: binding};
    _persist();
    return true;
  }

  Future<void> resetToDefault(ShortcutAction action) async {
    state = {...state, action: kDefaultShortcutBindings[action]!};
    await _persist();
  }

  Future<void> resetAllToDefaults() async {
    state = Map.of(kDefaultShortcutBindings);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kKeyboardShortcutsPrefsKey);
  }
}

final keyboardShortcutsProvider = StateNotifierProvider<
    KeyboardShortcutsNotifier, Map<ShortcutAction, ShortcutBinding>>((ref) {
  return KeyboardShortcutsNotifier();
});
