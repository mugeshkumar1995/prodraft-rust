import 'dart:io';

import 'package:flutter/material.dart';

import '../../../../core/services/image_storage_service.dart';
import '../../data/models/pitch_deck_slide.dart';

/// Nominal slide size every layout is composed against. The canvas is
/// scaled to whatever box it's given, so thumbnails, the editor preview,
/// and full-screen present mode all render from this one set of widgets at
/// identical proportions -- text included.
const Size kSlideDesignSize = Size(1280, 720);

/// Slide aspect ratio, shared by the canvas and its callers. Kept in sync
/// with [kSlideDesignSize] by hand -- `Size.width` isn't reachable in a
/// const expression.
const double kSlideAspectRatio = 16 / 9;

/// Colors a slide renders with. Kept separate from the app theme: slides
/// are a document, not chrome, so they look the same whether ProDraft is
/// in light or dark mode -- and they match the PDF/PPTX exports.
class SlidePalette {
  static const background = Color(0xFF121212);
  static const surface = Color(0xFF1C1C1C);
  static const title = Color(0xFFFFFFFF);
  static const body = Color(0xFFD4D4D4);
  static const accent = Color(0xFFE0A45A);
}

/// Renders one slide at 16:9, scaled to fill the space it's given.
class SlideCanvas extends StatelessWidget {
  final PitchDeckSlide slide;

  /// Shown on the title slide under the title when the body is empty, so a
  /// freshly generated deck doesn't open on a blank-looking slide.
  final String? fallbackSubtitle;

  const SlideCanvas({
    Key? key,
    required this.slide,
    this.fallbackSubtitle,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: kSlideAspectRatio,
      child: ClipRect(
        child: FittedBox(
          fit: BoxFit.contain,
          child: SizedBox(
            width: kSlideDesignSize.width,
            height: kSlideDesignSize.height,
            child: Container(
              color: SlidePalette.background,
              child: _buildLayout(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLayout() {
    switch (slide.layout) {
      case PitchDeckSlideLayout.titleSlide:
        return _titleSlide();
      case PitchDeckSlideLayout.titleAndBody:
        return _titleAndBody();
      case PitchDeckSlideLayout.bullets:
        return _bullets();
      case PitchDeckSlideLayout.imageFull:
        return _imageFull();
      case PitchDeckSlideLayout.imageAndText:
        return _imageAndText();
      case PitchDeckSlideLayout.quote:
        return _quote();
    }
  }

  Widget _titleSlide() {
    final subtitle =
        slide.body.trim().isNotEmpty ? slide.body.trim() : (fallbackSubtitle ?? '');
    return Padding(
      padding: const EdgeInsets.all(96),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            slide.title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: SlidePalette.title,
              fontSize: 84,
              fontWeight: FontWeight.w700,
              height: 1.1,
            ),
          ),
          if (subtitle.isNotEmpty) ...[
            const SizedBox(height: 32),
            Container(width: 96, height: 3, color: SlidePalette.accent),
            const SizedBox(height: 32),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: SlidePalette.body,
                fontSize: 32,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _titleAndBody() {
    return Padding(
      padding: const EdgeInsets.all(88),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _heading(slide.title),
          const SizedBox(height: 36),
          Expanded(
            child: Text(
              slide.body,
              style: const TextStyle(
                color: SlidePalette.body,
                fontSize: 32,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _bullets() {
    final lines = slide.bulletLines;
    return Padding(
      padding: const EdgeInsets.all(88),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _heading(slide.title),
          const SizedBox(height: 36),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final line in lines.take(7))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 22),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 12,
                          height: 12,
                          margin: const EdgeInsets.only(top: 16, right: 24),
                          decoration: const BoxDecoration(
                            color: SlidePalette.accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            line,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: SlidePalette.body,
                              fontSize: 34,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _imageFull() {
    return Stack(
      fit: StackFit.expand,
      children: [
        _image(fit: BoxFit.cover),
        if (slide.title.trim().isNotEmpty)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.fromLTRB(72, 48, 72, 56),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x00000000), Color(0xCC000000)],
                ),
              ),
              child: Text(
                slide.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: SlidePalette.title,
                  fontSize: 44,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _imageAndText() {
    return Row(
      children: [
        Expanded(child: _image(fit: BoxFit.cover)),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(72),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _heading(slide.title, fontSize: 52),
                if (slide.body.trim().isNotEmpty) ...[
                  const SizedBox(height: 28),
                  Text(
                    slide.body,
                    maxLines: 8,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: SlidePalette.body,
                      fontSize: 28,
                      height: 1.5,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _quote() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 120, vertical: 96),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '“',
            style: TextStyle(
              color: SlidePalette.accent,
              fontSize: 120,
              height: 0.9,
              fontWeight: FontWeight.w700,
            ),
          ),
          Flexible(
            child: Text(
              slide.body,
              maxLines: 6,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: SlidePalette.title,
                fontSize: 44,
                height: 1.4,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
          if (slide.title.trim().isNotEmpty) ...[
            const SizedBox(height: 32),
            Text(
              '— ${slide.title}',
              style: const TextStyle(
                color: SlidePalette.body,
                fontSize: 26,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _heading(String text, {double fontSize = 60}) {
    return Text(
      text,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: SlidePalette.title,
        fontSize: fontSize,
        fontWeight: FontWeight.w600,
        height: 1.15,
      ),
    );
  }

  /// Resolves the slide image the same way `ShotReferenceImage` does --
  /// managed relative paths, legacy absolute paths, and legacy URLs -- and
  /// falls back to a neutral placeholder so a missing file never leaves a
  /// slide looking broken mid-pitch.
  Widget _image({required BoxFit fit}) {
    final path = slide.imagePath;
    if (path == null || path.isEmpty) return _imagePlaceholder();

    final resolved = ImageStorageService.instance.isInitialized
        ? ImageStorageService.instance.resolve(path)
        : path;

    if (resolved.startsWith('http://') || resolved.startsWith('https://')) {
      return Image.network(
        resolved,
        fit: fit,
        errorBuilder: (context, error, stackTrace) => _imagePlaceholder(),
      );
    }
    return Image.file(
      File(resolved),
      fit: fit,
      errorBuilder: (context, error, stackTrace) => _imagePlaceholder(),
    );
  }

  Widget _imagePlaceholder() {
    return Container(
      color: SlidePalette.surface,
      child: const Center(
        child: Icon(Icons.image_outlined, size: 96, color: Color(0xFF555555)),
      ),
    );
  }
}
