import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../../../core/services/image_storage_service.dart';
import '../data/models/pitch_deck_slide.dart';

/// Exports a pitch deck as one self-contained HTML file.
///
/// Images are inlined as data URIs and all styling and navigation is
/// embedded, so the result is a single file that can be emailed and opened
/// in any browser with no ProDraft, no PowerPoint, and no network. Arrow
/// keys, click, and swipe move between slides; `S` toggles speaker notes.
class PitchDeckHtmlExporter {
  static Future<String> build({
    required String projectName,
    required List<PitchDeckSlide> slides,
  }) async {
    final images = await _loadImages(slides);
    final buffer = StringBuffer();

    for (var i = 0; i < slides.length; i++) {
      buffer.write(_slideHtml(slides[i], images, i));
    }

    return '<!doctype html>\n'
        '<html lang="en">\n<head>\n'
        '<meta charset="utf-8">\n'
        '<meta name="viewport" content="width=device-width,initial-scale=1">\n'
        '<title>${_escape(projectName)}</title>\n'
        '<style>${_css()}</style>\n'
        '</head>\n<body>\n'
        '<div class="deck" id="deck">$buffer</div>\n'
        '<div class="hud"><span id="counter">1 / ${slides.length}</span>'
        '<span class="hint">← → to move · S for notes</span></div>\n'
        '<div class="notes" id="notes" hidden></div>\n'
        '<script>${_script()}</script>\n'
        '</body>\n</html>\n';
  }

  /// Convenience wrapper for callers that want bytes to share or save.
  static Future<Uint8List> buildBytes({
    required String projectName,
    required List<PitchDeckSlide> slides,
  }) async {
    final html = await build(projectName: projectName, slides: slides);
    return Uint8List.fromList(utf8.encode(html));
  }

