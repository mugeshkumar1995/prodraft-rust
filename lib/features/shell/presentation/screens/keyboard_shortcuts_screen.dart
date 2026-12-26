import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/models/shortcut_action.dart';
import '../../../../shared/providers/keyboard_shortcuts_provider.dart';

/// Lets the user view and reassign every keyboard shortcut in the app,
/// grouped by the screen it applies to. Reassignment is a two-step "listen
/// for the next key press" flow, matching common desktop-app settings UIs.
class KeyboardShortcutsScreen extends ConsumerStatefulWidget {
  const KeyboardShortcutsScreen({Key? key}) : super(key: key);

  @override
  ConsumerState<KeyboardShortcutsScreen> createState() =>
      _KeyboardShortcutsScreenState();
}

class _KeyboardShortcutsScreenState
    extends ConsumerState<KeyboardShortcutsScreen> {
  final FocusNode _focusNode = FocusNode();
  ShortcutAction? _listeningFor;

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  void _startListening(ShortcutAction action) {
    setState(() => _listeningFor = action);
    _focusNode.requestFocus();
  }

  void _handleKey(KeyEvent event) {
    final action = _listeningFor;
    if (action == null || event is! KeyDownEvent) return;
    // Esc cancels the reassignment without changing anything.
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      setState(() => _listeningFor = null);
      return;
    }
    // A bare modifier key press isn't a usable binding by itself; keep
    // listening for the actual key.
    final modifierKeys = {
      LogicalKeyboardKey.control,
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.controlRight,
      LogicalKeyboardKey.shift,
      LogicalKeyboardKey.shiftLeft,
      LogicalKeyboardKey.shiftRight,
      LogicalKeyboardKey.alt,
      LogicalKeyboardKey.altLeft,
      LogicalKeyboardKey.altRight,
      LogicalKeyboardKey.meta,
      LogicalKeyboardKey.metaLeft,
      LogicalKeyboardKey.metaRight,
    };
    if (modifierKeys.contains(event.logicalKey)) return;

    final binding = ShortcutBinding(
      event.logicalKey,
      ctrl: HardwareKeyboard.instance.isControlPressed,
    );
    setState(() => _listeningFor = null);

    final ok =
        ref.read(keyboardShortcutsProvider.notifier).setBinding(action, binding);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
            '${binding.displayLabel} is already used by another shortcut '
            'in this group.'),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final bindings = ref.watch(keyboardShortcutsProvider);

    return KeyboardListener(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: _handleKey,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Keyboard Shortcuts'),
          actions: [
            TextButton(
              onPressed: () =>
                  ref.read(keyboardShortcutsProvider.notifier).resetAllToDefaults(),
              child: const Text('Reset all'),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            _groupSection(context, 'Paint Editor', ShortcutGroup.paintEditor,
                bindings),
            _groupSection(
                context, 'Shot List', ShortcutGroup.shotList, bindings),
            _groupSection(context, 'Story', ShortcutGroup.story, bindings),
          ],
        ),
      ),
    );
  }

  Widget _groupSection(
    BuildContext context,
    String title,
    ShortcutGroup group,
    Map<ShortcutAction, ShortcutBinding> bindings,
  ) {
    final actions =
        ShortcutAction.values.where((a) => a.group == group).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text(title,
              style:
                  const TextStyle(fontWeight: FontWeight.normal, fontSize: 12)),
        ),
        for (final action in actions)
          _shortcutRow(context, action, bindings[action]),
      ],
    );
  }

  Widget _shortcutRow(
      BuildContext context, ShortcutAction action, ShortcutBinding? binding) {
    final listening = _listeningFor == action;
    return ListTile(
      title: Text(action.label),
      trailing: SizedBox(
        width: 220,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            if (listening)
              const Text('Press a key… (Esc to cancel)',
                  style: TextStyle(fontStyle: FontStyle.italic))
            else
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  border: Border.all(color: Theme.of(context).dividerColor),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(binding?.displayLabel ?? 'Unset'),
              ),
            const SizedBox(width: 8),
            TextButton(
              onPressed:
                  listening ? null : () => _startListening(action),
              child: const Text('Change'),
            ),
            IconButton(
              tooltip: 'Reset to default',
              icon: const Icon(Icons.restore, size: 12),
              onPressed: () => ref
                  .read(keyboardShortcutsProvider.notifier)
                  .resetToDefault(action),
            ),
          ],
        ),
      ),
    );
  }
}
