import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:prodraft/core/share/messenger_share.dart';

void main() {
  group('revealInFileManager', () {
    test('refuses a file that does not exist instead of opening a stray '
        'window', () async {
      final missing = File(p.join(Directory.systemTemp.path, 'no-such.csv'));
      expect(await missing.exists(), isFalse, reason: 'precondition');
      expect(await MessengerShare.revealInFileManager(missing), isFalse);
    });

    test('temp export paths must not mix separators', () {
      // Regression: exports used to be built as '${tempDir.path}/$filename',
      // producing 'C:\...\Temp/shot-list.csv'. `explorer.exe /select,` cannot
      // parse that and silently opens the user's default folder instead, and
      // its exit code is 1 either way so the failure is invisible.
      final joined = p.join(r'C:\Users\x\AppData\Local\Temp', 'shot-list.csv');
      final interpolated = '${r'C:\Users\x\AppData\Local\Temp'}/shot-list.csv';

      expect(p.normalize(interpolated), equals(p.normalize(joined)),
          reason: 'normalize must repair the legacy mixed-separator form');
      if (Platform.isWindows) {
        expect(joined, isNot(contains('/')));
        expect(p.normalize(interpolated), isNot(contains('/')));
      }
    });
  });

  group('MessengerApp deep links', () {
    test('WhatsApp opens the desktop client on the chat picker', () {
      final uri = MessengerApp.whatsapp.appUri('Ep 3 — Shot List');
      expect(uri.scheme, 'whatsapp');
      expect(uri.toString(), 'whatsapp://send?text=Ep%203%20%E2%80%94%20Shot%20List');
    });

    test('web fallbacks stay on https so a browser can open them', () {
      for (final app in MessengerApp.values) {
        expect(app.webUri('Budget & schedule').scheme, 'https');
      }
    });

    test('reserved characters are percent-encoded, not passed through', () {
      final uri = MessengerApp.whatsapp.appUri('Budget & schedule?');
      expect(uri.query, 'text=Budget%20%26%20schedule%3F');
      expect(uri.queryParameters['text'], 'Budget & schedule?');
    });

    test('scheme probe uses an empty message so it stays cheap', () {
      // isInstalled() probes canLaunchUrl(appUri('')) -- the URI must still be
      // parseable with the scheme intact for the registry lookup to work.
      expect(MessengerApp.whatsapp.appUri('').scheme, 'whatsapp');
    });
  });

  group('receivesPastedFiles', () {
    test('WhatsApp on Windows cannot take a pasted file', () {
      // WhatsApp Desktop on Windows is a packaged Store app running in an
      // AppContainer, so it cannot read the temp dir exports are written to --
      // Ctrl+V yields the path as text instead of an attachment. Those clients
      // must go through the OS share broker instead.
      expect(
        MessengerApp.whatsapp.receivesPastedFiles,
        Platform.isWindows ? isFalse : isTrue,
      );
    });
  });

  group('MessengerShare.isSupportedPlatform', () {
    tearDown(() => debugDefaultTargetPlatformOverride = null);

    test('is true on desktop platforms', () {
      for (final platform in [
        TargetPlatform.windows,
        TargetPlatform.macOS,
        TargetPlatform.linux,
      ]) {
        debugDefaultTargetPlatformOverride = platform;
        expect(MessengerShare.isSupportedPlatform, isTrue, reason: '$platform');
      }
    });

    test('is false on mobile, where the OS sheet attaches files properly', () {
      for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
        debugDefaultTargetPlatformOverride = platform;
        expect(MessengerShare.isSupportedPlatform, isFalse, reason: '$platform');
      }
    });
  });
}
