import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;

import '../../../core/services/image_storage_service.dart';
import '../data/models/pitch_deck_slide.dart';
import 'slide_image_size.dart';

/// Exports a pitch deck as a real, editable PowerPoint file.
///
/// A `.pptx` is a zip of OOXML parts, and `archive` is already a project
/// dependency, so the parts are written directly rather than pulling in a
/// third-party generator. Slides are built from plain shapes (text boxes
/// and pictures) rather than placeholder inheritance, which keeps the
/// master and layout minimal while still opening cleanly in PowerPoint,
/// Keynote, and Google Slides.
///
/// Geometry reuses the on-screen slide's 1280x720 design space (see
/// `slide_canvas.dart`): 1 design px is exactly 9525 EMU, and a design px
/// of font size is exactly 75 hundredths of a point, so the exported deck
/// matches what the editor showed.
class PitchDeckPptxExporter {
  /// EMU per design pixel (1 px at 96 dpi).
  static const int emuPerPx = 9525;

  /// 16:9 slide, 13.333in x 7.5in.
  static const int slideWidthEmu = 12192000;
  static const int slideHeightEmu = 6858000;

  static const String _bgColor = '121212';
  static const String _titleColor = 'FFFFFF';
  static const String _bodyColor = 'D4D4D4';
  static const String _accentColor = 'E0A45A';
  static const String _typeface = 'Helvetica';

  static const _relNs =
      'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  static const _pkgRelNs =
      'http://schemas.openxmlformats.org/package/2006/relationships';

  static Future<Uint8List> build({
    required String projectName,
    required List<PitchDeckSlide> slides,
  }) async {
    final media = await _loadMedia(slides);
    final archive = Archive();

    void addFile(String path, String contents) {
      final bytes = utf8.encode(contents);
      archive.addFile(ArchiveFile(path, bytes.length, bytes));
    }

    // --- media -------------------------------------------------------------
    for (final entry in media.entries) {
      final asset = entry.value;
      archive.addFile(
        ArchiveFile('ppt/media/${asset.filename}', asset.bytes.length,
            asset.bytes),
      );
    }

    // --- package plumbing --------------------------------------------------
    addFile('[Content_Types].xml', _contentTypes(slides.length, media.values));
    addFile('_rels/.rels', _packageRels());
    addFile('docProps/core.xml', _coreProps(projectName));
    addFile('docProps/app.xml', _appProps(projectName, slides.length));
    addFile('ppt/presentation.xml', _presentation(slides.length));
    addFile('ppt/_rels/presentation.xml.rels', _presentationRels(slides.length));
    addFile('ppt/theme/theme1.xml', _theme());
    addFile('ppt/slideMasters/slideMaster1.xml', _slideMaster());
    addFile('ppt/slideMasters/_rels/slideMaster1.xml.rels', _slideMasterRels());
    addFile('ppt/slideLayouts/slideLayout1.xml', _slideLayout());
    addFile('ppt/slideLayouts/_rels/slideLayout1.xml.rels', _slideLayoutRels());
    addFile('ppt/notesMasters/notesMaster1.xml', _notesMaster());
    addFile('ppt/notesMasters/_rels/notesMaster1.xml.rels', _notesMasterRels());

    // --- slides ------------------------------------------------------------
    for (var i = 0; i < slides.length; i++) {
      final slide = slides[i];
      final number = i + 1;
      final asset = _assetFor(slide, media);

      addFile('ppt/slides/slide$number.xml', _slideXml(slide, asset));
      addFile('ppt/slides/_rels/slide$number.xml.rels',
          _slideRels(number, asset));
      addFile('ppt/notesSlides/notesSlide$number.xml',
          _notesSlideXml(slide, number));
      addFile('ppt/notesSlides/_rels/notesSlide$number.xml.rels',
          _notesSlideRels(number));
    }

    final zipped = ZipEncoder().encode(archive);
    if (zipped == null) {
      throw StateError('Failed to encode the PowerPoint archive');
    }
    return Uint8List.fromList(zipped);
  }

  // --- media -------------------------------------------------------------