  static Future<Map<String, String>> _loadImages(
    List<PitchDeckSlide> slides,
  ) async {
    final images = <String, String>{};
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
      // Remote images stay as plain URLs -- inlining them would mean a
      // network fetch here, and the file is meant to work offline.
      if (resolved.startsWith('http')) {
        images[path] = resolved;
        continue;
      }
      try {
        final file = File(resolved);
        if (!file.existsSync()) continue;
        final bytes = await file.readAsBytes();
        images[path] = 'data:${_mimeType(resolved)};base64,'
            '${base64Encode(bytes)}';
      } catch (_) {
        // Missing files render as an empty frame.
      }
    }
    return images;
  }

  static String _mimeType(String path) {
    switch (p.extension(path).toLowerCase()) {
      case '.jpg':
      case '.jpeg':
        return 'image/jpeg';
      case '.gif':
        return 'image/gif';
      case '.webp':
        return 'image/webp';
      default:
        return 'image/png';
    }
  }

  static String _slideHtml(
    PitchDeckSlide slide,
    Map<String, String> images,
    int index,
  ) {
    final notes = _escape(slide.speakerNotes);
    final src = images[slide.imagePath];
    final image = src == null
        ? '<div class="ph"></div>'
        : '<img src="$src" alt="">';

    String inner;
    switch (slide.layout) {
      case PitchDeckSlideLayout.titleSlide:
        inner = '<div class="center">'
            '<h1>${_escape(slide.title)}</h1>'
            '${slide.body.trim().isEmpty ? '' : '<div class="rule"></div>'
                '<p class="sub">${_escape(slide.body)}</p>'}'
            '</div>';
        break;
      case PitchDeckSlideLayout.titleAndBody:
        inner = '<div class="pad"><h2>${_escape(slide.title)}</h2>'
            '<p class="body">${_escape(slide.body)}</p></div>';
        break;
      case PitchDeckSlideLayout.bullets:
        final items = slide.bulletLines
            .map((line) => '<li>${_escape(line)}</li>')
            .join();
        inner = '<div class="pad"><h2>${_escape(slide.title)}</h2>'
            '<ul>$items</ul></div>';
        break;
      case PitchDeckSlideLayout.imageFull:
        inner = '<div class="full">$image'
            '${slide.title.trim().isEmpty ? '' : '<div class="cap">'
                '${_escape(slide.title)}</div>'}'
            '</div>';
        break;
      case PitchDeckSlideLayout.imageAndText:
        inner = '<div class="split"><div class="half">$image</div>'
            '<div class="half pad center-y"><h2>${_escape(slide.title)}</h2>'
            '${slide.body.trim().isEmpty ? '' : '<p class="body">'
                '${_escape(slide.body)}</p>'}'
            '</div></div>';
        break;
      case PitchDeckSlideLayout.quote:
        inner = '<div class="pad center-y"><div class="mark">&ldquo;</div>'
            '<blockquote>${_escape(slide.body)}</blockquote>'
            '${slide.title.trim().isEmpty ? '' : '<div class="attr">&mdash; '
                '${_escape(slide.title)}</div>'}'
            '</div>';
        break;
    }

    return '<section class="slide${index == 0 ? ' on' : ''}" '
        'data-notes="$notes">$inner</section>';
  }

  static String _css() => '''
*{box-sizing:border-box;margin:0;padding:0}
body{background:#000;color:#fff;font-family:Helvetica,Arial,sans-serif;
overflow:hidden;height:100vh}
.deck{position:relative;width:100vw;height:100vh}
.slide{position:absolute;inset:0;display:none;background:#121212;
container-type:size}
.slide.on{display:block}
.pad{padding:6.9cqw;height:100%;display:flex;flex-direction:column}
.center{height:100%;display:flex;flex-direction:column;align-items:center;
justify-content:center;text-align:center;padding:7.5cqw}
.center-y{justify-content:center}
h1{font-size:6.6cqw;font-weight:700;line-height:1.1}
h2{font-size:4.7cqw;font-weight:600;line-height:1.15}
.sub{font-size:2.5cqw;color:#d4d4d4;line-height:1.4;max-width:70cqw}
.rule{width:7.5cqw;height:0.25cqw;background:#e0a45a;margin:2.5cqw 0}
.body{font-size:2.5cqw;color:#d4d4d4;line-height:1.5;margin-top:2.8cqw;
white-space:pre-wrap}
ul{margin-top:2.8cqw;list-style:none}
li{font-size:2.7cqw;color:#d4d4d4;line-height:1.35;margin-bottom:1.7cqw;
padding-left:2.8cqw;position:relative}
li:before{content:"";position:absolute;left:0;top:1.1cqw;width:0.9cqw;
height:0.9cqw;border-radius:50%;background:#e0a45a}
.full{position:relative;height:100%}
.full img{width:100%;height:100%;object-fit:cover}
.cap{position:absolute;left:0;right:0;bottom:0;padding:5.6cqw 5.6cqw 4.4cqw;
font-size:3.4cqw;font-weight:600;
background:linear-gradient(transparent,rgba(0,0,0,.8))}
.split{display:flex;height:100%}
.half{width:50%;height:100%}
.half img{width:100%;height:100%;object-fit:cover}
.ph{width:100%;height:100%;background:#1c1c1c}
.mark{font-size:9.4cqw;color:#e0a45a;line-height:.9;font-weight:700}
blockquote{font-size:3.4cqw;font-style:italic;line-height:1.4}
.attr{margin-top:2.5cqw;font-size:2cqw;color:#d4d4d4}
.hud{position:fixed;bottom:12px;right:16px;font-size:12px;color:#888;
display:flex;gap:16px;align-items:center}
.hint{opacity:.6}
.notes{position:fixed;left:0;right:0;bottom:0;max-height:34vh;overflow:auto;
padding:16px 20px;background:#1c1c1c;border-top:1px solid #333;
font-size:14px;color:#d4d4d4;white-space:pre-wrap}
''';

  static String _script() => '''
var slides=[].slice.call(document.querySelectorAll('.slide'));
var i=0,notesOn=false;
var counter=document.getElementById('counter');
var notes=document.getElementById('notes');
function show(n){
  if(n<0||n>=slides.length)return;
  slides[i].classList.remove('on');i=n;slides[i].classList.add('on');
  counter.textContent=(i+1)+' / '+slides.length;
  notes.textContent=slides[i].getAttribute('data-notes')||'';
  notes.hidden=!notesOn||!notes.textContent;
}
document.addEventListener('keydown',function(e){
  if(e.key==='ArrowRight'||e.key==='PageDown'||e.key===' ')show(i+1);
  else if(e.key==='ArrowLeft'||e.key==='PageUp')show(i-1);
  else if(e.key==='Home')show(0);
  else if(e.key==='End')show(slides.length-1);
  else if(e.key==='s'||e.key==='S'){notesOn=!notesOn;show(i);}
});
document.getElementById('deck').addEventListener('click',function(e){
  show(e.clientX<window.innerWidth/3?i-1:i+1);
});
var x0=null;
document.addEventListener('touchstart',function(e){x0=e.touches[0].clientX;});
document.addEventListener('touchend',function(e){
  if(x0===null)return;
  var dx=e.changedTouches[0].clientX-x0;
  if(Math.abs(dx)>40)show(dx<0?i+1:i-1);
  x0=null;
});
show(0);
''';

  static String _escape(String value) => value
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');
}
