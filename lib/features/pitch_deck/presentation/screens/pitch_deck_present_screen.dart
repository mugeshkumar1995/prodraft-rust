import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/models/pitch_deck_slide.dart';
import '../widgets/slide_canvas.dart';

/// Full-screen playback of a pitch deck.
///
/// Pushed as an opaque route rather than driven from the workspace tab so
/// the app chrome (menu bar, tab strip, status bar) is genuinely gone while
/// presenting. Arrow keys, space, and click advance; `S` toggles speaker
/// notes; Esc leaves.
class PitchDeckPresentScreen extends StatefulWidget {
  final List<PitchDeckSlide> slides;
  final int initialIndex;

  const PitchDeckPresentScreen({
    Key? key,
    required this.slides,
    this.initialIndex = 0,
  }) : super(key: key);

  @override
  State<PitchDeckPresentScreen> createState() => _PitchDeckPresentScreenState();
}

class _PitchDeckPresentScreenState extends State<PitchDeckPresentScreen> {
  late int _index = widget.initialIndex.clamp(0, _lastIndex);
  bool _showNotes = false;
  final _focusNode = FocusNode();

  int get _lastIndex => widget.slides.isEmpty ? 0 : widget.slides.length - 1;

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  void _go(int index) {
    if (index < 0 || index > _lastIndex) return;
    setState(() => _index = index);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowRight:
      case LogicalKeyboardKey.arrowDown:
      case LogicalKeyboardKey.pageDown:
      case LogicalKeyboardKey.space:
        _go(_index + 1);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowLeft:
      case LogicalKeyboardKey.arrowUp:
      case LogicalKeyboardKey.pageUp:
        _go(_index - 1);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.home:
        _go(0);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.end:
        _go(_lastIndex);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.keyS:
        setState(() => _showNotes = !_showNotes);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.escape:
        Navigator.of(context).maybePop();
        return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.slides.isEmpty) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: Text('No slides to present',
              style: TextStyle(color: Colors.white70)),
        ),
      );
    }

    final slide = widget.slides[_index];
    final notes = slide.speakerNotes.trim();

    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: _onKey,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: MouseRegion(
          child: Stack(
            children: [
              // Clicking the left third steps back, anywhere else advances --
              // the convention every presentation tool uses.
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (details) {
                    final width = MediaQuery.of(context).size.width;
                    _go(details.globalPosition.dx < width / 3
                        ? _index - 1
                        : _index + 1);
                  },
                  child: Center(child: SlideCanvas(slide: slide)),
                ),
              ),
              Positioned(
                top: 12,
                right: 12,
                child: Row(
                  children: [
                    IconButton(
                      icon: Icon(
                        _showNotes ? Icons.speaker_notes_off : Icons.speaker_notes,
                        color: Colors.white54,
                      ),
                      tooltip: 'Speaker notes (S)',
                      onPressed: () =>
                          setState(() => _showNotes = !_showNotes),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white54),
                      tooltip: 'Exit (Esc)',
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                  ],
                ),
              ),
              Positioned(
                bottom: 12,
                right: 16,
                child: Text(
                  '${_index + 1} / ${widget.slides.length}',
                  style: const TextStyle(color: Colors.white38, fontSize: 12),
                ),
              ),
              if (_showNotes && notes.isNotEmpty)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Container(
                    constraints: const BoxConstraints(maxHeight: 200),
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                    decoration: const BoxDecoration(
                      color: Color(0xFF1C1C1C),
                      border: Border(
                        top: BorderSide(color: Color(0xFF333333)),
                      ),
                    ),
                    child: SingleChildScrollView(
                      child: Text(
                        notes,
                        style: const TextStyle(
                          color: Color(0xFFD4D4D4),
                          fontSize: 14,
                          height: 1.5,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
