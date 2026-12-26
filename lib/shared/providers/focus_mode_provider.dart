import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether distraction-free "Focus Mode" is active. When true, [AppShell]
/// hides its sidebar and breadcrumb bar so the active tab -- currently only
/// the screenplay editor exposes a toggle for this -- fills the window.
///
/// Deliberately global rather than per-tab: only one tab is ever visible at
/// a time, and the toggle that sets this always stays reachable (it lives
/// in that tab's own app bar, which is never itself hidden), so there's no
/// risk of the sidebar staying hidden with no way back.
final focusModeProvider = StateProvider<bool>((ref) => false);
