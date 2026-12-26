import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _kFontScalePrefsKey = 'font_scale';

const double kMinFontScale = 0.8;
const double kMaxFontScale = 1.6;
const double kFontScaleStep = 0.1;

/// Persisted app-wide text scale, backed by [SharedPreferences] so the
/// choice survives app restarts. Applied via a [MediaQuery] override in
/// `main.dart` rather than per-widget, so every screen's type scales
/// together without each one reading this provider itself.
class FontScaleNotifier extends StateNotifier<double> {
  FontScaleNotifier() : super(1.0) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getDouble(_kFontScalePrefsKey);
    if (stored != null) state = stored.clamp(kMinFontScale, kMaxFontScale);
  }

  Future<void> _set(double scale) async {
    state = double.parse(scale.clamp(kMinFontScale, kMaxFontScale).toStringAsFixed(2));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_kFontScalePrefsKey, state);
  }

  void increase() => _set(state + kFontScaleStep);

  void decrease() => _set(state - kFontScaleStep);

  void reset() => _set(1.0);
}

final fontScaleProvider =
    StateNotifierProvider<FontScaleNotifier, double>((ref) {
  return FontScaleNotifier();
});
