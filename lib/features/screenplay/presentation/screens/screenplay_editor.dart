import 'dart:async';
import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logger/logger.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import 'package:uuid/uuid.dart';

import '../../../../config/app_theme.dart';
import '../../../../core/pdf/pdf_export_service.dart';
import '../../../../core/pdf/pdf_preview_screen.dart';
import '../../../../shared/providers/focus_mode_provider.dart';
import '../../../../shared/providers/screenplay_theme_provider.dart';
import '../../../../shared/utils/snackbar.dart';
import '../../../../shared/widgets/responsive.dart';
import '../../../tags/data/models/tag_category.dart';
import '../../../tags/presentation/providers/tag_providers.dart';
import '../../../tags/services/screenplay_parser.dart';
import '../../data/models/screenplay_document.dart';
import '../../data/models/screenplay_element.dart';
import '../../data/repository.dart';
import '../../services/screenplay_autocomplete.dart';
import '../../services/screenplay_contd.dart';
import '../../services/screenplay_pdf_exporter.dart';
import '../../services/screenplay_spell_checker.dart';
import '../providers/screenplay_provider.dart';
import '../providers/script_zoom_provider.dart';
import '../providers/spell_check_provider.dart';

/// Shown as a hover tooltip on the desktop toolbar and as a dialog from the
/// phone toolbar's overflow menu, where there is no hover to reveal it.
const String _kShortcutHelp = 'Enter / Tab — new element\n'
    'Shift+Tab — change element type\n'
    'Ctrl+1…6 — set element type directly\n'
    'Backspace at line start — merge with previous\n'
    'Ctrl+Z / Ctrl+Y — undo / redo\n'
    'Ctrl+G — go to page\n'
    '↑ / ↓, Tab / Enter — pick a suggestion, Esc to dismiss\n'
    'Right-click a red-underlined word — spelling suggestions';

/// Colour of the wavy underline under a misspelled word. Fixed rather than
/// themed: it has to read as "spelling error" against both the light and the
/// dark writing page, and every editor the writer already uses draws it red.
const Color _kMisspellingColor = Color(0xFFE5484D);

/// Splits [text] into spans so the runs listed in [issues] can carry a wavy
/// underline. Shared by the static rows and by the focused field's
/// controller so a block looks identical whether or not it has focus.
List<InlineSpan> _misspellingSpans(
  String text,
  List<SpellIssue> issues,
  TextStyle? base,
) {
  final marked = (base ?? const TextStyle()).copyWith(
    decoration: TextDecoration.underline,
    decorationStyle: TextDecorationStyle.wavy,
    decorationColor: _kMisspellingColor,
    decorationThickness: 1.4,
  );
  final spans = <InlineSpan>[];
  var cursor = 0;
  for (final issue in issues) {
    if (issue.start < cursor || issue.end > text.length) {
      continue;
    }
    if (issue.start > cursor) {
      spans.add(TextSpan(text: text.substring(cursor, issue.start)));
    }
    spans.add(TextSpan(
      text: text.substring(issue.start, issue.end),
      style: marked,
    ));
    cursor = issue.end;
  }
  if (cursor < text.length) {
    spans.add(TextSpan(text: text.substring(cursor)));
  }
  return spans;
}

/// A block's text controller, which draws its own misspellings.
///
/// [TextField] has a `spellCheckConfiguration`, but it delegates to the
/// platform's spell checker, which exists on Android and iOS only -- this
/// app is mainly used on Windows. Overriding [buildTextSpan] is what makes
/// the underline appear on every platform, from the app's own dictionary.
class _SpellCheckTextController extends TextEditingController {
  _SpellCheckTextController({required String text}) : super(text: text);

  /// Supplied by the editor state: this block's misspellings, or empty when
  /// spell check is off or the dictionary hasn't loaded yet.
  List<SpellIssue> Function()? issueResolver;

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final issues = issueResolver?.call() ?? const <SpellIssue>[];
    // While an IME is composing, the base implementation underlines the
    // composing region; two underlines on the same run is noise, and the
    // half-typed word is going to change anyway.
    if (issues.isEmpty || (withComposing && value.isComposingRangeValid)) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }
    return TextSpan(
      style: style,
      children: _misspellingSpans(text, issues, style),
    );
  }
}

/// Toolbar controls that only fit inline at desktop width; on a phone they
/// live in the overflow menu instead.
enum _ToolbarAction {
  zoomIn,
  zoomOut,
  zoomReset,
  goToPage,
  saveStatus,
  shortcuts,
}

/// Block-based screenplay editor: each element (scene heading, action,
/// character, parenthetical, dialogue, transition) is one auto-growing text
/// field rendered with industry-standard Courier formatting and indents.
///
/// Editing model:
///  * Enter / Tab split the current block; an empty split picks the next type
///    by screenwriting convention (heading -> action, character -> dialogue,
///    ...). Shift+Tab instead cycles the focused block's element type in
///    place; Ctrl+1..6 jumps straight to a type.
///  * Backspace at the start of a block merges it into the previous one.
///  * Pasted multi-line text is split into blocks with per-line type
///    detection (INT/EXT -> heading, ALL-CAPS short line -> character, ...).
///  * Ctrl+Z / Ctrl+Y (Ctrl+Shift+Z also works as redo) undo/redo through a
///    document-level snapshot stack -- covers element-type changes and
///    splits/merges, not just character edits like a plain TextField's own
///    undo would.
///
/// Changes autosave (debounced) through [ScreenplayRepository].
class ScreenplayEditor extends ConsumerStatefulWidget {
  final ScreenplayDocument document;

  /// Non-null when this project also has an imported script PDF; shows a
  /// button that switches the Script tab to the PDF view.
  final VoidCallback? onSwitchToPdf;

  /// Non-null when no PDF has been imported yet; exposes Import PDF in the
  /// editor's overflow menu.
  final Future<void> Function()? onImportPdf;

  const ScreenplayEditor({
    Key? key,
    required this.document,
    this.onSwitchToPdf,
    this.onImportPdf,
  }) : super(key: key);

  @override
  ConsumerState<ScreenplayEditor> createState() => _ScreenplayEditorState();
}

enum _SaveStatus { saved, pending, saving }

/// One editable screenplay block and its text-field plumbing.
class _ElementBlock {
  final String id;
  final DateTime createdAt;
  ScreenplayElementType type;
  final _SpellCheckTextController controller;
  late final FocusNode focusNode;

  /// Anchors this block's autocomplete popup to its on-screen position --
  /// see [_ScreenplayEditorState._buildSuggestionsOverlay].
  final LayerLink layerLink = LayerLink();

  /// This block's text as of the last undo checkpoint -- i.e. before any
  /// keystrokes typed since then. Lets the undo stack record "before"
  /// snapshots for edits (typing, paste) whose triggering callback only
  /// fires after the controller has already been mutated. See
  /// [_ScreenplayEditorState._trackTypingBurst].
  String checkpointText;

  _ElementBlock({
    required this.id,
    required this.createdAt,
    required this.type,
    required String text,
  })  : checkpointText = text,
        controller = _SpellCheckTextController(text: text);

  // Cached spell-check result, on the same principle as the line cache
  // below: every row on screen asks for it on every build, and re-scanning
  // unchanged text against the dictionary each time is pure waste.
  List<SpellIssue>? _issueCache;
  String? _issueCacheText;
  ScreenplayElementType? _issueCacheType;
  int _issueCacheVersion = -1;

  /// This block's misspellings, or empty when [checker] is null (spell check
  /// off, or the dictionary still loading).
  ///
  /// Character cues and transitions are never checked: one is a name and the
  /// other a fixed set of idioms ("SMASH CUT TO:"), both already backed by
  /// autocomplete, and both would underline constantly.
  List<SpellIssue> issues(ScreenplaySpellChecker? checker) {
    if (checker == null ||
        type == ScreenplayElementType.character ||
        type == ScreenplayElementType.transition) {
      return const [];
    }
    final text = controller.text;
    if (_issueCache != null &&
        identical(_issueCacheText, text) &&
        _issueCacheType == type &&
        _issueCacheVersion == checker.version) {
      return _issueCache!;
    }
    final found = checker.check(text, allCaps: type.isUpperCase);
    _issueCacheText = text;
    _issueCacheType = type;
    _issueCacheVersion = checker.version;
    _issueCache = found;
    return found;
  }

  // Cached line count. Recomputing it means trimming the text and doing a
  // division per block; the page model asks every block on every scroll,
  // so the uncached cost is a full pass over the script per frame.
  int? _lineCache;
  String? _lineCacheText;
  ScreenplayElementType? _lineCacheType;

  /// Lines this block occupies in the editor's page model.
  int get lineCount {
    final text = controller.text;
    // `identical` is the fast path: the controller hands back the same
    // String instance until the text actually changes.
    if (_lineCache != null &&
        _lineCacheType == type &&
        identical(_lineCacheText, text)) {
      return _lineCache!;
    }
    final length = text.trim().length;
    final charsPerLine = switch (type) {
      ScreenplayElementType.sceneHeading => 60,
      ScreenplayElementType.action => 60,
      ScreenplayElementType.character => 35,
      ScreenplayElementType.parenthetical => 30,
      ScreenplayElementType.dialogue => 35,
      ScreenplayElementType.transition => 20,
    };
    final lines = max(1, (length / charsPerLine).ceil()) + 1;
    _lineCacheText = text;
    _lineCacheType = type;
    _lineCache = lines;
    return lines;
  }

  /// Whether this block starts a scene (a non-empty scene heading).
  bool get startsScene =>
      type == ScreenplayElementType.sceneHeading &&
      controller.text.trim().isNotEmpty;

  void dispose() {
    controller.dispose();
    focusNode.dispose();
  }
}

/// Immutable snapshot of one block's content/type, captured onto the
/// document-level undo/redo stacks.
class _ElementSnapshot {
  final String id;
  final DateTime createdAt;
  final ScreenplayElementType type;
  final String text;

  const _ElementSnapshot({
    required this.id,
    required this.createdAt,
    required this.type,
    required this.text,
  });
}

/// Derived layout facts about the whole script: where each page and scene
/// begins, in the editor's line model.
///
/// Rebuilt lazily after an edit and reused across scrolls, builds, and
/// jumps. Recomputing it per scroll notification is what made scrolling a
/// 300-page script cost ~176ms a frame.
class _DocumentModel {
  /// `cumulative[i]` is the number of lines before block `i`; the last
  /// entry is the document total.
  final List<int> cumulative;

  /// First block index of page n+1.
  final List<int> pageStarts;

  /// Every scene, in order.
  final List<({int block, int number, String heading, int page})> scenes;

  /// `sceneStartLines[n]` is the line `scenes[n]` begins on, so the scene
  /// containing a given line is a binary search rather than a scan.
  final List<int> sceneStartLines;

  // The page also numbers empty headings, before a scene has a name.
  final Map<int, int> headingNumbers;

  final int totalPages;

  const _DocumentModel({
    required this.cumulative,
    required this.pageStarts,
    required this.scenes,
    required this.sceneStartLines,
    required this.headingNumbers,
    required this.totalPages,
  });

  int get totalLines => cumulative.isEmpty ? 0 : cumulative.last;

  /// 1-based scene containing [line], or 0 before the first heading.
  int sceneAtLine(int line) {
    var low = 0;
    var high = sceneStartLines.length - 1;
    var found = 0;
    while (low <= high) {
      final mid = (low + high) >> 1;
      if (sceneStartLines[mid] <= line) {
        found = mid + 1;
        low = mid + 1;
      } else {
        high = mid - 1;
      }
    }
    return found;
  }
}

class _UpperCaseTextInputFormatter extends TextInputFormatter {
  const _UpperCaseTextInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    return newValue.copyWith(text: newValue.text.toUpperCase());
  }
}

/// The script page's natural layout width. Zoom scales what's painted, never
/// this -- the page reflows below it.
const double _kPageWidth = 820;

class _ScreenplayEditorState extends ConsumerState<ScreenplayEditor> {
  static const _uuid = Uuid();
  static const _upperCaseFormatter = _UpperCaseTextInputFormatter();

  late final ScreenplayRepository _repository;
  late final TextEditingController _titleController;
  late final TextEditingController _authorController;
  late final TextEditingController _copyrightController;
  final Logger _logger = Logger();

  final List<_ElementBlock> _blocks = [];

  /// Drives the document list. ScrollablePositionedList addresses items
  /// by index, so a jump lands directly instead of walking the list --
  /// which is what a plain ListView.builder has to do for a
  /// variable-height sliver, and what made far jumps cost seconds.
  final ItemScrollController _itemScroller = ItemScrollController();
  final ItemPositionsListener _itemPositions = ItemPositionsListener.create();

  /// Guards against re-scheduling the status bar update once per scroll
  /// notification; one coalesced pass per frame is enough.
  bool _positionPublishScheduled = false;

  /// Whether Ctrl is currently held, tracked so the page can suppress its
  /// own scrolling while Ctrl+wheel is being used to zoom.
  bool _ctrlDown = false;

  /// Zoom level when the current pinch began. Pan/zoom events report a scale
  /// relative to the start of the gesture, not a delta per event.
  double _pinchStartZoom = 1.0;

  /// Scene navigator panel: whether it's open, its filter text, and the
  /// scene the viewport is currently in (for highlighting the active row).
  bool _showNavigator = false;
  late final TextEditingController _sceneFilterController;
  int _currentScene = 0;

  int _focusedIndex = 0;
  bool _loading = true;
  bool _deleted = false;
  bool _dirty = false;
  _SaveStatus _saveStatus = _SaveStatus.saved;
  Timer? _saveDebounce;
  Timer? _titleDebounce;
  Timer? _titlePageDebounce;

