import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Width at or above which the app uses desktop layouts
/// (NavigationRail, tables, side-by-side panes).
const double kDesktopBreakpoint = 840.0;

/// Whether the current screen width is desktop-sized.
bool isDesktop(BuildContext context) {
  return MediaQuery.of(context).size.width >= kDesktopBreakpoint;
}

/// Whether this is the desktop OS build (Windows/macOS/Linux). False on
/// Android, iOS, and web -- checked via [defaultTargetPlatform] rather than
/// `dart:io` so the web build still compiles.
bool get isDesktopPlatform =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.linux);

/// Whether the workspace should use the dockable multi-pane layout: the
/// desktop OS app, at a window wide enough for panes to be usable. Mobile and
/// web keep the single-destination layout.
bool isDockableWorkspace(BuildContext context) =>
    isDesktopPlatform && isDesktop(context);
