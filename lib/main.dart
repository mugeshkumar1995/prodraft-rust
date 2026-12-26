import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:window_manager/window_manager.dart';

import 'config/app_scroll_behavior.dart';
import 'config/app_theme.dart';
import 'core/database/database_factory_init.dart';
import 'core/services/image_storage_service.dart';
import 'core/services/pdf_storage_service.dart';
import 'features/project/presentation/screens/project_list_screen.dart';
import 'features/shell/presentation/screens/app_shell.dart';
import 'shared/providers/font_scale_provider.dart';
import 'shared/providers/theme_mode_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Desktop -> sqflite FFI, web -> IndexedDB/WASM, mobile -> default plugin.
  initDatabaseFactory();

  if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
    await windowManager.ensureInitialized();
    await windowManager.setPreventClose(true);
  }

  await ImageStorageService.instance.init();
  await PdfStorageService.instance.init();

  runApp(const ProviderScope(child: MyApp()));
}

class MyApp extends ConsumerWidget {
  const MyApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final fontScale = ref.watch(fontScaleProvider);
    return MaterialApp(
      navigatorKey: navigatorKey,
      title: 'preCine',
      scrollBehavior: const AppScrollBehavior(),
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      // Applies the Preferences > Font Size setting to every screen at
      // once, rather than each one reading fontScaleProvider itself.
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(fontScale)),
        child: child!,
      ),
      home: const _AppWithCloseConfirmation(child: AppShell()),
    );
  }
}

class _AppWithCloseConfirmation extends ConsumerStatefulWidget {
  final Widget child;

  const _AppWithCloseConfirmation({required this.child});

  @override
  ConsumerState<_AppWithCloseConfirmation> createState() =>
      _AppWithCloseConfirmationState();
}

class _AppWithCloseConfirmationState
    extends ConsumerState<_AppWithCloseConfirmation> with WindowListener {
  bool get _isDesktop =>
      !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

  bool _isFullScreen = false;

  @override
  void initState() {
    super.initState();
    if (_isDesktop) {
      windowManager.addListener(this);
      HardwareKeyboard.instance.addHandler(_handleKeyEvent);
    }
  }

  @override
  void dispose() {
    if (_isDesktop) {
      windowManager.removeListener(this);
      HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
    }
    super.dispose();
  }

  bool _handleKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent) return false;

    if (event.logicalKey == LogicalKeyboardKey.f11) {
      windowManager.setFullScreen(!_isFullScreen);
      return true;
    }

    if (event.logicalKey == LogicalKeyboardKey.escape && _isFullScreen) {
      windowManager.setFullScreen(false);
      return true;
    }

    if (event.logicalKey == LogicalKeyboardKey.keyN &&
        HardwareKeyboard.instance.isControlPressed) {
      final context = navigatorKey.currentContext;
      if (context != null) showCreateProjectDialog(context, ref);
      return true;
    }

    return false;
  }

  @override
  void onWindowEnterFullScreen() {
    setState(() => _isFullScreen = true);
  }

  @override
  void onWindowLeaveFullScreen() {
    setState(() => _isFullScreen = false);
  }

  @override
  void onWindowClose() async {
    final navigatorContext = navigatorKey.currentContext;
    if (navigatorContext == null) {
      await windowManager.destroy();
      return;
    }

    await showDialog<bool>(
      context: navigatorContext,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Close preCine'),
        content: const Text('Do you want to close the application?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(context).pop(true);
              windowManager.destroy();
            },
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
}

final navigatorKey = GlobalKey<NavigatorState>();
