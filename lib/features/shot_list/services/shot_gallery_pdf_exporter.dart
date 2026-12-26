import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/pdf/pdf_export_service.dart';
import '../../schedule/data/models/schedule_enums.dart';
import '../data/models/option_value.dart';
import '../data/models/shot.dart';
import 'shot_pdf_thumbnails.dart';

/// Builds a card-grid PDF of the shot list, mirroring the on-screen Gallery
/// view (`ShotGalleryView`) rather than the spreadsheet-style table that
/// [ShotListPdfExporter] produces -- a thumbnail-first layout for
/// storyboarding/pitch handoff rather than data review.
class ShotGalleryPdfExporter {
  /// [shotsByScene] must already be grouped and ordered (use
  /// `shotsBySceneProvider`'s output); cards render flattened across scenes,
  /// same as the on-screen gallery, since each card already carries its own
  /// scene/shot badge.
  static Future<Uint8List> build({
    required String projectName,
    required Map<String, List<Shot>> shotsByScene,
    required List<OptionValue> shotSizeOptions,
    String? Function(Shot shot)? linkedImagePathFor,
  }) async {
    final shots = shotsByScene.values.expand((s) => s).toList();
    final thumbnails = await loadShotThumbnails(
      shots,
      linkedImagePathFor: linkedImagePathFor,
    );

    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.all(30),
        header: (context) =>
            PdfExportService.buildHeader(projectName, 'Shot Gallery'),
        footer: PdfExportService.buildFooter,
        build: (context) => _buildRows([
          for (final shot in shots)
            _buildCard(shot, thumbnails, shotSizeOptions,
                linkedImagePathFor?.call(shot)),
        ], _cardsPerRow(PdfPageFormat.letter)),
      ),
    );
    return doc.save();
  }

  static const double _cardWidth = 160;
  static const double _cardGap = 10;
  static const double _pageMargin = 30;

  /// How many fixed-width cards fit across [format].
  static int _cardsPerRow(PdfPageFormat format) {
    final usable = format.width - _pageMargin * 2;
    final fit = ((usable + _cardGap) / (_cardWidth + _cardGap)).floor();
    return fit < 1 ? 1 : fit;
  }

  /// Lays the cards out as one [pw.Row] per line rather than a single
  /// [pw.Wrap].
  ///
  /// A Wrap is a single MultiPage child and isn't a spanning widget, so a
  /// gallery taller than one page can never be split: MultiPage keeps opening
  /// pages without the child ever finishing, and trips its own
  /// `TooManyPagesException` guard after 20 of them. (Hit with a 2,069-shot
  /// list -- the guard lives inside an assert, so a release build instead
  /// churns pages.) One row per MultiPage child gives it something it can
  /// flow across pages, and looks the same on the page.
  static List<pw.Widget> _buildRows(List<pw.Widget> cards, int perRow) {
    final rows = <pw.Widget>[];
    for (var start = 0; start < cards.length; start += perRow) {
      final end =
          start + perRow < cards.length ? start + perRow : cards.length;
      final slice = cards.sublist(start, end);
      rows.add(pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: _cardGap),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < slice.length; i++) ...[
              if (i > 0) pw.SizedBox(width: _cardGap),
              slice[i],
            ],
          ],
        ),
      ));
    }
    return rows;
  }

  static pw.Widget _buildCard(
    Shot shot,
    Map<String, pw.MemoryImage> thumbnails,
    List<OptionValue> shotSizeOptions,
    String? linkedImagePath,
  ) {
    final ownPath = shot.referenceImageUrl;
    final imagePath = (ownPath != null && ownPath.isNotEmpty)
        ? ownPath
        : linkedImagePath;
    final image = thumbnails[imagePath];
    return pw.Container(
      width: _cardWidth,
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey400, width: 0.6),
        borderRadius: pw.BorderRadius.circular(4),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Stack(
            children: [
              pw.Container(
                width: _cardWidth,
                height: 90,
                decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                child: image != null
                    ? pw.Image(image, fit: pw.BoxFit.cover)
                    : pw.Center(
                        child: pw.Text(
                          'no image',
                          style: const pw.TextStyle(
                              fontSize: 7, color: PdfColors.grey500),
                        ),
                      ),
              ),
              pw.Positioned(
                left: 4,
                top: 4,
                child: pw.Container(
                  padding:
                      const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  decoration: pw.BoxDecoration(
                    color: const PdfColor(0, 0, 0, 0.55),
                    borderRadius: pw.BorderRadius.circular(3),
                  ),
                  child: pw.Text(
                    'SC ${shot.sceneNumber} · SH ${shot.shotNumber}',
                    style: pw.TextStyle(
                      fontSize: 7,
                      color: PdfColors.white,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
          pw.Padding(
            padding: const pw.EdgeInsets.fromLTRB(6, 5, 6, 6),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  shot.description,
                  maxLines: 2,
                  overflow: pw.TextOverflow.clip,
                  style: pw.TextStyle(
                      fontSize: 8, fontWeight: pw.FontWeight.bold),
                ),
                pw.SizedBox(height: 5),
                pw.Wrap(
                  spacing: 3,
                  runSpacing: 3,
                  children: [
                    _chip(_cameraLabel(shot)),
                    _chip(_sizeAbbrev(shot.shotType, shotSizeOptions)),
                    _chip('${shot.intExt.label} ${shot.dayNight.label}'),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _chip(String text) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 1.5),
      decoration: pw.BoxDecoration(
        color: PdfColors.grey200,
        borderRadius: pw.BorderRadius.circular(3),
      ),
      child: pw.Text(text, style: const pw.TextStyle(fontSize: 6.5)),
    );
  }

  static String _cameraLabel(Shot shot) {
    for (final eq in shot.equipment) {
      if (eq.toUpperCase().contains('CAM')) return eq;
    }
    return 'CAM A';
  }

  static String _sizeAbbrev(String key, List<OptionValue> options) {
    switch (key) {
      case 'wideShot':
        return 'WS';
      case 'mediumShot':
        return 'MS';
      case 'closeUp':
        return 'CU';
      case 'extremeCloseUp':
        return 'ECU';
      case 'twoShot':
        return '2S';
      case 'overTheShoulder':
        return 'OTS';
      case 'pov':
        return 'POV';
      case 'establishing':
        return 'EST';
      case 'insert':
        return 'INS';
      case 'other':
        return 'OTH';
      default:
        final label = options.labelFor(key);
        return label.length <= 4 ? label.toUpperCase() : label.substring(0, 4).toUpperCase();
    }
  }
}