  /// Reads every distinct slide image once, keyed by its stored path.
  static Future<Map<String, _MediaAsset>> _loadMedia(
    List<PitchDeckSlide> slides,
  ) async {
    final media = <String, _MediaAsset>{};
    var index = 0;
    for (final slide in slides) {
      final path = slide.imagePath;
      if (!slide.layout.usesImage ||
          path == null ||
          path.isEmpty ||
          media.containsKey(path)) {
        continue;
      }
      final resolved = ImageStorageService.instance.isInitialized
          ? ImageStorageService.instance.resolve(path)
          : path;
      if (resolved.startsWith('http')) continue;
      try {
        final file = File(resolved);
        if (!file.existsSync()) continue;
        final bytes = await file.readAsBytes();
        final extension = _mediaExtension(resolved);
        index++;
        media[path] = _MediaAsset(
          filename: 'image$index.$extension',
          bytes: bytes,
          size: readImageSize(bytes),
        );
      } catch (_) {
        // A missing or unreadable image just leaves that slide text-only.
      }
    }
    return media;
  }

  static _MediaAsset? _assetFor(
    PitchDeckSlide slide,
    Map<String, _MediaAsset> media,
  ) {
    final path = slide.imagePath;
    if (!slide.layout.usesImage || path == null) return null;
    return media[path];
  }

  static String _mediaExtension(String path) {
    final extension = p.extension(path).toLowerCase().replaceAll('.', '');
    switch (extension) {
      case 'jpg':
      case 'jpeg':
        return 'jpeg';
      case 'gif':
        return 'gif';
      default:
        return 'png';
    }
  }

  // --- slide bodies ------------------------------------------------------

  static String _slideXml(PitchDeckSlide slide, _MediaAsset? asset) {
    final shapes = StringBuffer();
    var id = 2;

    switch (slide.layout) {
      case PitchDeckSlideLayout.titleSlide:
        shapes.write(_textBox(
          id: id++,
          name: 'Title',
          x: 96,
          y: 210,
          w: 1088,
          h: 180,
          paragraphs: [
            _Para(slide.title,
                sizePx: 84, bold: true, color: _titleColor, align: 'ctr'),
          ],
        ));
        shapes.write(_rect(
          id: id++,
          name: 'Rule',
          x: 592,
          y: 414,
          w: 96,
          h: 4,
          color: _accentColor,
        ));
        if (slide.body.trim().isNotEmpty) {
          shapes.write(_textBox(
            id: id++,
            name: 'Subtitle',
            x: 160,
            y: 448,
            w: 960,
            h: 140,
            paragraphs: [
              _Para(slide.body,
                  sizePx: 32, color: _bodyColor, align: 'ctr'),
            ],
          ));
        }
        break;

      case PitchDeckSlideLayout.titleAndBody:
        shapes.write(_heading(id++, slide.title));
        shapes.write(_textBox(
          id: id++,
          name: 'Body',
          x: 88,
          y: 274,
          w: 1104,
          h: 358,
          paragraphs: [_Para(slide.body, sizePx: 32, color: _bodyColor)],
        ));
        break;

      case PitchDeckSlideLayout.bullets:
        shapes.write(_heading(id++, slide.title));
        shapes.write(_textBox(
          id: id++,
          name: 'Bullets',
          x: 88,
          y: 274,
          w: 1104,
          h: 358,
          paragraphs: [
            for (final line in slide.bulletLines.take(7))
              _Para(line, sizePx: 34, color: _bodyColor, bullet: true),
          ],
        ));
        break;

      case PitchDeckSlideLayout.imageFull:
        if (asset != null) {
          shapes.write(_picture(
            id: id++,
            relId: 'rId2',
            x: 0,
            y: 0,
            w: 1280,
            h: 720,
            asset: asset,
          ));
        }
        if (slide.title.trim().isNotEmpty) {
          shapes.write(_textBox(
            id: id++,
            name: 'Caption',
            x: 72,
            y: 588,
            w: 1136,
            h: 80,
            paragraphs: [
              _Para(slide.title,
                  sizePx: 44, bold: true, color: _titleColor),
            ],
          ));
        }
        break;

      case PitchDeckSlideLayout.imageAndText:
        if (asset != null) {
          shapes.write(_picture(
            id: id++,
            relId: 'rId2',
            x: 0,
            y: 0,
            w: 640,
            h: 720,
            asset: asset,
          ));
        }
        shapes.write(_textBox(
          id: id++,
          name: 'Heading',
          x: 712,
          y: 224,
          w: 496,
          h: 130,
          paragraphs: [
            _Para(slide.title, sizePx: 52, bold: true, color: _titleColor),
          ],
        ));
        if (slide.body.trim().isNotEmpty) {
          shapes.write(_textBox(
            id: id++,
            name: 'Body',
            x: 712,
            y: 366,
            w: 496,
            h: 260,
            paragraphs: [_Para(slide.body, sizePx: 28, color: _bodyColor)],
          ));
        }
        break;

      case PitchDeckSlideLayout.quote:
        shapes.write(_textBox(
          id: id++,
          name: 'Quote',
          x: 120,
          y: 190,
          w: 1040,
          h: 300,
          paragraphs: [
            _Para(slide.body,
                sizePx: 44, italic: true, color: _titleColor),
          ],
        ));
        if (slide.title.trim().isNotEmpty) {
          shapes.write(_textBox(
            id: id++,
            name: 'Attribution',
            x: 120,
            y: 512,
            w: 1040,
            h: 70,
            paragraphs: [
              _Para('— ${slide.title}', sizePx: 26, color: _bodyColor),
            ],
          ));
        }
        break;
    }

    return '${_xmlHeader()}'
        '<p:sld xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
        'xmlns:r="$_relNs" '
        'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">'
        '<p:cSld>'
        '<p:bg><p:bgPr><a:solidFill><a:srgbClr val="$_bgColor"/></a:solidFill>'
        '<a:effectLst/></p:bgPr></p:bg>'
        '<p:spTree>${_treeHeader()}$shapes</p:spTree>'
        '</p:cSld>'
        '<p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr>'
        '</p:sld>';
  }

