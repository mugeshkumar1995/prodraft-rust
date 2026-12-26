import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const double kMinScriptZoom = 0.5;
const double kMaxScriptZoom = 3.0;
const double kScriptZoomStep = 0.1;

String _prefsKey(String projectId) => 'script_zoom_$projectId';

/// Per-project zoom for the Script tab, persisted so each script reopens at
/// the level it was left.
///
/// Deliberately separate from the app-wide `fontScaleProvider`: that one
/// scales every screen's type through a MediaQuery override, while this only
/// magnifies the script page. Zooming in to read a scene shouldn't resize the
/// toolbar, tabs, and menus around it.
class ScriptZoomNotifier extends StateNotifier<double> {
  ScriptZoomNotifier(this.projectId) : super(1.0) {
    _load();
  }

  final String projectId;

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getDouble(_prefsKey(projectId));
    if (stored != null) {
      state = stored.clamp(kMinScriptZoom, kMaxScriptZoom);
    }
  }

  Future<void> _set(double zoom) async {
    final clamped = zoom.clamp(kMinScriptZoom, kMaxScriptZoom);
    // Rounded before storing so a pinch, which arrives as a continuous
    // scale factor, can't persist 1.2000000000000002 or show "120.00001%".
    final next = double.parse(clamped.toStringAsFixed(2));
    if (next == state) return;
    state = next;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_prefsKey(projectId), next);
  }

  /// Sets an absolute zoom -- used by pinch, which reports a scale factor
  /// relative to where the gesture began rather than a step.
  void setZoom(double zoom) => _set(zoom);

  void increase() => _set(state + kScriptZoomStep);

  void decrease() => _set(state - kScriptZoomStep);

  void reset() => _set(1.0);
}

final scriptZoomProvider =
    StateNotifierProvider.family<ScriptZoomNotifier, double, String>(
  (ref, projectId) => ScriptZoomNotifier(projectId),
);
