import 'dart:io';
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/pdf/pdf_export_service.dart';
import '../../../core/services/image_storage_service.dart';
import '../data/models/pitch_deck_slide.dart';

/// Exports a pitch deck as a 16:9 PDF, one slide per page.
///
/// Unlike the script and shot-list exporters this doesn't use the bundled
/// Courier Prime: a deck isn't a screenplay document, so it uses the PDF
/// standard Helvetica family and matches the on-screen slide's dark
/// palette (see `slide_canvas.dart`) rather than the app theme.
class PitchDeckPdfExporter {
  /// 13.333in x 7.5in at 72pt/in -- the same 16:9 shape as the editor and
  /// the PowerPoint export.
  static const pageFormat = PdfPageFormat(960, 540);

  /// Design px (the 1280x720 canvas) to PDF points.
  static const double _scale = 960 / 1280;

  static const _background = PdfColor.fromInt(0xFF121212);
  static const _surface = PdfColor.fromInt(0xFF1C1C1C);
  static const _titleColor = PdfColor.fromInt(0xFFFFFFFF);
  static const _bodyColor = PdfColor.fromInt(0xFFD4D4D4);
  static const _accent = PdfColor.fromInt(0xFFE0A45A);

  static Future<Uint8List> build({
    required String projectName,
    required List<PitchDeckSlide> slides,
  }) async {
    final doc = pw.Document(
      title: projectName,
      author: 'preCine',
      theme: await _theme(),
    );
    final images = await loadImages(slides);

    if (slides.isEmpty) {
      doc.addPage(
        pw.Page(
          pageFormat: pageFormat,
          build: (context) => pw.Container(color: _background),
        ),
      );
      return doc.save();
    }

    for (final slide in slides) {
      doc.addPage(
        pw.Page(
          pageFormat: pageFormat,
          margin: pw.EdgeInsets.zero,
          build: (context) => pw.Container(
            color: _background,
            width: double.infinity,
            height: double.infinity,
            child: _buildSlide(slide, images),
          ),
        ),
      );
    }

    return doc.save();
  }

  /// Helvetica with the bundled Courier Prime behind it as a fallback.
  ///
  /// The standard PDF fonts only cover WinAnsi, so a curly quote or an
  /// accented name typed into a slide would silently drop out. Courier
  /// Prime is a real TTF and picks up what Helvetica can't render. If the
  /// asset can't be loaded (no Flutter binding, e.g. a pure Dart caller)
  /// the export still runs on Helvetica alone rather than failing.
  static Future<pw.ThemeData?> _theme() async {
    try {
      final fonts = await PdfExportService.instance.loadFonts();
      return pw.ThemeData.withFont(
        base: pw.Font.helvetica(),
        bold: pw.Font.helveticaBold(),
        italic: pw.Font.helveticaOblique(),
        boldItalic: pw.Font.helveticaBoldOblique(),
        fontFallback: [
          fonts.courier,
          fonts.courierBold,
          fonts.courierItalic,
          fonts.courierBoldItalic,
        ],
      );
    } catch (_) {
      return null;
    }
  }

  /// Preloads each distinct slide image once, keyed by stored path.
  static Future<Map<String, pw.MemoryImage>> loadImages(
    List<PitchDeckSlide> slides,
  ) async {
    final images = <String, pw.MemoryImage>{};
    for (final slide in slides) {
      final path = slide.imagePath;
      if (!slide.layout.usesImage ||
          path == null ||
          path.isEmpty ||
          images.containsKey(path)) {
        continue;
      }
      final resolved = ImageStorageService.instance.isInitialized
          ? ImageStorageService.instance.resolve(path)
          : path;
      if (resolved.startsWith('http')) continue;
      try {
        final file = File(resolved);
        if (file.existsSync()) {
          images[path] = pw.MemoryImage(await file.readAsBytes());
        }
      } catch (_) {
        // Missing files fall back to the placeholder block.
      }
    }
    return images;
  }

  static pw.Widget _buildSlide(
    PitchDeckSlide slide,
    Map<String, pw.MemoryImage> images,
  ) {
    switch (slide.layout) {
      case PitchDeckSlideLayout.titleSlide:
        return _titleSlide(slide);
      case PitchDeckSlideLayout.titleAndBody:
        return _titleAndBody(slide);
      case PitchDeckSlideLayout.bullets:
        return _bullets(slide);
      case PitchDeckSlideLayout.imageFull:
        return _imageFull(slide, images);
      case PitchDeckSlideLayout.imageAndText:
        return _imageAndText(slide, images);
      case PitchDeckSlideLayout.quote:
        return _quote(slide);
    }
  }

