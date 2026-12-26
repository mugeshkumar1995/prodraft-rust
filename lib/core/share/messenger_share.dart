import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:super_clipboard/super_clipboard.dart';
import 'package:url_launcher/url_launcher.dart';

/// Chat apps we can hand an export off to directly from the desktop app.
enum MessengerApp { whatsapp }

extension MessengerAppInfo on MessengerApp {
  String get label => switch (this) {
        MessengerApp.whatsapp => 'WhatsApp',
      };

  /// Deep link that opens the installed desktop client on a "pick a chat"
  /// screen with [text] prefilled as the message.
  Uri appUri(String text) {
    final encoded = Uri.encodeComponent(text);
    return switch (this) {
      MessengerApp.whatsapp => Uri.parse('whatsapp://send?text=$encoded'),
    };
  }

  /// Whether this client can accept a file pasted from the clipboard.
  ///
  /// WhatsApp Desktop on Windows ships as a packaged Store app
  /// (`5319275A.WhatsAppDesktop`, installed under `C:\Program Files\
  /// WindowsApps`), so it runs in an AppContainer and cannot read the temp
  /// directory exports are written to. Pasting there yields the *path as
  /// text* rather than an attachment. The OS share sheet's
  /// `DataTransferManager` is the only broker that hands a packaged app a
  /// file it is actually permitted to open, so those clients go that route.
  ///
  /// Elsewhere WhatsApp is a normal unsandboxed app, so the faster
  /// clipboard hand-off still applies there.
  bool get receivesPastedFiles => switch (this) {
        MessengerApp.whatsapp => !Platform.isWindows,
      };

  /// Browser fallback used when the desktop client isn't installed.
  Uri webUri(String text) {
    final encoded = Uri.encodeComponent(text);
    return switch (this) {
      MessengerApp.whatsapp => Uri.parse('https://wa.me/?text=$encoded'),
    };
  }
}

/// What actually happened when a file was handed to a messenger, so callers
/// can tell the user whether they still need to paste.
enum MessengerShareOutcome {
  /// File is on the clipboard and the desktop client was opened -- the user
  /// picks a chat and pastes.
  appOpenedWithFile,

  /// Desktop client wasn't installed, so the web client was opened instead.
  /// The clipboard may still hold the file, but web clients can't paste it.
  webOpened,

  /// Neither the app nor the browser could be launched.
  failed,
}

/// Sends an exported file to a chat app on desktop.
///
/// No desktop client accepts a file attachment through its URL scheme --
/// `whatsapp://send` carries text only. So on platforms where the client can
/// read our temp file we put it on the clipboard as `CF_HDROP` and open the
/// client with the caption prefilled, leaving the caller to tell the user to
/// paste. On Windows, where WhatsApp is sandboxed, the share menu bypasses
/// this entirely -- see [MessengerAppInfo.receivesPastedFiles].
class MessengerShare {
  const MessengerShare._();

  /// Whether the messenger entries are worth offering at all. On mobile the
  /// OS share sheet already lists these apps and can attach the file for
  /// real, so the clipboard dance is desktop-only.
  static bool get isSupportedPlatform {
    if (kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.linux;
  }

  /// True when the desktop client is installed (its URL scheme is registered).
  static Future<bool> isInstalled(MessengerApp app) async {
    try {
      return await canLaunchUrl(app.appUri(''));
    } catch (_) {
      return false;
    }
  }

  /// Puts [file] on the system clipboard as a file reference, so pasting into
  /// a chat window attaches it as a document.
  static Future<bool> copyFileToClipboard(File file) async {
    final clipboard = SystemClipboard.instance;
    if (clipboard == null) return false;
    try {
      final item = DataWriterItem()..add(Formats.fileUri(file.absolute.uri));
      await clipboard.write([item]);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Copies [file] to the clipboard and opens [app] with [message] prefilled.
  static Future<MessengerShareOutcome> send(
    MessengerApp app, {
    required File file,
    required String message,
  }) async {
    final copied = await copyFileToClipboard(file);

    if (await isInstalled(app)) {
      final opened = await _launch(app.appUri(message));
      if (opened) {
        return copied
            ? MessengerShareOutcome.appOpenedWithFile
            : MessengerShareOutcome.webOpened;
      }
    }

    final openedWeb = await _launch(app.webUri(message));
    return openedWeb
        ? MessengerShareOutcome.webOpened
        : MessengerShareOutcome.failed;
  }

  /// Reveals [file] in the platform file manager with the file selected.
  static Future<bool> revealInFileManager(File file) async {
    // Normalize before handing the path to a shell tool: `explorer.exe
    // /select,` rejects mixed '\' and '/' separators without reporting an
    // error, and just opens the user's default folder instead.
    final path = p.normalize(file.absolute.path);
    if (!await file.exists()) return false;
    try {
      if (Platform.isWindows) {
        final result = await Process.run('explorer.exe', ['/select,$path']);
        // explorer.exe returns 1 on success as well as on failure, so its exit
        // code proves nothing -- the existence check above is the real guard.
        return result.exitCode <= 1;
      }
      if (Platform.isMacOS) {
        final result = await Process.run('open', ['-R', path]);
        return result.exitCode == 0;
      }
      final result = await Process.run('xdg-open', [file.parent.path]);
      return result.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> _launch(Uri uri) async {
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}
