import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';

import '../../shared/utils/snackbar.dart';
import '../../shared/widgets/top_right_notification.dart';
import 'messenger_share.dart';

enum _ShareAction {
  whatsapp,
  saveToDisk,
  systemSheet,
  copyFile,
  revealInFolder,
  previewAndPrint,
}

/// Opens the share menu for an already-written export [file].
///
/// This is the single destination picker for every export in the app: chat
/// apps, the OS share sheet, the clipboard, and saving to disk all live here,
/// so feature screens only have to decide the *format* and hand over bytes.
///
/// [anchorContext] positions the menu -- pass the context of the button that
/// triggered it. [onPreviewAndPrint], when given, adds a "Preview and print"
/// entry; pass it only for PDFs. On mobile (where the OS share sheet already
/// lists chat apps and can attach files properly) this skips the menu and goes
/// straight to the system sheet, preserving the old behaviour.
Future<void> showExportShareMenu(
  BuildContext anchorContext, {
  required File file,
  required String filename,
  String? subject,
  Future<void> Function()? onPreviewAndPrint,
}) async {
  if (!MessengerShare.isSupportedPlatform) {
    await _shareViaSystemSheet(
      anchorContext,
      file: file,
      filename: filename,
      subject: subject,
    );
    return;
  }

  final whatsappInstalled =
      await MessengerShare.isInstalled(MessengerApp.whatsapp);
  if (!anchorContext.mounted) return;

  final action = await showMenu<_ShareAction>(
    context: anchorContext,
    position: _anchorFor(anchorContext),
    items: [
      PopupMenuItem(
        enabled: false,
        height: 32,
        child: Text(
          'Share $filename',
          style: Theme.of(anchorContext).textTheme.labelSmall,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      _messengerItem(
        anchorContext,
        value: _ShareAction.whatsapp,
        icon: Icons.chat_bubble_outline,
        label: 'WhatsApp',
        installed: whatsappInstalled,
        app: MessengerApp.whatsapp,
      ),
      const PopupMenuDivider(),
      const PopupMenuItem(
        value: _ShareAction.saveToDisk,
        child: ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.download_outlined, size: 20),
          title: Text('Save to disk...'),
        ),
      ),
      PopupMenuItem(
        value: _ShareAction.systemSheet,
        child: ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.ios_share, size: 20),
          title: Text(Platform.isWindows
              ? 'Windows share sheet'
              : 'System share sheet'),
        ),
      ),
      const PopupMenuItem(
        value: _ShareAction.copyFile,
        child: ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.content_copy, size: 20),
          title: Text('Copy file'),
        ),
      ),
      const PopupMenuItem(
        value: _ShareAction.revealInFolder,
        child: ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.folder_open, size: 20),
          title: Text('Show in folder'),
        ),
      ),
      if (onPreviewAndPrint != null)
        const PopupMenuItem(
          value: _ShareAction.previewAndPrint,
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.print_outlined, size: 20),
            title: Text('Preview and print'),
          ),
        ),
    ],
  );

  if (action == null || !anchorContext.mounted) return;

  switch (action) {
    case _ShareAction.whatsapp:
      await _sendToMessenger(
        anchorContext,
        MessengerApp.whatsapp,
        file: file,
        filename: filename,
        message: subject ?? filename,
      );
    case _ShareAction.saveToDisk:
      await _saveToDisk(anchorContext, file: file, filename: filename);
    case _ShareAction.previewAndPrint:
      await onPreviewAndPrint?.call();
    case _ShareAction.systemSheet:
      await _shareViaSystemSheet(
        anchorContext,
        file: file,
        filename: filename,
        subject: subject,
      );
    case _ShareAction.copyFile:
      final copied = await MessengerShare.copyFileToClipboard(file);
      if (!anchorContext.mounted) return;
      if (copied) {
        showTopRightNotification(
          anchorContext,
          '$filename copied. Paste it anywhere that accepts files.',
          icon: Icons.content_copy,
        );
      } else {
        showErrorSnackBar(anchorContext, 'Could not copy the file.');
      }
    case _ShareAction.revealInFolder:
      final revealed = await MessengerShare.revealInFileManager(file);
      if (!anchorContext.mounted || revealed) return;
      showErrorSnackBar(anchorContext, 'Could not open the folder.');
  }
}

