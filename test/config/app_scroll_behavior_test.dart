import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prodraft/config/app_scroll_behavior.dart';

/// Guards the app-wide scroll configuration.
///
/// This is one line of config that silently disables input everywhere: a
/// device kind missing from `dragDevices` means no scrollable in the app
/// accepts that device's drag gestures. It shipped that way -- the list left
/// out [PointerDeviceKind.trackpad], so two-finger swipe scrolled nothing,
/// while the mouse wheel kept working (it travels the pointer-signal path,
/// not the gesture arena) and hid the problem.
void main() {
  const behavior = AppScrollBehavior();

  test('accepts every device Flutter does, plus the mouse', () {
    // Whatever Flutter considers touch-like must survive, including any kind
    // added in a future version. Listing devices explicitly is what dropped
    // the trackpad in the first place.
    for (final kind in const MaterialScrollBehavior().dragDevices) {
      expect(behavior.dragDevices, contains(kind),
          reason: '$kind is in Flutter\'s default dragDevices but not the '
              "app's -- dragging with it will do nothing, app-wide");
    }

    // Mouse drag scrolling is the deliberate addition (for web).
    expect(behavior.dragDevices, contains(PointerDeviceKind.mouse));
  });

  test('accepts trackpad pans', () {
    // Named explicitly because this is the one that broke, and because a
    // precision trackpad is the primary pointing device on a laptop.
    expect(behavior.dragDevices, contains(PointerDeviceKind.trackpad),
        reason: 'two-finger swipe scrolls nothing without this');
  });
}
