import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../config/app_theme.dart';
import '../../../../core/pdf/pdf_export_service.dart';
import '../../../../core/pdf/pdf_preview_screen.dart';
import '../../../../shared/models/shortcut_action.dart';
import '../../../../shared/providers/keyboard_shortcuts_provider.dart';
import '../../../../shared/utils/snackbar.dart';
import '../../../project/presentation/providers/project_provider.dart';
import '../../services/story_pdf_exporter.dart';
import '../providers/story_provider.dart';

/// How long typing has to pause before the page saves itself.
const _autosaveDelay = Duration(milliseconds: 1200);

/// Story tab: one plain-text page per project for loglines, themes,
/// research, and stray ideas -- type into it and it saves itself.
///
/// Saving is debounced ([_autosaveDelay] after the last keystroke), forced
/// by [ShortcutAction.storySave] (Ctrl+S by default, remappable in the
/// Keyboard Shortcuts screen), and flushed on dispose so switching tabs
/// mid-sentence doesn't lose the sentence.
class StoryTab extends ConsumerStatefulWidget {
  final String projectId;

  const StoryTab({Key? key, required this.projectId}) : super(key: key);

  @override
  ConsumerState<StoryTab> createState() => _StoryTabState();
}

enum _SaveState { idle, dirty, saving, saved }

class _StoryTabState extends ConsumerState<StoryTab> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  final FocusNode _keyboardFocusNode = FocusNode();
  Timer? _autosaveTimer;
  _SaveState _saveState = _SaveState.idle;
  DateTime? _lastSavedAt;

  /// Set once the stored page has been loaded into [_controller]. Guards
  /// against the stream's post-save re-emit clobbering what's being typed.
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onChanged);
  }

  @override
  void dispose() {
    _autosaveTimer?.cancel();
    // Flush pending edits rather than dropping them. Fire-and-forget: the
    // repository owns the write, and this widget is going away regardless.
    if (_saveState == _SaveState.dirty) {
      ref
          .read(storyRepositoryProvider)
          .saveBody(widget.projectId, _controller.text);
    }
    _controller.removeListener(_onChanged);
    _controller.dispose();
    _focusNode.dispose();
    _keyboardFocusNode.dispose();
    super.dispose();
  }

  /// Fires the save shortcut. Reached while the text field itself holds
  /// focus, because key events bubble from the focused node up through this
  /// widget's [KeyboardListener].
  void _handleKey(KeyEvent event) {
    if (event is! KeyDownEvent) return;
    final ctrl = HardwareKeyboard.instance.isControlPressed;
    final shortcuts = ref.read(keyboardShortcutsProvider);
    final binding = shortcuts[ShortcutAction.storySave];
    if (binding?.matches(event, ctrlPressed: ctrl) ?? false) {
      _save();
    }
  }

  void _onChanged() {
    if (!_loaded) return;
    _autosaveTimer?.cancel();
    _autosaveTimer = Timer(_autosaveDelay, _save);
    if (_saveState != _SaveState.dirty) {
      setState(() => _saveState = _SaveState.dirty);
    }
  }

  Future<void> _save() async {
    _autosaveTimer?.cancel();
    if (_saveState == _SaveState.saving) return;
    setState(() => _saveState = _SaveState.saving);
    final saved = await ref
        .read(storyRepositoryProvider)
        .saveBody(widget.projectId, _controller.text);
    if (!mounted) return;
    setState(() {
      _saveState = _SaveState.saved;
      _lastSavedAt = saved.updatedAt;
    });
  }

  @override
  Widget build(BuildContext context) {
    final notion = context.notion;
    final documentAsync = ref.watch(storyDocumentProvider(widget.projectId));
    final saveBinding =
        ref.watch(keyboardShortcutsProvider)[ShortcutAction.storySave];

    // Load the stored page into the field once, then leave the field alone
    // -- it is the source of truth for what the user is typing.
    documentAsync.whenData((document) {
      if (_loaded) return;
      _loaded = true;
      _controller.text = document.body;
      if (!document.isUnsaved) {
        _lastSavedAt = document.updatedAt;
      }
    });

    return Scaffold(
      body: KeyboardListener(
        focusNode: _keyboardFocusNode,
        autofocus: true,
        onKeyEvent: _handleKey,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
              child: Row(
                children: [
                  const Text(
                    'Story',
                    style:
                        TextStyle(fontSize: 12, fontWeight: FontWeight.normal),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    _saveLabel,
                    style: TextStyle(fontSize: 12, color: notion.faint),
                  ),
                  const Spacer(),
                  Tooltip(
                    message: saveBinding == null
                        ? 'Save'
                        : 'Save (${saveBinding.displayLabel})',
                    child: TextButton.icon(
                      onPressed:
                          _saveState == _SaveState.saving ? null : _save,
                      icon: const Icon(Icons.save_outlined, size: 12),
                      label: const Text('Save'),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.picture_as_pdf),
                    tooltip: 'Share PDF',
                    onPressed: () => _exportPdf(context),
                  ),
                ],
              ),
            ),
            Expanded(
              child: documentAsync.when(
                data: (_) => _buildEditor(notion),
                loading: () =>
                    const Center(child: CircularProgressIndicator()),
                error: (err, _) => Center(child: Text('Error: $err')),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEditor(NotionColors notion) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        // Long prose is unreadable at full desktop width; cap the measure
        // the way the screenplay editor does.
        constraints: const BoxConstraints(maxWidth: 820),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: TextField(
            controller: _controller,
            focusNode: _focusNode,
            expands: true,
            maxLines: null,
            minLines: null,
            keyboardType: TextInputType.multiline,
            textAlignVertical: TextAlignVertical.top,
            style: const TextStyle(fontSize: 13, height: 1.6),
            decoration: InputDecoration(
              border: InputBorder.none,
              focusedBorder: InputBorder.none,
              enabledBorder: InputBorder.none,
              isDense: true,
              contentPadding: EdgeInsets.zero,
              hintText: 'Start typing — loglines, themes, research, the '
                  'ideas you keep coming back to. Saves as you go.',
              hintStyle: TextStyle(
                  fontSize: 13, height: 1.6, color: notion.faint),
            ),
          ),
        ),
      ),
    );
  }

  String get _saveLabel {
    switch (_saveState) {
      case _SaveState.saving:
        return 'Saving...';
      case _SaveState.dirty:
        return 'Unsaved changes';
      case _SaveState.saved:
      case _SaveState.idle:
        final savedAt = _lastSavedAt;
        if (savedAt == null) return '';
        return 'Saved ${_timeLabel(savedAt)}';
    }
  }

  static String _timeLabel(DateTime time) {
    final hour = time.hour % 12 == 0 ? 12 : time.hour % 12;
    final minute = time.minute.toString().padLeft(2, '0');
    return '$hour:$minute ${time.hour < 12 ? 'AM' : 'PM'}';
  }

  Future<void> _exportPdf(BuildContext context) async {
    final project = ref.read(projectProvider(widget.projectId));
    if (project == null) return;
    if (_controller.text.trim().isEmpty) {
      showInfoSnackBar(context, 'Nothing to export yet');
      return;
    }

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PdfPreviewScreen(
          title: 'Story PDF',
          filename: PdfExportService.safeFilename(project.name, 'story'),
          buildPdf: (format) => StoryPdfExporter.build(
            projectName: project.name,
            body: _controller.text,
          ),
        ),
      ),
    );
  }
}