  static pw.Widget _titleSlide(PitchDeckSlide slide) {
    final subtitle = slide.body.trim();
    return pw.Padding(
      padding: _pad(96),
      child: pw.Column(
        mainAxisAlignment: pw.MainAxisAlignment.center,
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Text(
            slide.title,
            textAlign: pw.TextAlign.center,
            style: _style(84, color: _titleColor, bold: true),
          ),
          if (subtitle.isNotEmpty) ...[
            pw.SizedBox(height: 32 * _scale),
            pw.Container(width: 96 * _scale, height: 3, color: _accent),
            pw.SizedBox(height: 32 * _scale),
            pw.Text(
              subtitle,
              textAlign: pw.TextAlign.center,
              maxLines: 3,
              style: _style(32, color: _bodyColor),
            ),
          ],
        ],
      ),
    );
  }

  static pw.Widget _titleAndBody(PitchDeckSlide slide) {
    return pw.Padding(
      padding: _pad(88),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(slide.title,
              maxLines: 2, style: _style(60, color: _titleColor, bold: true)),
          pw.SizedBox(height: 36 * _scale),
          pw.Expanded(
            child: pw.Text(slide.body, style: _style(32, color: _bodyColor)),
          ),
        ],
      ),
    );
  }

  static pw.Widget _bullets(PitchDeckSlide slide) {
    return pw.Padding(
      padding: _pad(88),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(slide.title,
              maxLines: 2, style: _style(60, color: _titleColor, bold: true)),
          pw.SizedBox(height: 36 * _scale),
          for (final line in slide.bulletLines.take(7))
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 22 * _scale),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Container(
                    width: 10 * _scale,
                    height: 10 * _scale,
                    margin: const pw.EdgeInsets.only(
                        top: 14 * _scale, right: 20 * _scale),
                    decoration: const pw.BoxDecoration(
                      color: _accent,
                      shape: pw.BoxShape.circle,
                    ),
                  ),
                  pw.Expanded(
                    child: pw.Text(line,
                        maxLines: 2, style: _style(34, color: _bodyColor)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  static pw.Widget _imageFull(
    PitchDeckSlide slide,
    Map<String, pw.MemoryImage> images,
  ) {
    return pw.Stack(
      fit: pw.StackFit.expand,
      children: [
        _image(slide, images, fit: pw.BoxFit.cover),
        if (slide.title.trim().isNotEmpty)
          pw.Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: pw.Container(
              width: pageFormat.width,
              padding: const pw.EdgeInsets.fromLTRB(
                  72 * _scale, 28 * _scale, 72 * _scale, 40 * _scale),
              color: const PdfColor.fromInt(0xCC000000),
              child: pw.Text(slide.title,
                  maxLines: 2,
                  style: _style(44, color: _titleColor, bold: true)),
            ),
          ),
      ],
    );
  }

  static pw.Widget _imageAndText(
    PitchDeckSlide slide,
    Map<String, pw.MemoryImage> images,
  ) {
    return pw.Row(
      children: [
        pw.Expanded(
          child: pw.SizedBox(
            height: pageFormat.height,
            child: _image(slide, images, fit: pw.BoxFit.cover),
          ),
        ),
        pw.Expanded(
          child: pw.Padding(
            padding: _pad(72),
            child: pw.Column(
              mainAxisAlignment: pw.MainAxisAlignment.center,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(slide.title,
                    maxLines: 3,
                    style: _style(52, color: _titleColor, bold: true)),
                if (slide.body.trim().isNotEmpty) ...[
                  pw.SizedBox(height: 28 * _scale),
                  pw.Text(slide.body,
                      maxLines: 8, style: _style(28, color: _bodyColor)),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  static pw.Widget _quote(PitchDeckSlide slide) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(
          horizontal: 120 * _scale, vertical: 96 * _scale),
      child: pw.Column(
        mainAxisAlignment: pw.MainAxisAlignment.center,
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text('"', style: _style(110, color: _accent, bold: true)),
          pw.Flexible(
            child: pw.Text(
              slide.body,
              maxLines: 6,
              style: _style(44, color: _titleColor, italic: true),
            ),
          ),
          pw.SizedBox(height: 24 * _scale),
          if (slide.title.trim().isNotEmpty)
            pw.Text('- ${slide.title}', style: _style(26, color: _bodyColor)),
        ],
      ),
    );
  }

  static pw.Widget _image(
    PitchDeckSlide slide,
    Map<String, pw.MemoryImage> images, {
    required pw.BoxFit fit,
  }) {
    final image = images[slide.imagePath];
    if (image == null) {
      return pw.Container(color: _surface);
    }
    return pw.Image(image, fit: fit);
  }

  static pw.EdgeInsets _pad(double designPx) =>
      pw.EdgeInsets.all(designPx * _scale);

  static pw.TextStyle _style(
    double designPx, {
    required PdfColor color,
    bool bold = false,
    bool italic = false,
  }) {
    return pw.TextStyle(
      fontSize: designPx * _scale,
      color: color,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
      fontStyle: italic ? pw.FontStyle.italic : pw.FontStyle.normal,
      lineSpacing: 2,
    );
  }
}
