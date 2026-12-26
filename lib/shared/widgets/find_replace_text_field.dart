import 'package:flutter/material.dart';

/// Drop-in replacement for [TextFormField] that adds an inline find &
/// replace toolbar, toggled via a search icon in the field's suffix. Use
/// this for any multiline text field (description, notes, etc.) where a
/// user might want to search within or replace text without manually
/// selecting it.
class FindReplaceTextField extends StatefulWidget {
  final TextEditingController controller;
  final InputDecoration decoration;
  final int? maxLines;
  final int? minLines;
  final TextInputType? keyboardType;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onChanged;
  final bool autofocus;

  /// Extra icon buttons shown before the find/replace toggle (e.g. the
  /// "find on map" action in [LocationField]). The field only has room for
  /// one `suffixIcon`, so callers that need another action pass it here
  /// instead of setting `decoration.suffixIcon` themselves -- that would be
  /// silently overwritten by the search toggle below.
  final List<Widget> leadingSuffixActions;

  const FindReplaceTextField({
    Key? key,
    required this.controller,
    this.decoration = const InputDecoration(),
    this.maxLines = 1,
    this.minLines,
    this.keyboardType,
    this.validator,
    this.onChanged,
    this.autofocus = false,
    this.leadingSuffixActions = const [],
  }) : super(key: key);

  @override
  State<FindReplaceTextField> createState() => _FindReplaceTextFieldState();
}

class _FindReplaceTextFieldState extends State<FindReplaceTextField> {
  bool _toolbarOpen = false;
  final _findController = TextEditingController();
  final _replaceController = TextEditingController();
  String? _status;

  @override
  void dispose() {
    _findController.dispose();
    _replaceController.dispose();
    super.dispose();
  }

  void _toggleToolbar() {
    setState(() {
      _toolbarOpen = !_toolbarOpen;
      _status = null;
    });
  }

  void _findNext() {
    final query = _findController.text;
    if (query.isEmpty) return;
    final text = widget.controller.text;
    final from = widget.controller.selection.end;
    var index = text.indexOf(query, from < 0 ? 0 : from);
    if (index == -1) index = text.indexOf(query);
    if (index == -1) {
      setState(() => _status = 'Not found');
      return;
    }
    widget.controller.selection =
        TextSelection(baseOffset: index, extentOffset: index + query.length);
    setState(() => _status = null);
  }

  void _replaceNext() {
    final query = _findController.text;
    if (query.isEmpty) return;
    final text = widget.controller.text;
    final selection = widget.controller.selection;
    final replacement = _replaceController.text;
    if (selection.isValid &&
        !selection.isCollapsed &&
        text.substring(selection.start, selection.end) == query) {
      final newText =
          text.replaceRange(selection.start, selection.end, replacement);
      widget.controller.value = TextEditingValue(
        text: newText,
        selection: TextSelection.collapsed(
            offset: selection.start + replacement.length),
      );
      widget.onChanged?.call(newText);
    }
    _findNext();
  }

  void _replaceAll() {
    final query = _findController.text;
    if (query.isEmpty) return;
    final text = widget.controller.text;
    final matches = RegExp(RegExp.escape(query)).allMatches(text).length;
    if (matches == 0) {
      setState(() => _status = 'Not found');
      return;
    }
    final newText = text.replaceAll(query, _replaceController.text);
    widget.controller.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: newText.length),
    );
    widget.onChanged?.call(newText);
    setState(
      () => _status = 'Replaced $matches occurrence${matches == 1 ? '' : 's'}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final decoration = widget.decoration.copyWith(
      suffixIcon: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ...widget.leadingSuffixActions,
          IconButton(
            icon:
                Icon(_toolbarOpen ? Icons.search_off : Icons.search, size: 12),
            tooltip: _toolbarOpen ? 'Close find & replace' : 'Find & replace',
            visualDensity: VisualDensity.compact,
            onPressed: _toggleToolbar,
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextFormField(
          controller: widget.controller,
          decoration: decoration,
          maxLines: widget.maxLines,
          minLines: widget.minLines,
          keyboardType: widget.keyboardType,
          validator: widget.validator,
          onChanged: widget.onChanged,
          autofocus: widget.autofocus,
        ),
        if (_toolbarOpen)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Theme.of(context)
                    .colorScheme
                    .surfaceVariant
                    .withOpacity(0.4),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _findController,
                          decoration: const InputDecoration(
                            isDense: true,
                            hintText: 'Find',
                            border: OutlineInputBorder(),
                          ),
                          onSubmitted: (_) => _findNext(),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                          controller: _replaceController,
                          decoration: const InputDecoration(
                            isDense: true,
                            hintText: 'Replace with',
                            border: OutlineInputBorder(),
                          ),
                          onSubmitted: (_) => _replaceNext(),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      TextButton(
                        onPressed: _findNext,
                        child: const Text('Find next'),
                      ),
                      TextButton(
                        onPressed: _replaceNext,
                        child: const Text('Replace'),
                      ),
                      TextButton(
                        onPressed: _replaceAll,
                        child: const Text('Replace all'),
                      ),
                      if (_status != null) ...[
                        const SizedBox(width: 8),
                        Text(
                          _status!,
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context).colorScheme.outline,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