  static String _heading(int id, String text) => _textBox(
        id: id,
        name: 'Heading',
        x: 88,
        y: 88,
        w: 1104,
        h: 150,
        paragraphs: [_Para(text, sizePx: 60, bold: true, color: _titleColor)],
      );

  // --- shape builders ----------------------------------------------------

  static String _textBox({
    required int id,
    required String name,
    required num x,
    required num y,
    required num w,
    required num h,
    required List<_Para> paragraphs,
  }) {
    final body = StringBuffer();
    for (final para in paragraphs) {
      body.write(para.toXml());
    }
    // An empty shape still needs one paragraph to be schema-valid.
    if (paragraphs.isEmpty) body.write('<a:p/>');

    return '<p:sp>'
        '<p:nvSpPr><p:cNvPr id="$id" name="${_escape(name)}"/>'
        '<p:cNvSpPr txBox="1"/><p:nvPr/></p:nvSpPr>'
        '<p:spPr>${_xfrm(x, y, w, h)}'
        '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom><a:noFill/></p:spPr>'
        '<p:txBody>'
        '<a:bodyPr wrap="square" anchor="t"><a:normAutofit/></a:bodyPr>'
        '<a:lstStyle/>$body'
        '</p:txBody>'
        '</p:sp>';
  }

  static String _rect({
    required int id,
    required String name,
    required num x,
    required num y,
    required num w,
    required num h,
    required String color,
  }) {
    return '<p:sp>'
        '<p:nvSpPr><p:cNvPr id="$id" name="${_escape(name)}"/>'
        '<p:cNvSpPr/><p:nvPr/></p:nvSpPr>'
        '<p:spPr>${_xfrm(x, y, w, h)}'
        '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom>'
        '<a:solidFill><a:srgbClr val="$color"/></a:solidFill></p:spPr>'
        '<p:txBody><a:bodyPr/><a:lstStyle/><a:p/></p:txBody>'
        '</p:sp>';
  }

  static String _picture({
    required int id,
    required String relId,
    required num x,
    required num y,
    required num w,
    required num h,
    required _MediaAsset asset,
  }) {
    return '<p:pic>'
        '<p:nvPicPr><p:cNvPr id="$id" name="Image"/>'
        '<p:cNvPicPr><a:picLocks noChangeAspect="1"/></p:cNvPicPr>'
        '<p:nvPr/></p:nvPicPr>'
        '<p:blipFill><a:blip r:embed="$relId"/>'
        '${_srcRect(asset, w / h)}'
        '<a:stretch><a:fillRect/></a:stretch></p:blipFill>'
        '<p:spPr>${_xfrm(x, y, w, h)}'
        '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></p:spPr>'
        '</p:pic>';
  }