PopupMenuItem<_ShareAction> _messengerItem(
  BuildContext context, {
  required _ShareAction value,
  required IconData icon,
  required String label,
  required bool installed,
  required MessengerApp app,
}) {
  final String hint;
  if (!installed) {
    hint = 'Opens in browser';
  } else if (!app.receivesPastedFiles) {
    // Don't promise a direct hand-off we can't deliver -- these go through
    // the OS share picker, and the user should know before clicking.
    hint = 'Via Windows share';
  } else {
    hint = 'Opens app, then paste';
  }

  return PopupMenuItem(
    value: value,
    child: ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, size: 20),
      title: Text(label),
      subtitle: Text(hint, style: Theme.of(context).textTheme.bodySmall),
    ),
  );
}

Future<void> _sendToMessenger(
  BuildContext context,
  MessengerApp app, {
  required File file,
  required String filename,
  required String message,
}) async {
  // Sandboxed Store clients can't open a pasted temp path -- they need the OS
  // share broker to grant them access. See [MessengerApp.receivesPastedFiles].
  if (!app.receivesPastedFiles) {
    await _shareViaSystemSheet(
      context,
      file: file,
      filename: filename,
      subject: message,
    );
    return;
  }

  final outcome =
      await MessengerShare.send(app, file: file, message: message);
  if (!context.mounted) return;

  switch (outcome) {
    case MessengerShareOutcome.appOpenedWithFile:
      showTopRightNotification(
        context,
        'File copied. Pick a chat in ${app.label}, then press Ctrl+V.',
        icon: Icons.content_paste,
        duration: const Duration(seconds: 8),
      );
    case MessengerShareOutcome.webOpened:
      showTopRightNotification(
        context,
        '${app.label} opened in your browser. '
        'Web clients can\'t receive the file -- attach it manually.',
        icon: Icons.open_in_browser,
        duration: const Duration(seconds: 8),
      );
    case MessengerShareOutcome.failed:
      showErrorSnackBar(context, 'Could not open ${app.label}.');
  }
}

/// Copies the already-built export to a location the user picks, replacing the
/// old separate "Download" toolbar button. The bytes exist by this point, so
/// this is a plain copy rather than a re-export.
Future<void> _saveToDisk(
  BuildContext context, {
  required File file,
  required String filename,
}) async {
  final extension = p.extension(filename).replaceFirst('.', '');
  final savedPath = await FilePicker.saveFile(
    dialogTitle: 'Save $filename',
    fileName: filename,
    type: extension.isEmpty ? FileType.any : FileType.custom,
    allowedExtensions: extension.isEmpty ? null : [extension],
    lockParentWindow: true,
  );
  if (savedPath == null) return;

  try {
    await file.copy(savedPath);
  } catch (e) {
    if (!context.mounted) return;
    showErrorSnackBar(context, 'Could not save the file: $e');
    return;
  }

  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text('Saved to $savedPath'),
      action: SnackBarAction(
        label: 'Show',
        onPressed: () => MessengerShare.revealInFileManager(File(savedPath)),
      ),
    ),
  );
}

Future<void> _shareViaSystemSheet(
  BuildContext context, {
  required File file,
  required String filename,
  String? subject,
}) async {
  final box = context.findRenderObject() as RenderBox?;
  await Share.shareXFiles(
    [XFile(file.path)],
    fileNameOverrides: [filename],
    subject: subject,
    sharePositionOrigin:
        box != null ? box.localToGlobal(Offset.zero) & box.size : null,
  );
}

/// Largest anchor we treat as "a button was tapped". Anything bigger is a
/// whole screen or tab body -- [shareExportBytes] passes its caller's context,
/// which is usually the entire page -- and anchoring under that would shove
/// the menu off the bottom of the window.
const _maxAnchorSize = Size(320, 320);

/// Builds a [showMenu] position anchored to the widget owning [context],
/// falling back to just under the top-right toolbar (where every export
/// button in the app lives) when there's no button-sized anchor to use.
RelativeRect _anchorFor(BuildContext context) {
  const fallback = RelativeRect.fromLTRB(double.infinity, 96, 16, 0);

  final overlay = Overlay.of(context).context.findRenderObject() as RenderBox?;
  final box = context.findRenderObject() as RenderBox?;
  if (overlay == null || box == null || !box.hasSize) return fallback;
  if (box.size.width > _maxAnchorSize.width ||
      box.size.height > _maxAnchorSize.height) {
    return fallback;
  }

  final topLeft = box.localToGlobal(Offset.zero, ancestor: overlay);
  final bottomRight =
      box.localToGlobal(box.size.bottomRight(Offset.zero), ancestor: overlay);
  return RelativeRect.fromLTRB(
    topLeft.dx,
    bottomRight.dy,
    overlay.size.width - bottomRight.dx,
    overlay.size.height - bottomRight.dy,
  );
}
