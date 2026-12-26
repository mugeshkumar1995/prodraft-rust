import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// The app's scroll behaviour: Flutter's defaults plus mouse drag scrolling,
/// which Flutter leaves off (it conflicts with text selection, but the web
/// build wants click-and-drag to scroll).
///
/// Built by *adding* to [super.dragDevices] rather than listing devices out.
/// An explicit list silently drops whatever Flutter's default contains that
/// it forgot -- which is exactly what happened here: the list omitted
/// [PointerDeviceKind.trackpad], so no scrollable anywhere in the app would
/// accept a precision-trackpad pan and two-finger swipe scrolled nothing.
/// (Trackpads send pan/zoom gestures through the gesture arena, not the
/// pointer-signal path a mouse wheel uses, so a wheel kept working and hid
/// it.) Spreading the default also picks up any device kind Flutter adds
/// later.
///
/// Kept out of `main.dart` so tests can pump widgets with the real thing --
/// a bare `MaterialApp` in a test uses Flutter's default behaviour, not this
/// one, and would pass while the shipped app was broken.
class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
        ...super.dragDevices,
        PointerDeviceKind.mouse,
      };
}