  /// Crops the source image so it fills the target box without distorting
  /// (the equivalent of `BoxFit.cover`). Offsets are in thousandths of a
  /// percent of the source. Images whose size couldn't be read are left
  /// uncropped and simply stretch.
  static String _srcRect(_MediaAsset asset, double targetAspect) {
    final size = asset.size;
    if (size == null || size.width <= 0 || size.height <= 0) return '';
    final imageAspect = size.aspectRatio;
    if ((imageAspect - targetAspect).abs() < 0.001) return '';

    if (imageAspect > targetAspect) {
      final trim = ((1 - targetAspect / imageAspect) / 2 * 100000).round();
      return '<a:srcRect l="$trim" r="$trim"/>';
    }
    final trim = ((1 - imageAspect / targetAspect) / 2 * 100000).round();
    return '<a:srcRect t="$trim" b="$trim"/>';
  }

  static String _xfrm(num x, num y, num w, num h) =>
      '<a:xfrm><a:off x="${(x * emuPerPx).round()}" '
      'y="${(y * emuPerPx).round()}"/>'
      '<a:ext cx="${(w * emuPerPx).round()}" '
      'cy="${(h * emuPerPx).round()}"/></a:xfrm>';

  static String _treeHeader() =>
      '<p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/>'
      '</p:nvGrpSpPr>'
      '<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/>'
      '<a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>';

  // --- package parts -----------------------------------------------------

  static String _xmlHeader() =>
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';

  static String _contentTypes(int slideCount, Iterable<_MediaAsset> media) {
    final extensions = <String>{
      for (final asset in media) p.extension(asset.filename).replaceAll('.', ''),
    };
    final defaults = StringBuffer()
      ..write('<Default Extension="rels" '
          'ContentType="application/vnd.openxmlformats-package.relationships+xml"/>')
      ..write('<Default Extension="xml" ContentType="application/xml"/>');
    for (final extension in extensions) {
      final type = extension == 'jpeg'
          ? 'image/jpeg'
          : extension == 'gif'
              ? 'image/gif'
              : 'image/png';
      defaults.write('<Default Extension="$extension" ContentType="$type"/>');
    }

    const ns = 'application/vnd.openxmlformats-officedocument.presentationml';
    final overrides = StringBuffer()
      ..write('<Override PartName="/ppt/presentation.xml" '
          'ContentType="$ns.presentation.main+xml"/>')
      ..write('<Override PartName="/ppt/slideMasters/slideMaster1.xml" '
          'ContentType="$ns.slideMaster+xml"/>')
      ..write('<Override PartName="/ppt/slideLayouts/slideLayout1.xml" '
          'ContentType="$ns.slideLayout+xml"/>')
      ..write('<Override PartName="/ppt/notesMasters/notesMaster1.xml" '
          'ContentType="$ns.notesMaster+xml"/>')
      ..write('<Override PartName="/ppt/theme/theme1.xml" '
          'ContentType="application/vnd.openxmlformats-officedocument.theme+xml"/>')
      ..write('<Override PartName="/docProps/core.xml" '
          'ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>')
      ..write('<Override PartName="/docProps/app.xml" '
          'ContentType="application/vnd.openxmlformats-officedocument.extended-properties+xml"/>');
    for (var i = 1; i <= slideCount; i++) {
      overrides
        ..write('<Override PartName="/ppt/slides/slide$i.xml" '
            'ContentType="$ns.slide+xml"/>')
        ..write('<Override PartName="/ppt/notesSlides/notesSlide$i.xml" '
            'ContentType="$ns.notesSlide+xml"/>');
    }

    return '${_xmlHeader()}'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '$defaults$overrides</Types>';
  }

  static String _packageRels() {
    return '${_xmlHeader()}<Relationships xmlns="$_pkgRelNs">'
        '<Relationship Id="rId1" Type="$_relNs/officeDocument" '
        'Target="ppt/presentation.xml"/>'
        '<Relationship Id="rId2" '
        'Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" '
        'Target="docProps/core.xml"/>'
        '<Relationship Id="rId3" Type="$_relNs/extended-properties" '
        'Target="docProps/app.xml"/>'
        '</Relationships>';
  }

