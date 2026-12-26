import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _kHasDonatedPrefsKey = 'has_donated';

/// Whether the user has told us they already supported the app.
///
/// This is deliberately self-reported and unverified -- there is no receipt
/// to check against a UPI transfer, and adding one would mean a server. The
/// flag exists only to stop nagging someone who already paid: once set, the
/// header button drops its tint and stops reading like an ask.
///
/// Persisted through [SharedPreferences] alongside the other app-level
/// preferences, so it survives restarts.
class HasDonatedNotifier extends StateNotifier<bool> {
  HasDonatedNotifier() : super(false) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    state = prefs.getBool(_kHasDonatedPrefsKey) ?? false;
  }

  Future<void> markDonated() async {
    state = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kHasDonatedPrefsKey, true);
  }

  /// Undo, for the case where someone taps "Already donated" by mistake.
  Future<void> reset() async {
    state = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kHasDonatedPrefsKey, false);
  }
}

final hasDonatedProvider =
    StateNotifierProvider<HasDonatedNotifier, bool>((ref) {
  return HasDonatedNotifier();
});
