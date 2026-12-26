import 'package:flutter/material.dart';

/// Shows a floating notification card anchored to the top-right of the
/// current [Overlay], auto-dismissing after [duration].
void showTopRightNotification(
  BuildContext context,
  String message, {
  Duration duration = const Duration(seconds: 3),
  IconData icon = Icons.notifications,
}) {
  final overlay = Overlay.of(context);
  late final OverlayEntry entry;

  entry = OverlayEntry(
    builder: (context) => Positioned(
      top: MediaQuery.of(context).padding.top + 12,
      right: 12,
      child: _TopRightNotificationCard(
        message: message,
        icon: icon,
        onDismiss: () => entry.remove(),
      ),
    ),
  );

  overlay.insert(entry);
  Future.delayed(duration, () {
    if (entry.mounted) entry.remove();
  });
}

class _TopRightNotificationCard extends StatelessWidget {
  final String message;
  final IconData icon;
  final VoidCallback onDismiss;

  const _TopRightNotificationCard({
    required this.message,
    required this.icon,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Material(
      color: Colors.transparent,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 320),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: colorScheme.surface,
          borderRadius: BorderRadius.circular(8),
          boxShadow: const [
            BoxShadow(
              color: Colors.black26,
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: colorScheme.primary),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                message,
                style: TextStyle(color: colorScheme.onSurface, fontSize: 12),
              ),
            ),
            const SizedBox(width: 8),
            InkWell(
              onTap: onDismiss,
              borderRadius: BorderRadius.circular(4),
              child: Icon(Icons.close, size: 12, color: colorScheme.onSurface.withOpacity(0.6)),
            ),
          ],
        ),
      ),
    );
  }
}