  static String _presentation(int slideCount) {
    final slideIds = StringBuffer();
    for (var i = 1; i <= slideCount; i++) {
      slideIds.write('<p:sldId id="${255 + i}" r:id="rId${i + 2}"/>');
    }
    return '${_xmlHeader()}'
        '<p:presentation xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
        'xmlns:r="$_relNs" '
        'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" '
        'saveSubsetFonts="1">'
        '<p:sldMasterIdLst><p:sldMasterId id="2147483648" r:id="rId1"/>'
        '</p:sldMasterIdLst>'
        '<p:notesMasterIdLst><p:notesMasterId r:id="rId2"/>'
        '</p:notesMasterIdLst>'
        '<p:sldIdLst>$slideIds</p:sldIdLst>'
        '<p:sldSz cx="$slideWidthEmu" cy="$slideHeightEmu"/>'
        '<p:notesSz cx="6858000" cy="9144000"/>'
        '</p:presentation>';
  }

  static String _presentationRels(int slideCount) {
    final rels = StringBuffer()
      ..write('<Relationship Id="rId1" Type="$_relNs/slideMaster" '
          'Target="slideMasters/slideMaster1.xml"/>')
      ..write('<Relationship Id="rId2" Type="$_relNs/notesMaster" '
          'Target="notesMasters/notesMaster1.xml"/>');
    for (var i = 1; i <= slideCount; i++) {
      rels.write('<Relationship Id="rId${i + 2}" Type="$_relNs/slide" '
          'Target="slides/slide$i.xml"/>');
    }
    return '${_xmlHeader()}<Relationships xmlns="$_pkgRelNs">$rels'
        '</Relationships>';
  }

  static String _slideRels(int number, _MediaAsset? asset) {
    final rels = StringBuffer()
      ..write('<Relationship Id="rId1" Type="$_relNs/slideLayout" '
          'Target="../slideLayouts/slideLayout1.xml"/>');
    if (asset != null) {
      rels.write('<Relationship Id="rId2" Type="$_relNs/image" '
          'Target="../media/${asset.filename}"/>');
    }
    rels.write('<Relationship Id="rId3" Type="$_relNs/notesSlide" '
        'Target="../notesSlides/notesSlide$number.xml"/>');
    return '${_xmlHeader()}<Relationships xmlns="$_pkgRelNs">$rels'
        '</Relationships>';
  }

  static String _slideMaster() {
    return '${_xmlHeader()}'
        '<p:sldMaster xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
        'xmlns:r="$_relNs" '
        'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">'
        '<p:cSld>'
        '<p:bg><p:bgPr><a:solidFill><a:srgbClr val="$_bgColor"/></a:solidFill>'
        '<a:effectLst/></p:bgPr></p:bg>'
        '<p:spTree>${_treeHeader()}</p:spTree>'
        '</p:cSld>'
        '${_clrMap()}'
        '<p:sldLayoutIdLst><p:sldLayoutId id="2147483649" r:id="rId1"/>'
        '</p:sldLayoutIdLst>'
        '${_txStyles()}'
        '</p:sldMaster>';
  }

  static String _slideMasterRels() {
    return '${_xmlHeader()}<Relationships xmlns="$_pkgRelNs">'
        '<Relationship Id="rId1" Type="$_relNs/slideLayout" '
        'Target="../slideLayouts/slideLayout1.xml"/>'
        '<Relationship Id="rId2" Type="$_relNs/theme" '
        'Target="../theme/theme1.xml"/>'
        '</Relationships>';
  }

  static String _slideLayout() {
    return '${_xmlHeader()}'
        '<p:sldLayout xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
        'xmlns:r="$_relNs" '
        'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" '
        'type="blank" preserve="1">'
        '<p:cSld name="Blank"><p:spTree>${_treeHeader()}</p:spTree></p:cSld>'
        '<p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr>'
        '</p:sldLayout>';
  }

  static String _slideLayoutRels() {
    return '${_xmlHeader()}<Relationships xmlns="$_pkgRelNs">'
        '<Relationship Id="rId1" Type="$_relNs/slideMaster" '
        'Target="../slideMasters/slideMaster1.xml"/>'
        '</Relationships>';
  }

  static String _notesMaster() {
    return '${_xmlHeader()}'
        '<p:notesMaster xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
        'xmlns:r="$_relNs" '
        'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">'
        '<p:cSld><p:spTree>${_treeHeader()}</p:spTree></p:cSld>'
        '${_clrMap()}'
        '</p:notesMaster>';
  }

