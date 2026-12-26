import 'package:flutter/material.dart';

import '../../data/models/pitch_deck_slide.dart';

/// Right-hand editor for the selected slide: layout, text, image, notes.
///
/// Edits are pushed up through [onChanged] on every keystroke; the tab
/// debounces the actual database write, matching how the screenplay editor
/// autosaves.
class SlideInspector extends StatefulWidget {
  final PitchDeckSlide slide;
  final ValueChanged<PitchDeckSlide> onChanged;
  final VoidCallback onPickImage;
  final VoidCallback onClearImage;

  /// Placed above the form as the first child of the same scroll view.
  /// The phone layout passes the slide canvas here so canvas and fields
  /// share one scroll instead of fighting over a split pane.
  final Widget? header;

  const SlideInspector({
    Key? key,
    required this.slide,
    required this.onChanged,
    required this.onPickImage,
    required this.onClearImage,
    this.header,
  }) : super(key: key);

  @override
  State<SlideInspector> createState() => _SlideInspectorState();
}

class _SlideInspectorState extends State<SlideInspector> {
  late final TextEditingController _title;
  late final TextEditingController _body;
  late final TextEditingController _notes;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.slide.title);
    _body = TextEditingController(text: widget.slide.body);
    _notes = TextEditingController(text: widget.slide.speakerNotes);
  }

  @override
  void didUpdateWidget(SlideInspector oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Only reset the fields when a different slide is selected -- syncing
    // on every rebuild would fight the user's cursor as they type.
    if (oldWidget.slide.id != widget.slide.id) {
      _title.text = widget.slide.title;
      _body.text = widget.slide.body;
      _notes.text = widget.slide.speakerNotes;
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final slide = widget.slide;
    final theme = Theme.of(context);
    final bodyLabel = slide.layout == PitchDeckSlideLayout.bullets
        ? 'Bullets (one per line)'
        : slide.layout == PitchDeckSlideLayout.titleSlide
            ? 'Subtitle'
            : slide.layout == PitchDeckSlideLayout.quote
                ? 'Quote'
                : 'Body';
    final titleLabel =
        slide.layout == PitchDeckSlideLayout.quote ? 'Attribution' : 'Title';

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        if (widget.header != null) widget.header!,
        Text('Layout', style: theme.textTheme.labelMedium),
        const SizedBox(height: 6),
        DropdownButtonFormField<PitchDeckSlideLayout>(
          initialValue: slide.layout,
          isDense: true,
          // Without this the field sizes itself to its widest item, which
          // is wider than the 268dp desktop inspector column at larger text
          // scales -- ellipsize instead of pushing the pane open.
          isExpanded: true,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          ),
          items: [
            for (final layout in PitchDeckSlideLayout.values)
              DropdownMenuItem(value: layout, child: Text(layout.label)),
          ],
          onChanged: (layout) {
            if (layout == null) return;
            widget.onChanged(slide.copyWith(layout: layout));
          },
        ),
        const SizedBox(height: 16),
        Text(titleLabel, style: theme.textTheme.labelMedium),
        const SizedBox(height: 6),
        TextField(
          controller: _title,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            isDense: true,
          ),
          onChanged: (value) => widget.onChanged(slide.copyWith(title: value)),
        ),
        const SizedBox(height: 16),
        Text(bodyLabel, style: theme.textTheme.labelMedium),
        const SizedBox(height: 6),
        TextField(
          controller: _body,
          maxLines: 6,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            isDense: true,
          ),
          onChanged: (value) => widget.onChanged(slide.copyWith(body: value)),
        ),
        if (slide.layout.usesImage) ...[
          const SizedBox(height: 16),
          Text('Image', style: theme.textTheme.labelMedium),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: widget.onPickImage,
                  icon: const Icon(Icons.image_outlined, size: 14),
                  label: Text(
                    slide.imagePath == null ? 'Choose…' : 'Replace',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ),
              if (slide.imagePath != null)
                IconButton(
                  icon: Icon(Icons.delete_outline,
                      size: 18, color: theme.colorScheme.error),
                  tooltip: 'Remove image',
                  onPressed: widget.onClearImage,
                ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        Text('Speaker notes', style: theme.textTheme.labelMedium),
        const SizedBox(height: 6),
        TextField(
          controller: _notes,
          maxLines: 4,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            isDense: true,
            hintText: 'Only you see these',
          ),
          onChanged: (value) =>
              widget.onChanged(slide.copyWith(speakerNotes: value)),
        ),
      ],
    );
  }
}