  // Document-level undo/redo: full-document snapshots, so both text edits
  // and element-type/structural changes (split, merge, retype) are covered
  // -- unlike a plain TextField's own Ctrl+Z, which only tracks characters.
  final List<List<_ElementSnapshot>> _undoStack = [];
  final List<List<_ElementSnapshot>> _redoStack = [];

  /// The block mid-typing-burst (if any) and its idle timer; consecutive
  /// keystrokes in the same block within the idle window collapse into one
  /// undo step. See [_trackTypingBurst].
  _ElementBlock? _typingBurstBlock;
  Timer? _typingBurstTimer;

  /// Set while a structural edit (split/merge/retype) assigns a block's
  /// `controller.value` programmatically, so the resulting `onChanged`
  /// callback -- which would otherwise treat it as ordinary typing -- is a
  /// no-op; the structural edit already recorded its own undo snapshot.
  bool _suppressChangeTracking = false;

  bool get _canUndo => _undoStack.isNotEmpty;
  bool get _canRedo => _redoStack.isNotEmpty;

  // Autocomplete: which block currently has a suggestions popup, its
  // options, where in that block's text an accepted option gets inserted,
  // and the highlighted option index. See "--- autocomplete ---" below.
  _ElementBlock? _suggestionsBlock;
  List<String> _suggestionOptions = const [];
  int _suggestionReplaceStart = 0;
  int _suggestionHighlight = 0;
  OverlayEntry? _suggestionsOverlayEntry;

  /// The theme actually in effect for the writing page (toolbar + page +
  /// autocomplete popup), per [screenplayThemeModeProvider] -- either
  /// [AppTheme.lightTheme]/[AppTheme.darkTheme] forced, or the app's own
  /// ambient theme when set to "match app theme". Cached here because the
  /// autocomplete popup renders through an [OverlayEntry], outside this
  /// widget's own subtree, so it can't just read an ancestor [Theme].
  ThemeData? _screenplayThemeData;

  // --- spelling ---------------------------------------------------------

  /// Checks this script's text against the bundled dictionary plus the names
  /// this project uses. Null while the dictionary asset is still loading, or
  /// whenever the writer has spell check switched off -- every drawing path
  /// treats null as "underline nothing".
  ScreenplaySpellChecker? _spellChecker;

  /// The known-word set [_spellChecker] was last built from, kept so a
  /// rebuild of this widget doesn't churn out a new checker (and invalidate
  /// every block's cached result) when nothing has actually changed.
  Set<String> _knownWords = const {};

  /// Words dismissed with "Ignore in this script". Deliberately not
  /// persisted: it's a way to silence a one-off invented word without
  /// teaching it to every future project, which is what "Add to dictionary"
  /// is for.
  final Set<String> _ignoredWords = {};

  /// Misspellings in the whole script, shown on the toolbar. Recomputed on
  /// an idle timer rather than per keystroke -- it walks every block, and
  /// the number is a status readout, not something to animate per character.
  int _spellIssueCount = 0;
  Timer? _spellSweepDebounce;

  /// The four inputs [_spellChecker] is assembled from, held as fields so
  /// both build (which reads the providers) and the idle sweep (which reads
  /// the document) can update their own part and rebuild the checker.
  ScreenplayDictionary? _dictionary;
  Set<String> _personalWords = const {};
  Set<String> _projectNames = const {};
  Set<String> _documentNames = const {};

  /// Incremented for every checker this editor builds, so a block can tell a
  /// cached result from one that predates a change to the known words.
  int _spellVersion = 0;

  /// Captured in initState because dispose() needs it and `ref` must not be
  /// used from dispose (riverpod throws "Cannot use ref after the widget
  /// was disposed").
  late final StateController<bool> _focusModeController;

  /// Same reason as [_focusModeController]: dispose() clears the status
  /// bar's page readout and must not touch `ref` to do it.
  late final StateController<ScreenplayPosition?> _positionController;

  @override
  void initState() {
    super.initState();
    _repository = ref.read(screenplayRepositoryProvider);
    _focusModeController = ref.read(focusModeProvider.notifier);
    _positionController = ref.read(screenplayPositionProvider.notifier);
    _titleController = TextEditingController(text: widget.document.title);
    _authorController = TextEditingController(text: widget.document.author);
    _copyrightController =
        TextEditingController(text: '${widget.document.copyrightYear}');
    _sceneFilterController = TextEditingController();
    _itemPositions.itemPositions.addListener(_schedulePositionPublish);
    HardwareKeyboard.instance.addHandler(_trackCtrl);
    _loadElements();
  }

  /// Watches the Ctrl key so [_ctrlDown] can gate the page's scroll physics
  /// while Ctrl+wheel zooms. Always returns false -- this only observes, it
  /// never claims the key.
  bool _trackCtrl(KeyEvent event) {
    final held = HardwareKeyboard.instance.isControlPressed;
    if (held != _ctrlDown && mounted) {
      setState(() => _ctrlDown = held);
    }
    return false;
  }

