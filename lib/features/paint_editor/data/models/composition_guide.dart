/// Framing overlays drawn on top of the canvas to help compose a panel.
///
/// Guides are a *view* setting, never a [Drawable]: they are painted by the
/// on-screen canvas painter only, so they can never be flattened into the
/// exported PNG.
enum CompositionGuide {
  none,
  thirds,
  center,
  diagonals,
  goldenSpiral,
  goldenTriangles,
  safeAreas,
}

extension CompositionGuideExtension on CompositionGuide {
  String get label {
    switch (this) {
      case CompositionGuide.none:
        return 'None';
      case CompositionGuide.thirds:
        return 'Rule of thirds';
      case CompositionGuide.center:
        return 'Center cross';
      case CompositionGuide.diagonals:
        return 'Diagonals';
      case CompositionGuide.goldenSpiral:
        return 'Golden spiral';
      case CompositionGuide.goldenTriangles:
        return 'Golden triangles';
      case CompositionGuide.safeAreas:
        return 'Title / action safe';
    }
  }
}