  static String _notesMasterRels() {
    return '${_xmlHeader()}<Relationships xmlns="$_pkgRelNs">'
        '<Relationship Id="rId1" Type="$_relNs/theme" '
        'Target="../theme/theme1.xml"/>'
        '</Relationships>';
  }

  static String _notesSlideXml(PitchDeckSlide slide, int number) {
    final notes = slide.speakerNotes.trim();
    final para = _Para(notes.isEmpty ? '' : notes, sizePx: 16).toXml();
    return '${_xmlHeader()}'
        '<p:notes xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
        'xmlns:r="$_relNs" '
        'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">'
        '<p:cSld><p:spTree>${_treeHeader()}'
        '<p:sp>'
        '<p:nvSpPr><p:cNvPr id="2" name="Notes Placeholder $number"/>'
        '<p:cNvSpPr><a:spLocks noGrp="1"/></p:cNvSpPr>'
        '<p:nvPr><p:ph type="body" idx="1"/></p:nvPr></p:nvSpPr>'
        '<p:spPr/>'
        '<p:txBody><a:bodyPr/><a:lstStyle/>$para</p:txBody>'
        '</p:sp>'
        '</p:spTree></p:cSld>'
        '<p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr>'
        '</p:notes>';
  }

  static String _notesSlideRels(int number) {
    return '${_xmlHeader()}<Relationships xmlns="$_pkgRelNs">'
        '<Relationship Id="rId1" Type="$_relNs/notesMaster" '
        'Target="../notesMasters/notesMaster1.xml"/>'
        '<Relationship Id="rId2" Type="$_relNs/slide" '
        'Target="../slides/slide$number.xml"/>'
        '</Relationships>';
  }

  static String _clrMap() =>
      '<p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" '
      'accent2="accent2" accent3="accent3" accent4="accent4" '
      'accent5="accent5" accent6="accent6" hlink="hlink" '
      'folHlink="folHlink"/>';

  /// Master text styles. PowerPoint tolerates these being empty, but some
  /// readers (Keynote in particular) expect the element to exist.
  static String _txStyles() =>
      '<p:txStyles><p:titleStyle/><p:bodyStyle/><p:otherStyle/></p:txStyles>';

  static String _theme() {
    const fill = '<a:solidFill><a:schemeClr val="phClr"/></a:solidFill>';
    const line = '<a:ln w="9525" cap="flat" cmpd="sng" algn="ctr">'
        '<a:solidFill><a:schemeClr val="phClr"/></a:solidFill>'
        '<a:prstDash val="solid"/></a:ln>';
    return '${_xmlHeader()}'
        '<a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
        'name="preCine">'
        '<a:themeElements>'
        '<a:clrScheme name="preCine">'
        '<a:dk1><a:srgbClr val="000000"/></a:dk1>'
        '<a:lt1><a:srgbClr val="FFFFFF"/></a:lt1>'
        '<a:dk2><a:srgbClr val="121212"/></a:dk2>'
        '<a:lt2><a:srgbClr val="EEEEEE"/></a:lt2>'
        '<a:accent1><a:srgbClr val="$_accentColor"/></a:accent1>'
        '<a:accent2><a:srgbClr val="2196F3"/></a:accent2>'
        '<a:accent3><a:srgbClr val="9C27B0"/></a:accent3>'
        '<a:accent4><a:srgbClr val="4CAF50"/></a:accent4>'
        '<a:accent5><a:srgbClr val="FF9800"/></a:accent5>'
        '<a:accent6><a:srgbClr val="F44336"/></a:accent6>'
        '<a:hlink><a:srgbClr val="2383E2"/></a:hlink>'
        '<a:folHlink><a:srgbClr val="9C27B0"/></a:folHlink>'
        '</a:clrScheme>'
        '<a:fontScheme name="preCine">'
        '<a:majorFont><a:latin typeface="$_typeface"/><a:ea typeface=""/>'
        '<a:cs typeface=""/></a:majorFont>'
        '<a:minorFont><a:latin typeface="$_typeface"/><a:ea typeface=""/>'
        '<a:cs typeface=""/></a:minorFont>'
        '</a:fontScheme>'
        '<a:fmtScheme name="preCine">'
        '<a:fillStyleLst>$fill$fill$fill</a:fillStyleLst>'
        '<a:lnStyleLst>$line$line$line</a:lnStyleLst>'
        '<a:effectStyleLst>'
        '<a:effectStyle><a:effectLst/></a:effectStyle>'
        '<a:effectStyle><a:effectLst/></a:effectStyle>'
        '<a:effectStyle><a:effectLst/></a:effectStyle>'
        '</a:effectStyleLst>'
        '<a:bgFillStyleLst>$fill$fill$fill</a:bgFillStyleLst>'
        '</a:fmtScheme>'
        '</a:themeElements>'
        '<a:objectDefaults/><a:extraClrSchemeLst/>'
        '</a:theme>';
  }