  @override
  void didUpdateWidget(covariant ScreenplayEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.document.id != oldWidget.document.id) {
      _saveDebounce?.cancel();
      _titleDebounce?.cancel();
      _dirty = false;
      _loading = true;
      _titleController.text = widget.document.title;
      _authorController.text = widget.document.author;
      _copyrightController.text = '${widget.document.copyrightYear}';
      _loadElements();
    }
  }

  @override
  void dispose() {
    // Leaving the editor by any path (delete, switch to PDF, navigate away)
    // should also leave Focus Mode -- the screens on the other side of
    // those paths don't have their own toggle to undo it.
    _focusModeController.state = false;
    // The status bar's page readout belongs to this editor; leave nothing
    // behind for the next screen to display. Deferred past this frame:
    // writing provider state while the tree is being torn down throws
    // StateNotifierListenerError, and the container may itself be gone by
    // the time the callback runs.
    _itemPositions.itemPositions.removeListener(_schedulePositionPublish);
    HardwareKeyboard.instance.removeHandler(_trackCtrl);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        _positionController.state = null;
      } catch (_) {
        // Provider container already disposed; nothing to clear.
      }
    });
    _suggestionsOverlayEntry?.remove();
    _suggestionsOverlayEntry = null;
    _saveDebounce?.cancel();
    _titleDebounce?.cancel();
    _titlePageDebounce?.cancel();
    _typingBurstTimer?.cancel();
    _spellSweepDebounce?.cancel();
    if (_dirty && !_deleted) {
      // Fire-and-forget flush so edits survive tab teardown.
      _repository.saveElements(
        document: widget.document,
        elements: _snapshot(),
      );
    }
    for (final block in _blocks) {
      block.dispose();
    }
    _titleController.dispose();
    _authorController.dispose();
    _copyrightController.dispose();
    _sceneFilterController.dispose();
    super.dispose();
  }

  Future<void> _loadElements() async {
    final documentId = widget.document.id;
    final elements = await _repository.fetchElements(documentId);
    if (!mounted || widget.document.id != documentId) {
      return;
    }
    for (final block in _blocks) {
      block.dispose();
    }
    _hideSuggestions();
    _blocks.clear();
    _undoStack.clear();
    _redoStack.clear();
    _typingBurstTimer?.cancel();
    _typingBurstTimer = null;
    _typingBurstBlock = null;
    if (elements.isEmpty) {
      _blocks.add(_createBlock(ScreenplayElementType.sceneHeading, ''));
    } else {
      for (final element in elements) {
        _blocks.add(_createBlock(
          element.type,
          element.content,
          id: element.id,
          createdAt: element.createdAt,
        ));
      }
    }
    _focusedIndex = 0;
    // A script written before automatic (CONT'D) -- or imported from
    // elsewhere -- gets its marks brought in line here rather than only
    // once the writer happens to edit near them. Deliberately not marked
    // dirty: reapplying the same rule on every open is deterministic, so
    // there is nothing to write back until a real edit.
    _refreshContinueds();
    // Loading isn't an edit, so it never reaches _markDirty.
    _invalidateModel();
    // The names harvested from the previous document mean nothing here.
    _documentNames = const {};
    _spellIssueCount = 0;
    _updateSpellChecker();
    _scheduleSpellSweep();
    setState(() => _loading = false);
    // The scroll listener only fires once the reader moves; publish the
    // opening position so the status bar isn't blank until then.
    WidgetsBinding.instance.addPostFrameCallback((_) => _publishPosition());
    if (elements.isNotEmpty) {
      unawaited(_syncMasterLists(elements));
    }
  }

  // --- block plumbing ------------------------------------------------------

  _ElementBlock _createBlock(
    ScreenplayElementType type,
    String text, {
    String? id,
    DateTime? createdAt,
  }) {
    final block = _ElementBlock(
      id: id ?? _uuid.v4(),
      createdAt: createdAt ?? DateTime.now(),
      type: type,
      text: text,
    );
    block.controller.issueResolver = () => block.issues(_spellChecker);
    block.focusNode = FocusNode(
      onKeyEvent: (node, event) => _onBlockKey(block, event),
    );
    block.focusNode.addListener(() {
      if (!mounted) return;
      if (block.focusNode.hasFocus) {
        final index = _blocks.indexOf(block);
        if (index >= 0) {
          _focusedIndex = index;
        }
        _updateSuggestions(block);
      } else {
        if (_suggestionsBlock == block) {
          _hideSuggestions();
        }
        // The caret has left this cue, so its "(CONT'D)" can be settled
        // now without the rewrite landing under the writer's fingers.
        // Only cues can change the marks, so nothing else pays for this.
        if (block.type == ScreenplayElementType.character &&
            _refreshContinueds()) {
          _markDirty();
        }
      }
      setState(() {});
    });
    return block;
  }

  /// Disposing a focus node from inside its own key/focus callback crashes;
  /// defer to after the frame that removes its text field.
  void _disposeLater(_ElementBlock block) {
    WidgetsBinding.instance.addPostFrameCallback((_) => block.dispose());
  }

  void _focusBlock(_ElementBlock block, int offset) {
    block.controller.selection = TextSelection.collapsed(offset: offset);
    // Rows render as static Text unless they are _focusedIndex, so the
    // field has to exist before focus is requested -- otherwise there is
    // no EditableText for the focus node to attach to.
    final index = _blocks.indexOf(block);
    if (index >= 0 && index != _focusedIndex) {
      _focusedIndex = index;
      if (mounted) {
        setState(() {});
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        block.focusNode.requestFocus();
      }
    });
  }

  List<ScreenplayElement> _snapshot() {
    final now = DateTime.now();
    return [
      for (var i = 0; i < _blocks.length; i++)
        ScreenplayElement(
          id: _blocks[i].id,
          documentId: widget.document.id,
          projectId: widget.document.projectId,
          type: _blocks[i].type,
          content: _blocks[i].controller.text,
          orderIndex: i,
          createdAt: _blocks[i].createdAt,
          updatedAt: now,
        ),
    ];
  }

  // --- undo / redo -----------------------------------------------------

  List<_ElementSnapshot> _captureSnapshot() {
    return [
      for (final b in _blocks)
        _ElementSnapshot(
          id: b.id,
          createdAt: b.createdAt,
          type: b.type,
          text: b.controller.text,
        ),
    ];
  }

  /// Pushes the current document state onto the undo stack. Pass
  /// [overrideBlock]/[overrideText] when the caller's own edit has already
  /// mutated that block's controller -- substituting its pre-edit text so
  /// the pushed snapshot reflects state *before* this change, not after.
  void _pushUndoSnapshot({_ElementBlock? overrideBlock, String? overrideText}) {
    _undoStack.add([
      for (final b in _blocks)
        _ElementSnapshot(
          id: b.id,
          createdAt: b.createdAt,
          type: b.type,
          text: identical(b, overrideBlock) ? overrideText! : b.controller.text,
        ),
    ]);
    _redoStack.clear();
  }

  /// Ends the in-progress typing burst (if any), syncing its block's
  /// [_ElementBlock.checkpointText] to the text typed so far so the *next*
  /// burst -- or a structural edit -- captures an accurate "before" state.
  void _commitTypingBurstCheckpoint() {
    _typingBurstTimer?.cancel();
    _typingBurstTimer = null;
    final block = _typingBurstBlock;
    if (block != null) {
      block.checkpointText = block.controller.text;
      _typingBurstBlock = null;
    }
  }

  /// Groups consecutive keystrokes in the same block into one undo step:
  /// the first keystroke since the last checkpoint pushes a snapshot (using
  /// the block's pre-burst text), then a short idle timer closes the burst
  /// so a later keystroke starts a fresh one -- the same "group by pause"
  /// behavior as most word processors' undo.
  void _trackTypingBurst(_ElementBlock block) {
    if (_typingBurstBlock != block) {
      _commitTypingBurstCheckpoint();
      _pushUndoSnapshot(
          overrideBlock: block, overrideText: block.checkpointText);
      _typingBurstBlock = block;
    }
    _typingBurstTimer?.cancel();
    _typingBurstTimer = Timer(const Duration(milliseconds: 700), () {
      block.checkpointText = block.controller.text;
      _typingBurstTimer = null;
      _typingBurstBlock = null;
    });
  }

  /// Replaces the block list with [snapshot], deferring disposal of the
  /// old blocks' focus nodes to after this frame -- this runs from inside
  /// the currently-focused block's own key handler (Ctrl+Z), and disposing
  /// a focus node from within its own callback crashes.
  void _restoreSnapshot(List<_ElementSnapshot> snapshot) {
    _hideSuggestions();
    final oldBlocks = List<_ElementBlock>.from(_blocks);
    final restored = snapshot.isEmpty
        ? [_createBlock(ScreenplayElementType.sceneHeading, '')]
        : [
            for (final entry in snapshot)
              _createBlock(entry.type, entry.text,
                  id: entry.id, createdAt: entry.createdAt),
          ];
    _blocks
      ..clear()
      ..addAll(restored);
    _focusedIndex = _focusedIndex.clamp(0, _blocks.length - 1);
    _typingBurstBlock = null;
    _typingBurstTimer?.cancel();
    _typingBurstTimer = null;
    _markDirty();
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final block in oldBlocks) {
        block.dispose();
      }
    });
    final target = _blocks[_focusedIndex];
    _focusBlock(target, target.controller.text.length);
  }

  void _undo() {
    _commitTypingBurstCheckpoint();
    if (_undoStack.isEmpty) {
      return;
    }
    final current = _captureSnapshot();
    final previous = _undoStack.removeLast();
    _redoStack.add(current);
    _restoreSnapshot(previous);
  }

  void _redo() {
    _commitTypingBurstCheckpoint();
    if (_redoStack.isEmpty) {
      return;
    }
    final current = _captureSnapshot();
    final next = _redoStack.removeLast();
    _undoStack.add(current);
    _restoreSnapshot(next);
  }

  // --- autosave ------------------------------------------------------------

  void _markDirty() {
    // Every edit path funnels through here (including undo/redo restore),
    // so this is where the cached page/scene model is dropped.
    _invalidateModel();
    _dirty = true;
    _saveStatus = _SaveStatus.pending;
    _saveDebounce?.cancel();
    _saveDebounce = Timer(const Duration(milliseconds: 900), _saveNow);
    _scheduleSpellSweep();
  }

  Future<void> _saveNow() async {
    _saveDebounce?.cancel();
    if (_deleted || !_dirty) {
      return;
    }
    _dirty = false;
    if (mounted) {
      setState(() => _saveStatus = _SaveStatus.saving);
    }
    try {
      final elements = _snapshot();
      await _repository.saveElements(
        document: widget.document,
        elements: elements,
      );
      if (mounted) {
        setState(() =>
            _saveStatus = _dirty ? _SaveStatus.pending : _SaveStatus.saved);
      }
      unawaited(_syncMasterLists(elements));
    } catch (error) {
      _dirty = true;
      if (mounted) {
        setState(() => _saveStatus = _SaveStatus.pending);
        showErrorSnackBar(context, 'Failed to save screenplay: $error');
      }
    }
  }

  // --- master list sync (Cast / Location / Props) --------------------------

  /// Diffs this screenplay's scene headings, character cues, and flagged
  /// props against the project's Cast/Location/Props master lists and adds
  // --- spelling ----------------------------------------------------------

  static final _spellWordPattern = RegExp(r"[A-Za-z][A-Za-z'’]*");

  /// Rebuilds [_spellChecker] from [_dictionary] and the three name sets,
  /// but only when one of them actually changed -- a new checker carries a
  /// new version, which throws away every block's cached result.
  void _updateSpellChecker() {
    final dictionary = _dictionary;
    if (dictionary == null) {
      _spellChecker = null;
      _knownWords = const {};
      return;
    }
    final known = <String>{
      ..._personalWords,
      ..._ignoredWords,
      ..._projectNames,
      ..._documentNames,
    };
    final existing = _spellChecker;
    if (existing != null &&
        identical(existing.dictionary, dictionary) &&
        known.length == _knownWords.length &&
        known.containsAll(_knownWords)) {
      return;
    }
    _knownWords = known;
    _spellChecker = ScreenplaySpellChecker(
      dictionary: dictionary,
      knownWords: known,
      version: ++_spellVersion,
    );
    if (existing == null) {
      _scheduleSpellSweep();
    }
  }

  /// Names the script supplies itself, so they aren't underlined as typos:
  /// every word of every character cue, and any word written in capitals in
  /// action or dialogue -- screenplay convention for a character's first
  /// appearance or a prop worth noticing.
  ///
  /// Scene headings and transitions contribute nothing, because they are
  /// entirely capitals: harvesting them would mean a misspelled heading
  /// taught itself to the checker and could never be flagged.
  Set<String> _harvestDocumentNames() {
    final names = <String>{};
    for (final block in _blocks) {
      final text = block.controller.text;
      if (text.isEmpty) {
        continue;
      }
      final isCue = block.type == ScreenplayElementType.character;
      if (!isCue && block.type.isUpperCase) {
        continue;
      }
      for (final match in _spellWordPattern.allMatches(text)) {
        final word = match[0]!;
        if (isCue) {
          names.add(word.toLowerCase());
        } else if (word.length > 1 && word == word.toUpperCase()) {
          names.add(word.toLowerCase());
        }
      }
    }
    return names;
  }

  /// Re-harvests names and recounts misspellings once editing pauses.
  void _scheduleSpellSweep() {
    _spellSweepDebounce?.cancel();
    if (_spellChecker == null) {
      return;
    }
    _spellSweepDebounce =
        Timer(const Duration(milliseconds: 1200), _sweepSpelling);
  }

  void _sweepSpelling() {
    if (!mounted) {
      return;
    }
    final names = _harvestDocumentNames();
    if (names.length != _documentNames.length ||
        !names.containsAll(_documentNames)) {
      _documentNames = names;
      _updateSpellChecker();
    }
    final checker = _spellChecker;
    if (checker == null) {
      return;
    }
    var count = 0;
    for (final block in _blocks) {
      count += block.issues(checker).length;
    }
    if (count != _spellIssueCount) {
      setState(() => _spellIssueCount = count);
    } else {
      // The checker may have been rebuilt above; repaint so rows pick up
      // names that have just become known.
      setState(() {});
    }
  }

  /// Replaces the misspelled run behind [issue] with [replacement].
  void _applySpellSuggestion(
    _ElementBlock block,
    SpellIssue issue,
    String replacement,
  ) {
    final text = block.controller.text;
    // The menu was built a moment ago; if the text moved on under it, doing
    // nothing beats replacing the wrong characters.
    if (issue.end > text.length ||
        text.substring(issue.start, issue.end) != issue.word) {
      return;
    }
    _commitTypingBurstCheckpoint();
    _pushUndoSnapshot();
    final updated = text.replaceRange(issue.start, issue.end, replacement);
    _suppressChangeTracking = true;
    block.controller.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(
        offset: issue.start + replacement.length,
      ),
    );
    _suppressChangeTracking = false;
    block.checkpointText = updated;
    _markDirty();
    setState(() {});
  }

  /// Teaches [word] to the app for good, across every project.
  void _addWordToDictionary(String word) {
    ref.read(personalDictionaryProvider.notifier).add(word);
  }

  /// Silences [word] for this editing session only.
  void _ignoreWord(String word) {
    setState(() {
      _ignoredWords.add(word.toLowerCase().replaceAll('’', "'"));
      _updateSpellChecker();
    });
    _scheduleSpellSweep();
  }

  // --- selection tagging -------------------------------------------------

  /// Longest selection offered for tagging. Past this it's prose, not a
  /// name, and the menu would just be noise.
  static const _maxTaggableLength = 80;

  /// Right-click menu for an element's text field: the platform's own
  /// cut/copy/paste entries, plus "Add to <list>" for the current selection.
  ///
  /// [_syncMasterLists] already harvests locations from scene headings,
  /// characters from cues, and props from action lines — but only from those
  /// structured positions. This covers what that can't see: a prop named in
  /// dialogue, a character referenced mid-action, a location mentioned in
  /// passing.
  Widget _buildTaggingContextMenu(
    BuildContext context,
    EditableTextState editableTextState,
  ) {
    final items = <ContextMenuButtonItem>[
      ...editableTextState.contextMenuButtonItems,
    ];

    final value = editableTextState.textEditingValue;
    final selection = value.selection;
    final selected = selection.isValid && !selection.isCollapsed
        ? selection.textInside(value.text).trim()
        : '';

    // Spelling first: a right-click on a red-underlined word is asking about
    // that word, so its corrections shouldn't sit below cut/copy/paste.
    // Right-clicking moves the caret on desktop, so the clicked word is the
    // one the selection now sits in.
    final checker = _spellChecker;
    final block =
        _focusedIndex >= 0 && _focusedIndex < _blocks.length
            ? _blocks[_focusedIndex]
            : null;
    if (checker != null && block != null && selection.isValid) {
      final issue = ScreenplaySpellChecker.issueAt(
        block.issues(checker),
        selection.baseOffset,
      );
      if (issue != null) {
        final suggestions = checker.suggestionsFor(issue.word);
        final spellingItems = <ContextMenuButtonItem>[
          for (final suggestion in suggestions)
            ContextMenuButtonItem(
              label: suggestion,
              onPressed: () {
                editableTextState.hideToolbar();
                _applySpellSuggestion(block, issue, suggestion);
              },
            ),
          if (suggestions.isEmpty)
            ContextMenuButtonItem(
              label: 'No suggestions',
              onPressed: editableTextState.hideToolbar,
            ),
          ContextMenuButtonItem(
            label: 'Add to dictionary',
            onPressed: () {
              editableTextState.hideToolbar();
              _addWordToDictionary(issue.word);
            },
          ),
          ContextMenuButtonItem(
            label: 'Ignore in this script',
            onPressed: () {
              editableTextState.hideToolbar();
              _ignoreWord(issue.word);
            },
          ),
        ];
        items.insertAll(0, spellingItems);
      }
    }

    if (selected.isNotEmpty && selected.length <= _maxTaggableLength) {
      final projectId = widget.document.projectId;
      final categories = _taggableCategories(projectId);

      for (final category in categories) {
        final existing =
            ref.read(tagValuesProvider(category.id)).valueOrNull ?? const [];
        final already = existing.any(
          (tagValue) =>
              tagValue.name.toLowerCase() == selected.toLowerCase(),
        );
        items.add(
          ContextMenuButtonItem(
            // Shown rather than hidden when already present, so it reads as
            // "already captured" instead of looking like a missing action.
            label: already
                ? 'In ${category.name} ✓'
                : 'Add to ${category.name}',
            onPressed: () {
              editableTextState.hideToolbar();
              if (already) {
                return;
              }
              _addSelectionToCategory(category, selected);
            },
          ),
        );
      }

      items.add(
        ContextMenuButtonItem(
          label: 'Add to new list…',
          onPressed: () {
            editableTextState.hideToolbar();
            _addSelectionToNewCategory(selected);
          },
        ),
      );
    }

    return AdaptiveTextSelectionToolbar.buttonItems(
      anchors: editableTextState.contextMenuAnchors,
      buttonItems: items,
    );
  }

  /// Cast and Location first (they back the shot table's built-in fields),
  /// then the project's custom lists in their display order.
  List<TagCategory> _taggableCategories(String projectId) {
    return orderCategoriesForTagging(
      ref.read(tagCategoriesProvider(projectId)).valueOrNull ?? const [],
    );
  }

  /// Adds [name] to [category], re-checking against the database rather than
  /// trusting the cached list the menu was built from.
  Future<void> _addSelectionToCategory(
    TagCategory category,
    String name,
  ) async {
    try {
      final repository = ref.read(tagRepositoryProvider);
      final existing = (await repository.fetchValues(category.id))
          .map((tagValue) => tagValue.name.toLowerCase())
          .toSet();
      if (existing.contains(name.toLowerCase())) {
        if (mounted) {
          showInfoSnackBar(context, '"$name" is already in ${category.name}');
        }
        return;
      }
      await repository.createValue(
          category.id, widget.document.projectId, name);
      if (mounted) {
        showInfoSnackBar(context, 'Added "$name" to ${category.name}');
      }
    } catch (error, stackTrace) {
      _logger.w('Tagging "$name" into ${category.name} failed',
          error: error, stackTrace: stackTrace);
      if (mounted) {
        showErrorSnackBar(context, 'Could not add "$name": $error');
      }
    }
  }

  /// Prompts for a new custom list, creates it, and puts [name] in it.
  Future<void> _addSelectionToNewCategory(String name) async {
    final controller = TextEditingController();
    final listName = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('New list'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'List name',
            hintText: 'Vehicles',
          ),
          onSubmitted: (value) => Navigator.pop(dialogContext, value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    controller.dispose();

    final trimmed = listName?.trim() ?? '';
    if (trimmed.isEmpty) {
      return;
    }
    try {
      final repository = ref.read(tagRepositoryProvider);
      // Reuse a list of the same name rather than creating a duplicate.
      final existing = _taggableCategories(widget.document.projectId);
      TagCategory? category;
      for (final candidate in existing) {
        if (candidate.name.toLowerCase() == trimmed.toLowerCase()) {
          category = candidate;
          break;
        }
      }
      category ??= await repository.createCustomCategory(
          widget.document.projectId, trimmed);
      await _addSelectionToCategory(category, name);
    } catch (error, stackTrace) {
      _logger.w('Creating list "$trimmed" failed',
          error: error, stackTrace: stackTrace);
      if (mounted) {
        showErrorSnackBar(context, 'Could not create "$trimmed": $error');
      }
    }
  }

  /// whatever's new -- so writing "INT. COFFEE SHOP - DAY" or a fresh
  /// character cue keeps those dropdowns (shot list, call sheet, ...) in
  /// sync without a separate "Autofill from Screenplay" step. Runs after
  /// elements finish saving, not on every keystroke; best-effort -- a
  /// failure here shouldn't interrupt writing.
  Future<void> _syncMasterLists(List<ScreenplayElement> elements) async {
    final projectId = widget.document.projectId;

    try {
      final result = await ScreenplayParser.breakdownElements(elements);
      if (!mounted || widget.document.projectId != projectId) {
        return;
      }
      final locations = result.locations;
      final characters = result.characters;
      final props = result.props;
      if (locations.isEmpty && characters.isEmpty && props.isEmpty) {
        return;
      }

      final tagRepository = ref.read(tagRepositoryProvider);
      final categories =
          await ref.read(tagCategoriesProvider(projectId).future);

      TagCategory? castCategory;
      TagCategory? locationCategory;
      for (final category in categories) {
        if (category.kind == TagCategoryKind.cast) castCategory = category;
        if (category.kind == TagCategoryKind.location) {
          locationCategory = category;
        }
      }
      if (castCategory == null || locationCategory == null) {
        return;
      }

      var addedCast = 0;
      var addedLocations = 0;
      var addedProps = 0;

      if (characters.isNotEmpty) {
        final existing = (await tagRepository.fetchValues(castCategory.id))
            .map((v) => v.name.toLowerCase())
            .toSet();
        for (final name in characters) {
          if (existing.add(name.toLowerCase())) {
            await tagRepository.createValue(castCategory.id, projectId, name);
            addedCast++;
          }
        }
      }

      if (locations.isNotEmpty) {
        final existing = (await tagRepository.fetchValues(locationCategory.id))
            .map((v) => v.name.toLowerCase())
            .toSet();
        for (final name in locations) {
          if (existing.add(name.toLowerCase())) {
            await tagRepository.createValue(
                locationCategory.id, projectId, name);
            addedLocations++;
          }
        }
      }

      if (props.isNotEmpty) {
        TagCategory? propsCategory;
        for (final category in categories) {
          if (category.kind == TagCategoryKind.custom &&
              category.name.toLowerCase() == 'props') {
            propsCategory = category;
            break;
          }
        }
        final existing = propsCategory == null
            ? <String>{}
            : (await tagRepository.fetchValues(propsCategory.id))
                .map((v) => v.name.toLowerCase())
                .toSet();
        for (final name in props) {
          if (existing.add(name.toLowerCase())) {
            propsCategory ??=
                await tagRepository.createCustomCategory(projectId, 'Props');
            await tagRepository.createValue(propsCategory.id, projectId, name);
            addedProps++;
          }
        }
      }

      if (!mounted || (addedCast + addedLocations + addedProps) == 0) {
        return;
      }
      final parts = <String>[
        if (addedCast > 0) '$addedCast cast',
        if (addedLocations > 0)
          '$addedLocations location${addedLocations == 1 ? '' : 's'}',
        if (addedProps > 0) '$addedProps prop${addedProps == 1 ? '' : 's'}',
      ];
      showInfoSnackBar(context, 'Added ${parts.join(', ')} to project lists');
    } catch (error, stackTrace) {
      _logger.w('Screenplay master-list sync failed',
          error: error, stackTrace: stackTrace);
    }
  }

  // --- autocomplete ----------------------------------------------------

  /// Project Location values plus any locations already typed into this
  /// screenplay's scene headings that haven't reached the master list yet
  /// (e.g. this document hasn't autosaved/synced since they were typed).
  List<String> _locationCandidates() {
    final projectId = widget.document.projectId;
    final fromProject = ref
        .read(locationTagValuesProvider(projectId))
        .map((v) => v.name)
        .toList();
    final seen = fromProject.map((n) => n.toUpperCase()).toSet();
    final local = <String>[];
    for (final b in _blocks) {
      if (b.type != ScreenplayElementType.sceneHeading) continue;
      final location =
          ScreenplayParser.locationFromHeading(b.controller.text.trim());
      if (location != null && seen.add(location.toUpperCase())) {
        local.add(location);
      }
    }
    return [...fromProject, ...local];
  }

  /// Project Cast values plus any character names already typed into this
  /// screenplay that haven't reached the master list yet (see
  /// [_locationCandidates]), ranked by dialogue recency relative to the
  /// block at [beforeIndex]: recent speakers first, with the ping-pong
  /// partner (previous-but-one speaker) above whoever just spoke.
  List<String> _characterCandidates(int beforeIndex) {
    final projectId = widget.document.projectId;
    final fromProject =
        ref.read(castTagValuesProvider(projectId)).map((v) => v.name).toList();
    final seen = fromProject.map((n) => n.toUpperCase()).toSet();
    final local = <String>[];
    final precedingCues = <String>[];
    for (var i = 0; i < _blocks.length; i++) {
      final b = _blocks[i];
      if (b.type != ScreenplayElementType.character) continue;
      final name = ScreenplayParser.characterFromCue(b.controller.text.trim());
      if (name == null) continue;
      if (seen.add(name.toUpperCase())) {
        local.add(name);
      }
      if (i < beforeIndex) {
        precedingCues.add(name);
      }
    }
    return ScreenplayAutocomplete.rankCharacters(
        [...fromProject, ...local], precedingCues);
  }

  AutocompleteResult? _computeSuggestions(_ElementBlock block) {
    final text = block.controller.text;
    switch (block.type) {
      case ScreenplayElementType.sceneHeading:
        return ScreenplayAutocomplete.sceneHeading(text, _locationCandidates());
      case ScreenplayElementType.character:
        final index = _blocks.indexOf(block);
        return ScreenplayAutocomplete.character(
            text, _characterCandidates(index < 0 ? _blocks.length : index));
      case ScreenplayElementType.transition:
        return ScreenplayAutocomplete.transition(text);
      case ScreenplayElementType.parenthetical:
        return ScreenplayAutocomplete.parenthetical(text);
      case ScreenplayElementType.action:
      case ScreenplayElementType.dialogue:
        return null;
    }
  }

  void _updateSuggestions(_ElementBlock block) {
    if (!block.focusNode.hasFocus) {
      _hideSuggestions();
      return;
    }
    final result = _computeSuggestions(block);
    if (result == null || result.options.isEmpty) {
      _hideSuggestions();
      return;
    }
    _suggestionsBlock = block;
    _suggestionOptions = result.options;
    _suggestionReplaceStart = result.replaceStart;
    _suggestionHighlight = 0;
    if (_suggestionsOverlayEntry == null) {
      _suggestionsOverlayEntry =
          OverlayEntry(builder: (_) => _buildSuggestionsOverlay());
      Overlay.of(context).insert(_suggestionsOverlayEntry!);
    } else {
      _suggestionsOverlayEntry!.markNeedsBuild();
    }
  }

  void _hideSuggestions() {
    if (_suggestionsOverlayEntry == null) {
      return;
    }
    _suggestionsBlock = null;
    _suggestionOptions = const [];
    _suggestionHighlight = 0;
    _suggestionsOverlayEntry?.remove();
    _suggestionsOverlayEntry = null;
  }

  void _moveSuggestionHighlight(int delta) {
    if (_suggestionOptions.isEmpty) {
      return;
    }
    _suggestionHighlight =
        (_suggestionHighlight + delta) % _suggestionOptions.length;
    if (_suggestionHighlight < 0) {
      _suggestionHighlight += _suggestionOptions.length;
    }
    _suggestionsOverlayEntry?.markNeedsBuild();
  }

  /// Inserts [explicitValue] (a clicked option) or the currently highlighted
  /// one at [_suggestionReplaceStart]. Scene headings auto-advance to the
  /// next phase -- a prefix pick reopens location suggestions, a location
  /// pick reopens DAY/NIGHT suggestions -- so a whole heading can be
  /// completed without leaving the keyboard.
  void _acceptSuggestion([String? explicitValue]) {
    final block = _suggestionsBlock;
    if (block == null || _suggestionOptions.isEmpty) {
      return;
    }
    final value = explicitValue ??
        _suggestionOptions[
            _suggestionHighlight.clamp(0, _suggestionOptions.length - 1)];
    final text = block.controller.text;
    var start = _suggestionReplaceStart.clamp(0, text.length);

    var insertion = value;
    var reopen = false;
    if (block.type == ScreenplayElementType.sceneHeading) {
      if (ScreenplayAutocomplete.headingPrefixes.contains(value)) {
        // A prefix pick replaces the whole line typed so far -- it may be
        // offered while the text is a shorter prefix of it ("INT." ->
        // "INT./EXT.").
        start = 0;
        insertion = '$value ';
        reopen = true;
      } else if (!ScreenplayAutocomplete.dayNightOptions.contains(value)) {
        // Location pick: keep it separated from the prefix even when the
        // user hasn't typed the space after "INT." yet.
        final needsSpace = start > 0 && text[start - 1] != ' ';
        insertion = '${needsSpace ? ' ' : ''}$value - ';
        reopen = true;
      }
    }

    // Replaces from `start` to the end of the current text -- the query
    // being completed is always a suffix (the prefix/location/day-night
    // fragment typed so far), never text with something meaningful after
    // it, so there's nothing from the old suffix to preserve.
    final newText = text.substring(0, start) + insertion;
    _suppressChangeTracking = true;
    block.controller.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: start + insertion.length),
    );
    _suppressChangeTracking = false;
    block.checkpointText = newText;
    _markDirty();
    _hideSuggestions();
    if (reopen) {
      _updateSuggestions(block);
    }
    setState(() {});
  }

  Widget _buildSuggestionsOverlay() {
    final block = _suggestionsBlock;
    if (block == null || _suggestionOptions.isEmpty) {
      return const SizedBox.shrink();
    }
    // Wrapped in the screenplay's own effective theme (not the ambient
    // app theme) -- this popup renders through the root Overlay, outside
    // the Theme override applied around the toolbar/page in build().
    final theme = _screenplayThemeData ?? Theme.of(context);
    final notion = theme.extension<NotionColors>() ?? NotionColors.light;
    // Deliberately NOT wrapped in Positioned: a Positioned box would be
    // laid out at the overlay's origin while the follower merely *paints*
    // at the field's position, so mouse clicks on the popup would hit-test
    // against the empty origin box and fall through to the page beneath.
    // A full-screen follower (Flutter's own RawAutocomplete does the same)
    // keeps painting and hit-testing in agreement, and stays click-through
    // anywhere the popup itself isn't hit.
    return CompositedTransformFollower(
      link: block.layerLink,
      showWhenUnlinked: false,
      offset: const Offset(0, 34),
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 260,
          // TextFieldTapRegion groups the popup with the focused
          // TextField's own tap region -- without it, a mouse click on a
          // suggestion counts as a tap *outside* the field, which
          // unfocuses it and closes this popup before the click's tap-up
          // ever reaches the InkWell.
          child: TextFieldTapRegion(
            child: Theme(
              data: theme,
              child: Material(
                elevation: 6,
                borderRadius: BorderRadius.circular(8),
                color: theme.cardTheme.color ?? theme.colorScheme.surface,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 220),
                  child: ListView.builder(
                    shrinkWrap: true,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    itemCount: _suggestionOptions.length,
                    itemBuilder: (context, i) {
                      final selected = i == _suggestionHighlight;
                      return InkWell(
                        onTap: () => _acceptSuggestion(_suggestionOptions[i]),
                        child: Container(
                          color: selected ? notion.hover : null,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          child: Text(
                            _suggestionOptions[i],
                            style: TextStyle(
                              fontFamily: 'CourierPrime',
                              fontSize: 13.5,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // --- editing operations --------------------------------------------------

  static ScreenplayElementType _nextTypeFor(ScreenplayElementType type) {
    switch (type) {
      case ScreenplayElementType.sceneHeading:
        return ScreenplayElementType.action;
      case ScreenplayElementType.action:
        return ScreenplayElementType.action;
      case ScreenplayElementType.character:
        return ScreenplayElementType.dialogue;
      case ScreenplayElementType.parenthetical:
        return ScreenplayElementType.dialogue;
      case ScreenplayElementType.dialogue:
        return ScreenplayElementType.character;
      case ScreenplayElementType.transition:
        return ScreenplayElementType.sceneHeading;
    }
  }

  /// Tab's next-type convention differs from Enter's: Action -> Character
  /// (Enter keeps consecutive action lines together instead).
  static ScreenplayElementType _nextTypeForTab(ScreenplayElementType type) {
    if (type == ScreenplayElementType.action) {
      return ScreenplayElementType.character;
    }
    return _nextTypeFor(type);
  }

  void _setBlockType(int index, ScreenplayElementType type) {
    if (index < 0 || index >= _blocks.length) {
      return;
    }
    final block = _blocks[index];
    if (block.type == type) {
      block.focusNode.requestFocus();
      return;
    }
    _commitTypingBurstCheckpoint();
    _pushUndoSnapshot();
    block.type = type;
    if (type.isUpperCase) {
      final value = block.controller.value;
      _suppressChangeTracking = true;
      block.controller.value = value.copyWith(text: value.text.toUpperCase());
      _suppressChangeTracking = false;
    }
    block.checkpointText = block.controller.text;
    _refreshContinueds(except: block);
    _markDirty();
    _updateSuggestions(block);
    setState(() {});
    block.focusNode.requestFocus();
  }

  /// Re-derives the automatic "(CONT'D)" marks across the whole script: a
  /// character cue gains one when that character's speech resumes after an
  /// interruption, and loses it again when that stops being true. See
  /// [ScreenplayContd].
  ///
  /// Callers pass the block that holds the caret as [except]: rewriting the
  /// text the writer is standing in would move their caret to the end of the
  /// line (and, mid-name, fight the autocomplete popup), so that one cue
  /// waits and picks up its mark the next time round, once the caret has
  /// moved on. Returns whether anything actually changed, letting callers
  /// that run outside an edit (document load) skip marking the document
  /// dirty.
  bool _refreshContinueds({_ElementBlock? except}) {
    final corrections = ScreenplayContd.corrections([
      for (final block in _blocks)
        (type: block.type, text: block.controller.text),
    ]);
    var changed = false;
    for (final entry in corrections.entries) {
      final block = _blocks[entry.key];
      if (identical(block, except)) {
        continue;
      }
      final text = entry.value;
      _suppressChangeTracking = true;
      block.controller.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
      _suppressChangeTracking = false;
      block.checkpointText = text;
      changed = true;
    }
    return changed;
  }

  void _cycleType(int index, {required bool backward}) {
    if (index < 0 || index >= _blocks.length) {
      return;
    }
    const types = ScreenplayElementType.values;
    final current = types.indexOf(_blocks[index].type);
    final next = (current + (backward ? types.length - 1 : 1)) % types.length;
    _setBlockType(index, types[next]);
  }

  /// Enter/Tab: text before the caret stays; text after it moves to a new
  /// block below. An empty remainder starts the conventional next element
  /// type, per [nextTypeFor] (Enter and Tab use different conventions).
  void _splitBlock(
    int index, {
    ScreenplayElementType Function(ScreenplayElementType) nextTypeFor =
        _nextTypeFor,
  }) {
    final block = _blocks[index];
    _commitTypingBurstCheckpoint();
    _pushUndoSnapshot();
    final value = block.controller.value;
    final text = value.text;
    final start = value.selection.isValid ? value.selection.start : text.length;
    final end = value.selection.isValid ? value.selection.end : text.length;
    final before = text.substring(0, start);
    final after = text.substring(end);

    _suppressChangeTracking = true;
    block.controller.value = TextEditingValue(
      text: before,
      selection: TextSelection.collapsed(offset: before.length),
    );
    _suppressChangeTracking = false;
    block.checkpointText = before;
    final newBlock = _createBlock(
      after.isEmpty ? nextTypeFor(block.type) : block.type,
      after,
    );
    _blocks.insert(index + 1, newBlock);
    _focusedIndex = index + 1;
    _refreshContinueds(except: newBlock);
    _markDirty();
    setState(() {});
    _focusBlock(newBlock, 0);
  }

  void _mergeWithPrevious(int index) {
    if (index <= 0) {
      return;
    }
    _commitTypingBurstCheckpoint();
    _pushUndoSnapshot();
    final previous = _blocks[index - 1];
    final current = _blocks[index];
    final previousText = previous.controller.text;
    if (previousText.isEmpty) {
      // Merging into an empty block keeps the surviving text's type.
      previous.type = current.type;
    }
    final mergedText = previousText + current.controller.text;
    _suppressChangeTracking = true;
    previous.controller.value = TextEditingValue(
      text: mergedText,
      selection: TextSelection.collapsed(offset: previousText.length),
    );
    _suppressChangeTracking = false;
    previous.checkpointText = mergedText;
    _blocks.removeAt(index);
    _disposeLater(current);
    _focusedIndex = index - 1;
    _refreshContinueds(except: previous);
    _markDirty();
    setState(() {});
    _focusBlock(previous, previousText.length);
  }

  void _mergeWithNext(int index) {
    if (index < 0 || index >= _blocks.length - 1) {
      return;
    }
    _commitTypingBurstCheckpoint();
    _pushUndoSnapshot();
    final current = _blocks[index];
    final next = _blocks[index + 1];
    final currentText = current.controller.text;
    if (currentText.isEmpty) {
      current.type = next.type;
    }
    final mergedText = currentText + next.controller.text;
    _suppressChangeTracking = true;
    current.controller.value = TextEditingValue(
      text: mergedText,
      selection: TextSelection.collapsed(offset: currentText.length),
    );
    _suppressChangeTracking = false;
    current.checkpointText = mergedText;
    _blocks.removeAt(index + 1);
    _disposeLater(next);
    _refreshContinueds(except: current);
    _markDirty();
    setState(() {});
  }

  KeyEventResult _onBlockKey(_ElementBlock block, KeyEvent event) {
    if (event is KeyUpEvent) {
      return KeyEventResult.ignored;
    }
    final index = _blocks.indexOf(block);
    if (index < 0) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final selection = block.controller.selection;
    final textLength = block.controller.text.length;
    final shift = HardwareKeyboard.instance.isShiftPressed;
    final ctrl = HardwareKeyboard.instance.isControlPressed;
    final composing = block.controller.value.composing.isValid;

    // Autocomplete popup takes priority over the normal Enter/Tab/Escape/
    // arrow-key handling below while it's open -- e.g. Enter accepts the
    // highlighted suggestion instead of splitting the block.
    if (_suggestionsBlock == block && _suggestionOptions.isNotEmpty) {
      if (key == LogicalKeyboardKey.arrowDown && event is KeyDownEvent) {
        _moveSuggestionHighlight(1);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowUp && event is KeyDownEvent) {
        _moveSuggestionHighlight(-1);
        return KeyEventResult.handled;
      }
      if ((key == LogicalKeyboardKey.enter ||
              key == LogicalKeyboardKey.numpadEnter ||
              key == LogicalKeyboardKey.tab) &&
          event is KeyDownEvent &&
          !composing) {
        _acceptSuggestion();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.escape && event is KeyDownEvent) {
        _hideSuggestions();
        return KeyEventResult.handled;
      }
    }

    if ((key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.numpadEnter) &&
        !shift &&
        !composing) {
      if (event is KeyDownEvent) {
        _splitBlock(index);
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.tab && !composing) {
      if (event is KeyDownEvent) {
        if (shift) {
          _cycleType(index, backward: true);
        } else {
          _splitBlock(index, nextTypeFor: _nextTypeForTab);
        }
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.backspace &&
        selection.isValid &&
        selection.isCollapsed &&
        selection.baseOffset == 0 &&
        index > 0) {
      _mergeWithPrevious(index);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.delete &&
        selection.isValid &&
        selection.isCollapsed &&
        selection.baseOffset == textLength &&
        index < _blocks.length - 1) {
      _mergeWithNext(index);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape &&
        event is KeyDownEvent &&
        ref.read(focusModeProvider)) {
      ref.read(focusModeProvider.notifier).state = false;
      return KeyEventResult.handled;
    }
    if (ctrl && event is KeyDownEvent) {
      // Handled entirely by our own document-level undo stack (covers
      // element-type/split/merge changes, not just character edits) --
      // returning handled here keeps the native per-field TextField undo
      // from also firing and reverting just the text.
      if (key == LogicalKeyboardKey.keyZ) {
        if (shift) {
          _redo();
        } else {
          _undo();
        }
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyY) {
        _redo();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyG) {
        _promptGoToPage();
        return KeyEventResult.handled;
      }
      // Browser-standard zoom keys. Ctrl+0 is checked before the Ctrl+1…6
      // element-type digits below, which deliberately stop at 6.
      final zoomNotifier =
          ref.read(scriptZoomProvider(widget.document.projectId).notifier);
      if (key == LogicalKeyboardKey.digit0 ||
          key == LogicalKeyboardKey.numpad0) {
        zoomNotifier.reset();
        return KeyEventResult.handled;
      }
      // Ctrl+= carries the unshifted key on most layouts, so accept both it
      // and the shifted +, plus the numpad's own.
      if (key == LogicalKeyboardKey.equal ||
          key == LogicalKeyboardKey.add ||
          key == LogicalKeyboardKey.numpadAdd) {
        zoomNotifier.increase();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.minus ||
          key == LogicalKeyboardKey.numpadSubtract) {
        zoomNotifier.decrease();
        return KeyEventResult.handled;
      }
      const digits = [
        LogicalKeyboardKey.digit1,
        LogicalKeyboardKey.digit2,
        LogicalKeyboardKey.digit3,
        LogicalKeyboardKey.digit4,
        LogicalKeyboardKey.digit5,
        LogicalKeyboardKey.digit6,
      ];
      final digitIndex = digits.indexOf(key);
      if (digitIndex >= 0) {
        _setBlockType(index, ScreenplayElementType.values[digitIndex]);
        return KeyEventResult.handled;
      }
    }
    if ((key == LogicalKeyboardKey.arrowUp ||
            key == LogicalKeyboardKey.arrowLeft) &&
        selection.isValid &&
        selection.isCollapsed &&
        selection.baseOffset == 0 &&
        index > 0) {
      final previous = _blocks[index - 1];
      _focusBlock(previous, previous.controller.text.length);
      return KeyEventResult.handled;
    }
    if ((key == LogicalKeyboardKey.arrowDown ||
            key == LogicalKeyboardKey.arrowRight) &&
        selection.isValid &&
        selection.isCollapsed &&
        selection.baseOffset == textLength &&
        index < _blocks.length - 1) {
      _focusBlock(_blocks[index + 1], 0);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// Newlines arriving through the text itself (soft-keyboard Enter, or a
  /// multi-line paste) split into blocks; pastes get per-line type detection.
  void _handleTextChanged(_ElementBlock block) {
    // A structural edit (split/merge/retype) just assigned this block's
    // controller.value programmatically; that edit already recorded its
    // own undo snapshot, so the onChanged it triggers here is a no-op.
    if (_suppressChangeTracking) {
      return;
    }
    final text = block.controller.text;
    if (!text.contains('\n')) {
      _trackTypingBurst(block);
      _markDirty();
      _updateSuggestions(block);
      setState(() {});
      return;
    }
    final index = _blocks.indexOf(block);
    if (index < 0) {
      return;
    }

    // The controller already holds the post-edit text by the time
    // onChanged fires, so the "before" snapshot must substitute this
    // block's last checkpoint rather than reading its current text.
    _pushUndoSnapshot(overrideBlock: block, overrideText: block.checkpointText);
    _typingBurstTimer?.cancel();
    _typingBurstTimer = null;
    _typingBurstBlock = null;

    final lines = text.split('\n');
    if (lines.length == 2) {
      // A single newline is Enter on a soft keyboard.
      final before = lines[0];
      final after = lines[1];
      _suppressChangeTracking = true;
      block.controller.value = TextEditingValue(
        text: before,
        selection: TextSelection.collapsed(offset: before.length),
      );
      _suppressChangeTracking = false;
      block.checkpointText = before;
      final newBlock = _createBlock(
        after.isEmpty ? _nextTypeFor(block.type) : block.type,
        after,
      );
      _blocks.insert(index + 1, newBlock);
      _focusedIndex = index + 1;
      _refreshContinueds(except: newBlock);
      _markDirty();
      setState(() {});
      _focusBlock(newBlock, 0);
      return;
    }

    // Multi-line paste: first line stays in this block, the rest become new
    // blocks with detected element types.
    _suppressChangeTracking = true;
    block.controller.value = TextEditingValue(
      text: lines.first,
      selection: TextSelection.collapsed(offset: lines.first.length),
    );
    _suppressChangeTracking = false;
    block.checkpointText = lines.first;
    var previousType = block.type;
    var insertAt = index + 1;
    _ElementBlock? lastInserted;
    for (final rawLine in lines.skip(1)) {
      final line = rawLine.trim();
      if (line.isEmpty) {
        continue;
      }
      final type = _detectType(line, previousType);
      final newBlock = _createBlock(
        type,
        type.isUpperCase ? line.toUpperCase() : line,
      );
      _blocks.insert(insertAt++, newBlock);
      previousType = type;
      lastInserted = newBlock;
    }
    if (lastInserted != null) {
      _focusedIndex = _blocks.indexOf(lastInserted);
      _focusBlock(lastInserted, lastInserted.controller.text.length);
    }
    _refreshContinueds(except: lastInserted ?? block);
    _markDirty();
    setState(() {});
  }

  static final _sceneHeadingPattern =
      RegExp(r'^(INT|EXT|EST|I/E|INT/EXT)[\s./]', caseSensitive: false);
  static final _transitionPattern = RegExp(
    r'^(FADE (IN|OUT|TO)|CUT TO|DISSOLVE TO|SMASH CUT|MATCH CUT|WIPE TO|THE END)\b',
    caseSensitive: false,
  );
  static final _characterCuePattern =
      RegExp(r"^[A-Z0-9 .'&-]+(\s*\([^)]*\))?$");

  /// Same conventions the tags feature's ScreenplayParser uses to mine
  /// imported PDFs, applied per pasted line.
  static ScreenplayElementType _detectType(
      String line, ScreenplayElementType previousType) {
    if (_sceneHeadingPattern.hasMatch(line)) {
      return ScreenplayElementType.sceneHeading;
    }
    if (line.toUpperCase() == line) {
      if (line.endsWith('TO:') || _transitionPattern.hasMatch(line)) {
        return ScreenplayElementType.transition;
      }
      if (line.length <= 35 &&
          _characterCuePattern.hasMatch(line) &&
          RegExp('[A-Z]').hasMatch(line)) {
        return ScreenplayElementType.character;
      }
    }
    if (line.startsWith('(')) {
      return ScreenplayElementType.parenthetical;
    }
    if (previousType == ScreenplayElementType.character ||
        previousType == ScreenplayElementType.parenthetical) {
      return ScreenplayElementType.dialogue;
    }
    return ScreenplayElementType.action;
  }

  // --- document actions ----------------------------------------------------

  void _onTitleChanged(String value) {
    _titleDebounce?.cancel();
    _titleDebounce = Timer(const Duration(milliseconds: 700), () {
      final title = value.trim();
      _repository.renameDocument(
        widget.document,
        title.isEmpty ? 'Untitled Screenplay' : title,
      );
    });
  }

  void _onTitlePageChanged() {
    _titlePageDebounce?.cancel();
    _titlePageDebounce = Timer(const Duration(milliseconds: 700), () {
      final year = int.tryParse(_copyrightController.text.trim());
      _repository.updateTitlePage(
        widget.document,
        author: _authorController.text.trim(),
        copyrightYear: year ?? widget.document.copyrightYear,
      );
    });
  }

  Future<void> _exportPdf() async {
    await _saveNow();
    if (!mounted) {
      return;
    }
    final trimmed = _titleController.text.trim();
    final title = trimmed.isEmpty ? widget.document.title : trimmed;
    final elements = _snapshot();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PdfPreviewScreen(
          title: title,
          filename: PdfExportService.safeFilename(title, 'screenplay'),
          buildPdf: (format) => ScreenplayPdfExporter.build(
            title: title,
            elements: elements,
            author: _authorController.text.trim(),
            copyrightYear: int.tryParse(_copyrightController.text.trim()),
          ),
        ),
      ),
    );
  }

  Future<void> _deleteScreenplay() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Screenplay?'),
        content: const Text(
            'This permanently deletes the written screenplay from this project. '
            'It cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }
    _deleted = true;
    _dirty = false;
    _saveDebounce?.cancel();
    _titleDebounce?.cancel();
    await _repository.deleteDocument(widget.document.projectId);
    if (mounted) {
      showInfoSnackBar(context, 'Screenplay deleted');
    }
  }

  // --- build ---------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final focusMode = ref.watch(focusModeProvider);
    final screenplayThemeMode = ref.watch(screenplayThemeModeProvider);
    final effectiveTheme = switch (screenplayThemeMode) {
      ThemeMode.light => AppTheme.lightTheme,
      ThemeMode.dark => AppTheme.darkTheme,
      ThemeMode.system => theme,
    };
    if (_screenplayThemeData != effectiveTheme) {
      _screenplayThemeData = effectiveTheme;
      // The autocomplete popup lives in the app's root Overlay, outside
      // this widget's subtree, so a Theme change here doesn't reach it on
      // its own -- nudge it to repick up `_screenplayThemeData`.
      WidgetsBinding.instance.addPostFrameCallback(
          (_) => _suggestionsOverlayEntry?.markNeedsBuild());
    }

    // Spelling inputs. The dictionary is only read while the feature is on,
    // so leaving it off never pays for loading the asset.
    final projectId = widget.document.projectId;
    final spellCheckOn = ref.watch(spellCheckEnabledProvider);
    _dictionary = spellCheckOn
        ? ref.watch(spellDictionaryProvider).valueOrNull
        : null;
    _personalWords = ref.watch(personalDictionaryProvider);
    _projectNames = {
      for (final value in [
        ...ref.watch(castTagValuesProvider(projectId)),
        ...ref.watch(locationTagValuesProvider(projectId)),
      ])
        for (final match in _spellWordPattern.allMatches(value.name))
          match[0]!.toLowerCase(),
    };
    _updateSpellChecker();

    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        title: TextField(
          controller: _titleController,
          style: theme.textTheme.titleLarge
              ?.copyWith(fontSize: 18, fontWeight: FontWeight.normal),
          decoration: const InputDecoration(
            isDense: true,
            filled: false,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            hintText: 'Screenplay title',
          ),
          onChanged: _onTitleChanged,
        ),
        actions: [
          IconButton(
            icon: Icon(focusMode ? Icons.fullscreen_exit : Icons.fullscreen),
            tooltip: focusMode
                ? 'Exit Focus Mode (Esc)'
                : 'Focus Mode — hide sidebar for distraction-free writing',
            onPressed: () =>
                ref.read(focusModeProvider.notifier).state = !focusMode,
          ),
          PopupMenuButton<ThemeMode>(
            tooltip: 'Screenplay page theme',
            icon: Icon(switch (screenplayThemeMode) {
              ThemeMode.light => Icons.light_mode,
              ThemeMode.dark => Icons.dark_mode,
              ThemeMode.system => Icons.brightness_auto,
            }),
            onSelected: (mode) => ref
                .read(screenplayThemeModeProvider.notifier)
                .setThemeMode(mode),
            itemBuilder: (context) => [
              CheckedPopupMenuItem(
                value: ThemeMode.system,
                checked: screenplayThemeMode == ThemeMode.system,
                child: const Text('Match app theme'),
              ),
              CheckedPopupMenuItem(
                value: ThemeMode.light,
                checked: screenplayThemeMode == ThemeMode.light,
                child: const Text('Light page'),
              ),
              CheckedPopupMenuItem(
                value: ThemeMode.dark,
                checked: screenplayThemeMode == ThemeMode.dark,
                child: const Text('Dark page'),
              ),
            ],
          ),
          IconButton(
            icon: const Icon(Icons.picture_as_pdf),
            tooltip: 'Share PDF',
            onPressed: _loading ? null : _exportPdf,
          ),
          if (widget.onSwitchToPdf != null)
            IconButton(
              icon: const Icon(Icons.menu_book_outlined),
              tooltip: 'View imported PDF',
              onPressed: widget.onSwitchToPdf,
            ),
          PopupMenuButton<String>(
            onSelected: (value) {
              switch (value) {
                case 'import':
                  widget.onImportPdf?.call();
                  break;
                case 'delete':
                  _deleteScreenplay();
                  break;
              }
            },
            itemBuilder: (context) => [
              if (widget.onImportPdf != null)
                const PopupMenuItem(
                  value: 'import',
                  child: Text('Import script PDF…'),
                ),
              const PopupMenuItem(
                value: 'delete',
                child: Text(
                  'Delete screenplay…',
                  style: TextStyle(color: Colors.red),
                ),
              ),
            ],
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Theme(
              data: effectiveTheme,
              child: Builder(
                builder: (context) => Column(
                  children: [
                    _buildToolbar(context),
                    Expanded(
                      child: Row(
                        children: [
                          if (_showNavigator) _buildSceneNavigator(context),
                          Expanded(child: _buildPage(context)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildToolbar(BuildContext context) {
    final notion = context.notion;
    final desktop = isDesktop(context);
    final focusedType = _blocks.isEmpty
        ? null
        : _blocks[_focusedIndex.clamp(0, _blocks.length - 1)].type;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: notion.border)),
      ),
      child: Row(
        children: [
          Tooltip(
            message: _showNavigator ? 'Hide scenes' : 'Show scenes',
            child: IconButton(
              icon: const Icon(Icons.list_alt_outlined, size: 18),
              isSelected: _showNavigator,
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              onPressed: () =>
                  setState(() => _showNavigator = !_showNavigator),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var i = 0; i < ScreenplayElementType.values.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Tooltip(
                        message: 'Ctrl+${i + 1}',
                        child: ChoiceChip(
                          label: Text(
                            ScreenplayElementType.values[i].label,
                            style: const TextStyle(fontSize: 12),
                          ),
                          visualDensity: VisualDensity.compact,
                          selected:
                              ScreenplayElementType.values[i] == focusedType,
                          onSelected: (_) => _setBlockType(
                              _focusedIndex, ScreenplayElementType.values[i]),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          // The zoom control, stats and save text together are wider than a
          // phone, which starved the Expanded chip scroller above down to
          // zero and still overflowed. Below the desktop breakpoint they
          // move into the overflow menu and only undo/redo stay on the bar.
          if (desktop) ...[
            const SizedBox(width: 10),
            _buildZoomControl(notion),
            const SizedBox(width: 10),
            _buildStats(notion),
            const SizedBox(width: 10),
            _buildSaveIndicator(notion),
          ] else
            const SizedBox(width: 6),
          _buildSpellCheckButton(notion),
          IconButton(
            icon: const Icon(Icons.undo, size: 18),
            tooltip: 'Undo (Ctrl+Z)',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            onPressed: _canUndo ? _undo : null,
          ),
          IconButton(
            icon: const Icon(Icons.redo, size: 18),
            tooltip: 'Redo (Ctrl+Y)',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            onPressed: _canRedo ? _redo : null,
          ),
          const SizedBox(width: 4),
          if (desktop)
            Tooltip(
              message: _kShortcutHelp,
              child:
                  Icon(Icons.keyboard_outlined, size: 18, color: notion.faint),
            )
          else
            _buildToolbarOverflowMenu(notion),
        ],
      ),
    );
  }

  /// Spell check on/off, with the running count of misspellings badged on
  /// the icon -- the count is the only place the whole script's spelling
  /// state is visible, since underlines only show on rows you can see.
  Widget _buildSpellCheckButton(NotionColors notion) {
    final enabled = ref.watch(spellCheckEnabledProvider);
    final loading = enabled && _dictionary == null;
    final count = enabled ? _spellIssueCount : 0;

    final String tooltip;
    if (!enabled) {
      tooltip = 'Spell check off';
    } else if (loading) {
      tooltip = 'Loading dictionary…';
    } else if (count == 0) {
      tooltip = 'Spell check on — no misspellings';
    } else {
      tooltip = 'Spell check on — $count '
          '${count == 1 ? 'misspelling' : 'misspellings'}';
    }

    return IconButton(
      tooltip: tooltip,
      isSelected: enabled,
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      onPressed: () => ref.read(spellCheckEnabledProvider.notifier).toggle(),
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          Icon(
            enabled ? Icons.spellcheck : Icons.spellcheck_outlined,
            size: 18,
            color: enabled ? null : notion.faint,
          ),
          if (count > 0)
            Positioned(
              right: -6,
              top: -6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                decoration: BoxDecoration(
                  color: _kMisspellingColor,
                  borderRadius: BorderRadius.circular(7),
                ),
                constraints: const BoxConstraints(minWidth: 13),
                child: Text(
                  count > 99 ? '99+' : '$count',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 9,
                    height: 1.2,
                    color: Colors.white,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Everything the phone toolbar can't afford to show inline: zoom, the
  /// page/scene readout, save state, and the shortcut list (which is a
  /// hover tooltip on desktop and so unreachable by touch).
  Widget _buildToolbarOverflowMenu(NotionColors notion) {
    final projectId = widget.document.projectId;
    final zoom = ref.watch(scriptZoomProvider(projectId));
    final notifier = ref.read(scriptZoomProvider(projectId).notifier);
    final sceneCount = _sceneCount();

    final String saveLabel;
    final IconData saveIcon;
    switch (_saveStatus) {
      case _SaveStatus.saving:
        saveLabel = 'Saving…';
        saveIcon = Icons.cloud_sync_outlined;
        break;
      case _SaveStatus.pending:
        saveLabel = 'Unsaved';
        saveIcon = Icons.cloud_off_outlined;
        break;
      case _SaveStatus.saved:
        saveLabel = 'Saved';
        saveIcon = Icons.cloud_done_outlined;
        break;
    }

    PopupMenuItem<_ToolbarAction> item(
      _ToolbarAction value,
      IconData icon,
      String title, {
      bool enabled = true,
    }) {
      return PopupMenuItem(
        value: value,
        enabled: enabled,
        child: ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: Icon(icon, size: 18),
          title: Text(title),
        ),
      );
    }

    return PopupMenuButton<_ToolbarAction>(
      tooltip: 'More',
      icon: Icon(Icons.more_vert, size: 18, color: notion.muted),
      padding: EdgeInsets.zero,
      iconSize: 18,
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      onSelected: (action) {
        switch (action) {
          case _ToolbarAction.zoomIn:
            notifier.increase();
            break;
          case _ToolbarAction.zoomOut:
            notifier.decrease();
            break;
          case _ToolbarAction.zoomReset:
            notifier.reset();
            break;
          case _ToolbarAction.goToPage:
            _promptGoToPage();
            break;
          case _ToolbarAction.shortcuts:
            _showShortcutHelp();
            break;
          case _ToolbarAction.saveStatus:
            break;
        }
      },
      itemBuilder: (context) => [
        item(_ToolbarAction.zoomIn, Icons.add, 'Zoom in',
            enabled: zoom < kMaxScriptZoom),
        item(_ToolbarAction.zoomOut, Icons.remove, 'Zoom out',
            enabled: zoom > kMinScriptZoom),
        item(_ToolbarAction.zoomReset, Icons.restart_alt,
            'Reset zoom (${(zoom * 100).round()}%)'),
        const PopupMenuDivider(),
        item(
          _ToolbarAction.goToPage,
          Icons.menu_book_outlined,
          '$sceneCount ${sceneCount == 1 ? 'scene' : 'scenes'} · '
              '~${_pageCount()} pg',
          enabled: _blocks.isNotEmpty,
        ),
        // Status, not an action -- selecting it is a no-op.
        item(_ToolbarAction.saveStatus, saveIcon, saveLabel),
        const PopupMenuDivider(),
        item(_ToolbarAction.shortcuts, Icons.keyboard_outlined, 'Shortcuts'),
      ],
    );
  }

  void _showShortcutHelp() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Shortcuts'),
        content: const SingleChildScrollView(child: Text(_kShortcutHelp)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  // --- go to page ----------------------------------------------------------

  /// Scrolls block [index] to the top of the viewport.
  ///
  /// Item 0 of the list is the title page, so block N is item N+1.
  Future<void> _scrollToBlockIndex(int index) async {
    if (_blocks.isEmpty || !_itemScroller.isAttached) {
      return;
    }
    index = index.clamp(0, _blocks.length - 1);
    _itemScroller.jumpTo(index: index + 1);
    await WidgetsBinding.instance.endOfFrame;
  }

  /// Jumps to page [page] (1-based) and puts the caret in the first block
  /// on it, so typing continues from there.
  Future<void> _goToPage(int page) async {
    final starts = _pageStartBlocks();
    final index = starts[(page - 1).clamp(0, starts.length - 1)];
    await _scrollToBlockIndex(index);
    if (!mounted) {
      return;
    }
    final block = _blocks[index.clamp(0, _blocks.length - 1)];
    _focusBlock(block, 0);
  }

  /// Jumps to scene [scene] (1-based over scene-heading blocks).
  Future<void> _goToScene(int scene) async {
    var seen = 0;
    for (var i = 0; i < _blocks.length; i++) {
      if (_blocks[i].type == ScreenplayElementType.sceneHeading &&
          _blocks[i].controller.text.trim().isNotEmpty) {
        seen++;
        if (seen == scene) {
          await _scrollToBlockIndex(i);
          if (mounted) {
            _focusBlock(_blocks[i], 0);
          }
          return;
        }
      }
    }
  }

  /// Publishes the status bar's "Page N of M · Scene S" for whichever
  /// block sits at the top of the viewport.
  ///
  /// The list reports its visible items directly, so this is a lookup into
  /// the cached [_DocumentModel] plus a binary search -- no walk over the
  /// script, and no cache-extent guesswork about which row is on top.
  void _schedulePositionPublish() {
    if (_positionPublishScheduled || !mounted) {
      return;
    }
    _positionPublishScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _positionPublishScheduled = false;
      _publishPosition();
    });
  }

  void _publishPosition() {
    if (!mounted || _blocks.isEmpty) {
      return;
    }
    final positions = _itemPositions.itemPositions.value;
    if (positions.isEmpty) {
      return;
    }
    final model = _model;
    if (model.totalLines <= 0) {
      return;
    }

    // The first item whose trailing edge is still below the top of the
    // viewport is the one the reader is looking at.
    var topItem = positions.first;
    for (final position in positions) {
      if (position.itemTrailingEdge > 0 &&
          position.itemLeadingEdge < topItem.itemLeadingEdge) {
        topItem = position;
      }
    }
    for (final position in positions) {
      if (position.itemTrailingEdge > 0 &&
          position.itemLeadingEdge <= 0 &&
          position.itemLeadingEdge > topItem.itemLeadingEdge) {
        topItem = position;
      }
    }
    final blockIndex = (topItem.index - 1).clamp(0, _blocks.length - 1);

    final linesAtTop = model.cumulative[blockIndex];
    final scene = model.sceneAtLine(linesAtTop);
    final page = (linesAtTop ~/ _linesPerPage + 1).clamp(1, model.totalPages);
    final next = ScreenplayPosition(
      page: page,
      totalPages: model.totalPages,
      scene: scene,
    );
    if (_positionController.state != next) {
      _positionController.state = next;
    }
    // Only repaint the navigator when the highlighted scene actually
    // changes -- not on every scroll notification.
    if (_showNavigator && scene != _currentScene) {
      setState(() => _currentScene = scene);
    } else {
      _currentScene = scene;
    }
  }

  /// Every scene in the script with the block it starts at and the page it
  /// falls on, in order. Drives the scene navigator panel.
  List<({int block, int number, String heading, int page})> _sceneIndex() =>
      _model.scenes;

  Widget _buildSceneNavigator(BuildContext context) {
    final theme = Theme.of(context);
    final notion = context.notion;
    final filter = _sceneFilterController.text.trim().toLowerCase();
    final all = _sceneIndex();
    final scenes = filter.isEmpty
        ? all
        : all
            .where((s) =>
                s.heading.toLowerCase().contains(filter) ||
                '${s.number}'.startsWith(filter))
            .toList();

    return Container(
      width: 236,
      decoration: BoxDecoration(
        color: notion.sidebar,
        border: Border(right: BorderSide(color: notion.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            child: TextField(
              controller: _sceneFilterController,
              style: const TextStyle(fontSize: 12),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Filter scenes',
                hintStyle: TextStyle(fontSize: 12, color: notion.faint),
                prefixIcon: Icon(Icons.search, size: 14, color: notion.faint),
                prefixIconConstraints:
                    const BoxConstraints(minWidth: 28, minHeight: 28),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                border: const OutlineInputBorder(),
              ),
            ),
          ),
          Divider(height: 1, color: notion.border),
          Expanded(
            child: scenes.isEmpty
                ? Center(
                    child: Text(
                      all.isEmpty ? 'No scenes yet' : 'No matches',
                      style: TextStyle(fontSize: 12, color: notion.faint),
                    ),
                  )
                : ListView.builder(
                    itemCount: scenes.length,
                    itemBuilder: (context, i) {
                      final scene = scenes[i];
                      final active = scene.number == _currentScene;
                      return InkWell(
                        onTap: () => _goToSceneBlock(scene.block),
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                          decoration: BoxDecoration(
                            color: active ? notion.hover : null,
                            border: Border(
                              left: BorderSide(
                                width: 2,
                                color: active
                                    ? theme.colorScheme.primary
                                    : Colors.transparent,
                              ),
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: 26,
                                child: Text(
                                  '${scene.number}',
                                  style: TextStyle(
                                    fontFamily: 'CourierPrime',
                                    fontSize: 10,
                                    color: notion.faint,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      scene.heading,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily: 'CourierPrime',
                                        fontSize: 11,
                                        height: 1.35,
                                        color: active
                                            ? theme.colorScheme.onSurface
                                            : notion.muted,
                                      ),
                                    ),
                                    if (active)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 2),
                                        child: Text(
                                          'page ${scene.page}',
                                          style: TextStyle(
                                            fontSize: 10,
                                            color: theme.colorScheme.primary,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  /// Jumps to a scene by its starting block and puts the caret in it.
  Future<void> _goToSceneBlock(int blockIndex) async {
    await _scrollToBlockIndex(blockIndex);
    if (mounted) {
      _focusBlock(_blocks[blockIndex.clamp(0, _blocks.length - 1)], 0);
    }
  }

  /// Block index of the [scene]th scene heading (1-based), or 0.
  int _blockIndexForScene(int scene) {
    var seen = 0;
    for (var i = 0; i < _blocks.length; i++) {
      if (_blocks[i].type == ScreenplayElementType.sceneHeading &&
          _blocks[i].controller.text.trim().isNotEmpty) {
        seen++;
        if (seen == scene) {
          return i;
        }
      }
    }
    return 0;
  }

  /// The scene heading a jump would land in, e.g. "228.  INT. STUDIO - DAY",
  /// so the dialog can show the destination before committing to it.
  String _destinationLabel(int blockIndex) {
    var scene = 0;
    var lastHeading = '';
    var lastNumber = 0;
    for (var i = 0; i < _blocks.length && i <= blockIndex; i++) {
      if (_blocks[i].type == ScreenplayElementType.sceneHeading &&
          _blocks[i].controller.text.trim().isNotEmpty) {
        scene++;
        lastHeading = _blocks[i].controller.text.trim().toUpperCase();
        lastNumber = scene;
      }
    }
    if (lastHeading.isEmpty) {
      return 'Top of script';
    }
    return '$lastNumber.  $lastHeading';
  }

  /// Prompt for a page number (or `s<n>` for a scene) and jump there.
  Future<void> _promptGoToPage() async {
    if (_blocks.isEmpty) {
      return;
    }
    final starts = _pageStartBlocks();
    final result = await showDialog<(bool, int)>(
      context: context,
      builder: (dialogContext) => Theme(
        data: _screenplayThemeData ?? Theme.of(dialogContext),
        child: _GoToPageDialog(
          totalPages: _pageCount(),
          totalScenes: _sceneCount(),
          describe: (isScene, number) {
            if (isScene) {
              return _destinationLabel(_blockIndexForScene(number));
            }
            return _destinationLabel(
                starts[(number - 1).clamp(0, starts.length - 1)]);
          },
        ),
      ),
    );
    if (result == null || !mounted) {
      return;
    }
    if (result.$1) {
      await _goToScene(result.$2);
    } else {
      await _goToPage(result.$2);
    }
  }

  static const _linesPerPage = 55;

  /// Lazily rebuilt page/scene model. Nulled by [_invalidateModel] on any
  /// edit; every reader goes through here so a scroll costs a lookup
  /// rather than a pass over the script.
  _DocumentModel? _documentModel;

  _DocumentModel get _model => _documentModel ??= _buildDocumentModel();

  void _invalidateModel() => _documentModel = null;

  _DocumentModel _buildDocumentModel() {
    final cumulative = List<int>.filled(_blocks.length + 1, 0);
    final pageStarts = <int>[0];
    final scenes = <({int block, int number, String heading, int page})>[];
    final sceneStartLines = <int>[];
    final headingNumbers = <int, int>{};

    var lines = 0;
    for (var i = 0; i < _blocks.length; i++) {
      final block = _blocks[i];
      if (block.type == ScreenplayElementType.sceneHeading) {
        headingNumbers[i] = headingNumbers.length + 1;
      }
      if (block.startsScene) {
        scenes.add((
          block: i,
          number: scenes.length + 1,
          heading: block.controller.text.trim().toUpperCase(),
          page: lines ~/ _linesPerPage + 1,
        ));
        sceneStartLines.add(lines);
      }
      lines += block.lineCount;
      cumulative[i + 1] = lines;
      final filled = lines ~/ _linesPerPage;
      while (pageStarts.length <= filled && i + 1 < _blocks.length) {
        pageStarts.add(i + 1);
      }
    }

    return _DocumentModel(
      cumulative: cumulative,
      pageStarts: pageStarts,
      scenes: scenes,
      sceneStartLines: sceneStartLines,
      headingNumbers: headingNumbers,
      totalPages: max(1, (lines / _linesPerPage).ceil()),
    );
  }

  /// Total pages under the editor's page model.
  ///
  /// This model runs a few percent short of what [ScreenplayPdfExporter]
  /// actually produces (it assumes 55 lines per page and a flat one-line
  /// gap after every block, where the exporter's line height and
  /// per-element spacing differ), so both this badge and "go to page"
  /// drift progressively against the exported PDF on a long script.
  int _pageCount() => _model.totalPages;

  /// First block index of each page: `_pageStartBlocks()[n]` starts page
  /// `n + 1`.
  List<int> _pageStartBlocks() => _model.pageStarts;

  int _sceneCount() => _model.scenes.length;

  /// Zoom out / percentage / zoom in, with the percentage doubling as the
  /// reset button. Sits next to the page readout so the two numbers that
  /// describe the view are together.
  Widget _buildZoomControl(NotionColors notion) {
    final projectId = widget.document.projectId;
    final zoom = ref.watch(scriptZoomProvider(projectId));
    final notifier = ref.read(scriptZoomProvider(projectId).notifier);

    Widget button(IconData icon, String tooltip, VoidCallback? onPressed) {
      return IconButton(
        icon: Icon(icon, size: 15),
        tooltip: tooltip,
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
        onPressed: onPressed,
      );
    }

    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: notion.border),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          button(Icons.remove, 'Zoom out (Ctrl+-)',
              zoom > kMinScriptZoom ? notifier.decrease : null),
          Tooltip(
            message: 'Reset zoom (Ctrl+0)',
            child: InkWell(
              onTap: notifier.reset,
              borderRadius: BorderRadius.circular(4),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                child: SizedBox(
                  width: 34,
                  child: Text(
                    '${(zoom * 100).round()}%',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: notion.muted),
                  ),
                ),
              ),
            ),
          ),
          button(Icons.add, 'Zoom in (Ctrl++)',
              zoom < kMaxScriptZoom ? notifier.increase : null),
        ],
      ),
    );
  }

  Widget _buildStats(NotionColors notion) {
    final sceneCount = _sceneCount();
    final pages = _pageCount();
    return Tooltip(
      message: 'Go to page (Ctrl+G)',
      child: InkWell(
        onTap: _blocks.isEmpty ? null : _promptGoToPage,
        borderRadius: BorderRadius.circular(4),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Text(
            '$sceneCount ${sceneCount == 1 ? 'scene' : 'scenes'} · ~$pages pg',
            style: TextStyle(fontSize: 12, color: notion.muted),
          ),
        ),
      ),
    );
  }

  Widget _buildSaveIndicator(NotionColors notion) {
    final Widget child;
    switch (_saveStatus) {
      case _SaveStatus.saving:
        child = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 11,
              height: 11,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 6),
            Text('Saving…',
                style: TextStyle(fontSize: 12, color: notion.muted)),
          ],
        );
        break;
      case _SaveStatus.pending:
        child = Text('Unsaved',
            style: TextStyle(fontSize: 12, color: notion.muted));
        break;
      case _SaveStatus.saved:
        child = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check, size: 14, color: notion.faint),
            const SizedBox(width: 3),
            Text('Saved', style: TextStyle(fontSize: 12, color: notion.faint)),
          ],
        );
        break;
    }
    return Padding(padding: const EdgeInsets.only(right: 10), child: child);
  }

  Widget _buildPage(BuildContext context) {
    final theme = Theme.of(context);
    final notion = context.notion;
    final pageColor = theme.cardTheme.color ?? theme.colorScheme.surface;

    final sceneNumbers = _model.headingNumbers;
    final zoom = ref.watch(scriptZoomProvider(widget.document.projectId));

    final page = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _kPageWidth),
        child: Container(
          decoration: BoxDecoration(
            color: pageColor,
            border: Border.symmetric(
              vertical: BorderSide(color: notion.border),
            ),
          ),
          child: ScrollablePositionedList.builder(
            itemScrollController: _itemScroller,
            itemPositionsListener: _itemPositions,
            padding: const EdgeInsets.fromLTRB(28, 36, 44, 0),
            // Ctrl held turns the wheel into a zoom, so the list must not
            // also scroll under it -- the pointer-signal resolver hands a
            // wheel event to the innermost scrollable (this one) before an
            // ancestor Listener ever sees it, and there is no way to take it
            // back afterwards.
            physics: _ctrlDown ? const NeverScrollableScrollPhysics() : null,
            itemCount: _blocks.length + 2,
            itemBuilder: (context, index) {
              if (index == 0) {
                return _buildTitlePage(context);
              }
              final blockIndex = index - 1;
              if (blockIndex == _blocks.length) {
                // Clicking the blank page area below the text puts the
                // caret at the end of the script.
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    final last = _blocks.last;
                    _focusBlock(last, last.controller.text.length);
                  },
                  child: const SizedBox(height: 260),
                );
              }
              return _buildBlockRow(
                  context, blockIndex, sceneNumbers[blockIndex]);
            },
          ),
        ),
      ),
    );

    return Container(
      color: notion.sidebar,
      child: Listener(
        onPointerSignal: _onPagePointerSignal,
        onPointerPanZoomStart: (_) => _pinchStartZoom = zoom,
        onPointerPanZoomUpdate: _onPagePinch,
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (zoom == 1.0) return page;
            // Zoom by scaling the whole page, not by resizing the type:
            // every indent, margin and column position scales with it, so
            // line breaks and pagination are identical at any level. Growing
            // the font instead would rewrap the text and move page breaks --
            // in a format measured in pages, that changes the script.
            //
            // The inner box is laid out at viewport/zoom and then scaled by
            // zoom, so it paints at exactly the viewport size. Scaling the
            // scrollable directly would leave its viewport the original size
            // and paint it past the edges.
            // The page must never lay out narrower than its natural width,
            // or the script rewraps and its fixed indents overflow -- which
            // is the reflow this whole approach exists to avoid. Zooming in
            // therefore keeps the layout width and grows the painted one,
            // exactly like zooming a fixed-width page in a browser.
            final logicalWidth =
                max(_kPageWidth, constraints.maxWidth / zoom);
            final paintedWidth = logicalWidth * zoom;

            final scaled = SizedBox(
              width: paintedWidth,
              height: constraints.maxHeight,
              child: ClipRect(
                // OverflowBox is what keeps this honest. A Transform sizes
                // itself to its child, so scaling a smaller box would shrink
                // the laid-out area with it and leave the rest of the pane
                // empty -- visible as bands above and below the page.
                // OverflowBox holds the full height while letting the child
                // take its own size, which the Transform scales back up.
                child: OverflowBox(
                  alignment: Alignment.topLeft,
                  minWidth: 0,
                  maxWidth: double.infinity,
                  minHeight: 0,
                  maxHeight: double.infinity,
                  child: SizedBox(
                    width: logicalWidth,
                    height: constraints.maxHeight / zoom,
                    child: Transform.scale(
                      scale: zoom,
                      alignment: Alignment.topLeft,
                      child: page,
                    ),
                  ),
                ),
              ),
            );

            // Zoomed in past the pane, the page is panned rather than
            // squeezed.
            if (paintedWidth <= constraints.maxWidth + 0.5) return scaled;
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: scaled,
            );
          },
        ),
      ),
    );
  }

  /// Ctrl+wheel zooms, like a browser. A bare wheel scrolls as usual.
  void _onPagePointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || !_ctrlDown) return;
    final notifier =
        ref.read(scriptZoomProvider(widget.document.projectId).notifier);
    if (event.scrollDelta.dy < 0) {
      notifier.increase();
    } else if (event.scrollDelta.dy > 0) {
      notifier.decrease();
    }
  }

  /// Trackpad pinch. A two-finger *swipe* also arrives as a pan/zoom update,
  /// with scale pinned at 1.0 -- reacting to those would hijack scrolling,
  /// so only a real scale change counts.
  void _onPagePinch(PointerPanZoomUpdateEvent event) {
    if ((event.scale - 1.0).abs() < 0.01) return;
    ref
        .read(scriptZoomProvider(widget.document.projectId).notifier)
        .setZoom(_pinchStartZoom * event.scale);
  }

  /// The industry-standard title page (title, "Written by", author, and
  /// copyright), shown as the first page above the script itself and fed
  /// straight into [ScreenplayPdfExporter.build] on export.
  Widget _buildTitlePage(BuildContext context) {
    final theme = Theme.of(context);
    final notion = context.notion;
    const courier = 'CourierPrime';
    final textColor = theme.colorScheme.onSurface;

    return Padding(
      padding: const EdgeInsets.only(bottom: 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'TITLE PAGE',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              letterSpacing: 2,
              fontWeight: FontWeight.w600,
              color: notion.faint,
            ),
          ),
          const SizedBox(height: 130),
          TextField(
            controller: _titleController,
            textAlign: TextAlign.center,
            onChanged: _onTitleChanged,
            style: TextStyle(
              fontFamily: courier,
              fontSize: 16,
              fontWeight: FontWeight.bold,
              decoration: TextDecoration.underline,
              color: textColor,
            ),
            decoration: const InputDecoration(
              isDense: true,
              border: InputBorder.none,
              hintText: 'TITLE',
            ),
          ),
          const SizedBox(height: 36),
          Text(
            'Written by',
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: courier, fontSize: 15, color: textColor),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _authorController,
            textAlign: TextAlign.center,
            onChanged: (_) => _onTitlePageChanged(),
            style: TextStyle(fontFamily: courier, fontSize: 15, color: textColor),
            decoration: const InputDecoration(
              isDense: true,
              border: InputBorder.none,
              hintText: "Author's Name",
            ),
          ),
          const SizedBox(height: 180),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Copyright (c) ',
                style: TextStyle(fontFamily: courier, fontSize: 13, color: notion.muted),
              ),
              SizedBox(
                width: 60,
                child: TextField(
                  controller: _copyrightController,
                  onChanged: (_) => _onTitlePageChanged(),
                  keyboardType: TextInputType.number,
                  style: TextStyle(fontFamily: courier, fontSize: 13, color: notion.muted),
                  decoration: const InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Divider(color: notion.border, height: 1),
        ],
      ),
    );
  }

  /// Left/right indents as fractions of the text column, approximating the
  /// standard screenplay layout on 8.5x11 paper (content spans 1.5"-7.5").
  static (double, double) _indentsFor(ScreenplayElementType type) {
    switch (type) {
      case ScreenplayElementType.sceneHeading:
      case ScreenplayElementType.action:
      case ScreenplayElementType.transition:
        return (0, 0);
      case ScreenplayElementType.character:
        return (0.37, 0.08);
      case ScreenplayElementType.parenthetical:
        return (0.27, 0.25);
      case ScreenplayElementType.dialogue:
        return (0.17, 0.22);
    }
  }

  String _hintFor(ScreenplayElementType type) {
    switch (type) {
      case ScreenplayElementType.sceneHeading:
        return 'INT. LOCATION - DAY';
      case ScreenplayElementType.action:
        return 'Describe what we see…';
      case ScreenplayElementType.character:
        return 'CHARACTER NAME';
      case ScreenplayElementType.parenthetical:
        return '(beat)';
      case ScreenplayElementType.dialogue:
        return 'Dialogue…';
      case ScreenplayElementType.transition:
        return 'CUT TO:';
    }
  }

  TextStyle _textStyleFor(ScreenplayElementType type, ThemeData theme) {
    return TextStyle(
      fontFamily: 'CourierPrime',
      fontSize: 15,
      height: 1.4,
      fontWeight: type == ScreenplayElementType.sceneHeading
          ? FontWeight.normal
          : FontWeight.w400,
      color: theme.colorScheme.onSurface,
    );
  }

  /// Vertical padding a block's text field reserves; the static row must
  /// use the same so a row doesn't shift when it gains focus.
  static const _blockTextPadding = EdgeInsets.symmetric(vertical: 5);

  /// A non-editing block: the same glyphs in the same place as the text
  /// field would draw them, but without an EditableText behind it.
  /// Clicking places the caret where the click landed and hands the row
  /// over to the real field.
  Widget _buildStaticBlock(
    BuildContext context, {
    required int index,
    required _ElementBlock block,
    required double contentWidth,
  }) {
    final theme = Theme.of(context);
    final notion = context.notion;
    final text = block.controller.text;
    final style = _textStyleFor(block.type, theme);
    final align = block.type == ScreenplayElementType.transition
        ? TextAlign.right
        : TextAlign.left;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (details) => _beginEditing(
        index,
        localPosition: details.localPosition,
        contentWidth: contentWidth,
        style: style,
        align: align,
      ),
      child: Padding(
        padding: _blockTextPadding,
        child: text.isEmpty
            ? Text(
                _hintFor(block.type),
                textAlign: align,
                style: TextStyle(
                  fontFamily: 'CourierPrime',
                  fontSize: 15,
                  height: 1.4,
                  color: notion.faint,
                ),
              )
            : _buildStaticText(block, text, style, align),
      ),
    );
  }

  /// Plain [Text] unless this block has misspellings, in which case the same
  /// glyphs are split into spans so the bad words can be underlined.
  Widget _buildStaticText(
    _ElementBlock block,
    String text,
    TextStyle style,
    TextAlign align,
  ) {
    final issues = block.issues(_spellChecker);
    if (issues.isEmpty) {
      return Text(text, textAlign: align, style: style);
    }
    return Text.rich(
      TextSpan(style: style, children: _misspellingSpans(text, issues, style)),
      textAlign: align,
    );
  }

  /// Moves editing to block [index], placing the caret under the click.
  void _beginEditing(
    int index, {
    required Offset localPosition,
    required double contentWidth,
    required TextStyle style,
    required TextAlign align,
  }) {
    if (index < 0 || index >= _blocks.length) {
      return;
    }
    final block = _blocks[index];
    final text = block.controller.text;

    var offset = text.length;
    if (text.isNotEmpty && contentWidth > 0) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textAlign: align,
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: contentWidth);
      final position = painter.getPositionForOffset(
        Offset(localPosition.dx, localPosition.dy - _blockTextPadding.top),
      );
      painter.dispose();
      offset = position.offset.clamp(0, text.length);
    }
    _focusBlock(block, offset);
  }

  Widget _buildBlockRow(BuildContext context, int index, int? sceneNumber) {
    final theme = Theme.of(context);
    final notion = context.notion;
    final block = _blocks[index];
    final type = block.type;
    final focused = block.focusNode.hasFocus;
    // The editable row follows _focusedIndex rather than hasFocus so the
    // field exists in the tree *before* focus is requested.
    final editing = index == _focusedIndex;
    final (leftFraction, rightFraction) = _indentsFor(type);

    final row = Padding(
      padding: EdgeInsets.only(
        top: type == ScreenplayElementType.sceneHeading && index > 0 ? 18 : 0,
        bottom: 2,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: focused ? notion.hover : null,
          borderRadius: BorderRadius.circular(6),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 30,
              child: sceneNumber == null
                  ? null
                  : Padding(
                      padding: const EdgeInsets.only(top: 7),
                      child: Text(
                        '$sceneNumber',
                        style: TextStyle(
                          fontFamily: 'CourierPrime',
                          fontSize: 12,
                          fontWeight: FontWeight.normal,
                          color: notion.faint,
                        ),
                      ),
                    ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  final padding = EdgeInsets.only(
                    left: leftFraction * width,
                    right: rightFraction * width,
                  );
                  // Only the block being edited is a real text field. The
                  // rest render as Text, which is far cheaper to build --
                  // a screenful of EditableTexts is the single most
                  // expensive thing this editor does, and it is what made
                  // opening and jumping through a long script slow.
                  if (!editing) {
                    return Padding(
                      padding: padding,
                      child: _buildStaticBlock(
                        context,
                        index: index,
                        block: block,
                        contentWidth: width -
                            padding.left -
                            padding.right,
                      ),
                    );
                  }
                  return Padding(
                    padding: padding,
                    child: CompositedTransformTarget(
                      link: block.layerLink,
                      child: TextField(
                        controller: block.controller,
                        focusNode: block.focusNode,
                        maxLines: null,
                        keyboardType: TextInputType.multiline,
                        textInputAction: TextInputAction.newline,
                        textAlign: type == ScreenplayElementType.transition
                            ? TextAlign.right
                            : TextAlign.left,
                        inputFormatters: type.isUpperCase
                            ? const [_upperCaseFormatter]
                            : null,
                        contextMenuBuilder: _buildTaggingContextMenu,
                        style: _textStyleFor(type, theme),
                        decoration: InputDecoration(
                          isDense: true,
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding:
                              const EdgeInsets.symmetric(vertical: 5),
                          hintText: _hintFor(type),
                          hintStyle: TextStyle(
                            fontFamily: 'CourierPrime',
                            fontSize: 15,
                            height: 1.4,
                            color: notion.faint,
                          ),
                        ),
                        onChanged: (_) => _handleTextChanged(block),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );

    return row;
  }
}

/// "Go to page" prompt. Owns its own text controller so the controller
/// outlives the dialog's exit animation -- disposing it at the `showDialog`
/// call site tears it down while the closing route still rebuilds the field.
class _GoToPageDialog extends StatefulWidget {
  final int totalPages;
  final int totalScenes;

  /// Human-readable destination for (isScene, number), shown live so the
  /// writer can confirm the target before jumping.
  final String Function(bool isScene, int number) describe;

  const _GoToPageDialog({
    required this.totalPages,
    required this.totalScenes,
    required this.describe,
  });

  @override
  State<_GoToPageDialog> createState() => _GoToPageDialogState();
}

class _GoToPageDialogState extends State<_GoToPageDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// (isScene, number) clamped into range, or null when unusable.
  (bool, int)? get _parsed {
    final text = _controller.text.trim().toLowerCase();
    if (text.isEmpty) {
      return null;
    }
    final isScene = text.startsWith('s');
    final value = int.tryParse(isScene ? text.substring(1) : text);
    if (value == null || value < 1) {
      return null;
    }
    if (isScene) {
      return widget.totalScenes == 0
          ? null
          : (true, min(value, widget.totalScenes));
    }
    return (false, min(value, widget.totalPages));
  }

  void _submit() {
    final parsed = _parsed;
    if (parsed != null) {
      Navigator.of(context).pop(parsed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final notion = context.notion;
    final parsed = _parsed;
    final preview =
        parsed == null ? '' : widget.describe(parsed.$1, parsed.$2);

    return AlertDialog(
      title: const Text('Go to page'),
      content: SizedBox(
        width: 330,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                SizedBox(
                  width: 84,
                  child: TextField(
                    controller: _controller,
                    autofocus: true,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontFamily: 'CourierPrime', fontSize: 15),
                    decoration: const InputDecoration(
                      isDense: true,
                      border: OutlineInputBorder(),
                      contentPadding:
                          EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                    ),
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) => _submit(),
                  ),
                ),
                const SizedBox(width: 10),
                Text('of ${widget.totalPages}',
                    style: TextStyle(fontSize: 13, color: notion.muted)),
              ],
            ),
            if (preview.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text('Lands on',
                  style: TextStyle(fontSize: 11, color: notion.faint)),
              const SizedBox(height: 4),
              Text(
                preview,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style:
                    const TextStyle(fontFamily: 'CourierPrime', fontSize: 12),
              ),
            ],
            const SizedBox(height: 12),
            Text(
              widget.totalScenes == 0
                  ? 'Page numbers are estimated from the script.'
                  : 'Type s12 to jump to scene 12 instead '
                      '(${widget.totalScenes} scenes).',
              style: TextStyle(fontSize: 11, color: notion.faint),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _parsed == null ? null : _submit,
          child: const Text('Go'),
        ),
      ],
    );
  }
}
