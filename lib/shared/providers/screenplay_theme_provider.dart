import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _kScreenplayThemeModePrefsKey = 'screenplay_theme_mode';

/// Persisted light/dark preference for the screenplay editor's writing
/// page, independent of the app's own [themeModeProvider] -- so a
/// screenwriter can keep a bright white page while writing at night with
/// the rest of the app in dark mode, or vice versa.
///
/// [ThemeMode.system] here means "match the app theme" (today's behavior)
/// rather than the OS setting; reusing the enum just keeps this consistent
/// with the app-wide theme provider's shape.
class ScreenplayThemeModeNotifier extends StateNotifier<ThemeMode> {
  ScreenplayThemeModeNotifier() : super(ThemeMode.system) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_kScreenplayThemeModePrefsKey);
    switch (stored) {
      case 'light':
        state = ThemeMode.light;
        break;
      case 'dark':
        state = ThemeMode.dark;
        break;
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kScreenplayThemeModePrefsKey, mode.name);
  }
}

final screenplayThemeModeProvider =
    StateNotifierProvider<ScreenplayThemeModeNotifier, ThemeMode>((ref) {
  return ScreenplayThemeModeNotifier();
});