  static String _coreProps(String projectName) {
    final now = DateTime.now().toUtc().toIso8601String().split('.').first;
    return '${_xmlHeader()}'
        '<cp:coreProperties '
        'xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" '
        'xmlns:dc="http://purl.org/dc/elements/1.1/" '
        'xmlns:dcterms="http://purl.org/dc/terms/" '
        'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">'
        '<dc:title>${_escape(projectName)}</dc:title>'
        '<dc:creator>preCine</dc:creator>'
        '<cp:lastModifiedBy>preCine</cp:lastModifiedBy>'
        '<dcterms:created xsi:type="dcterms:W3CDTF">${now}Z</dcterms:created>'
        '<dcterms:modified xsi:type="dcterms:W3CDTF">${now}Z</dcterms:modified>'
        '</cp:coreProperties>';
  }

  static String _appProps(String projectName, int slideCount) {
    return '${_xmlHeader()}'
        '<Properties '
        'xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties" '
        'xmlns:vt="http://schemas.openxmlformats.org/officeDocument/2006/docPropsVTypes">'
        '<Application>preCine</Application>'
        '<Slides>$slideCount</Slides>'
        '<TitlesOfParts><vt:vector size="1" baseType="lpstr">'
        '<vt:lpstr>${_escape(projectName)}</vt:lpstr>'
        '</vt:vector></TitlesOfParts>'
        '</Properties>';
  }

  static String _escape(String value) => value
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');
}

/// One image part of the package.
class _MediaAsset {
  final String filename;
  final Uint8List bytes;
  final SlideImageSize? size;

  const _MediaAsset({
    required this.filename,
    required this.bytes,
    required this.size,
  });
}

/// A paragraph of slide text. Newlines inside [text] become separate
/// paragraphs so multi-line body copy keeps its shape in PowerPoint.
class _Para {
  final String text;
  final int sizePx;
  final bool bold;
  final bool italic;
  final String color;
  final String? align;
  final bool bullet;

  const _Para(
    this.text, {
    required this.sizePx,
    this.bold = false,
    this.italic = false,
    this.color = 'FFFFFF',
    this.align,
    this.bullet = false,
  });

  /// Design px -> hundredths of a point (1 px at 96 dpi is 0.75 pt).
  int get _sz => sizePx * 75;

  String toXml() {
    final lines = text.split('\n');
    final buffer = StringBuffer();
    for (final line in lines) {
      final props = StringBuffer('<a:pPr');
      if (align != null) props.write(' algn="$align"');
      props.write('>');
      if (bullet) {
        props.write('<a:buClr><a:srgbClr val="'
            '${PitchDeckPptxExporter._accentColor}"/></a:buClr>'
            '<a:buChar char="•"/>');
      } else {
        props.write('<a:buNone/>');
      }
      props.write('</a:pPr>');

      buffer.write('<a:p>$props');
      if (line.isNotEmpty) {
        buffer
          ..write('<a:r><a:rPr lang="en-US" sz="$_sz"')
          ..write(bold ? ' b="1"' : '')
          ..write(italic ? ' i="1"' : '')
          ..write(' dirty="0">')
          ..write('<a:solidFill><a:srgbClr val="$color"/></a:solidFill>')
          ..write('<a:latin typeface="${PitchDeckPptxExporter._typeface}"/>')
          ..write('</a:rPr>')
          ..write('<a:t>${PitchDeckPptxExporter._escape(line)}</a:t></a:r>');
      }
      buffer.write('</a:p>');
    }
    return buffer.toString();
  }
}
