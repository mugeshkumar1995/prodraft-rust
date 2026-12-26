import 'package:flutter/material.dart';

import '../../../../config/app_theme.dart';
import '../../../../shared/widgets/top_right_notification.dart';

/// One segment of the sticky top breadcrumb bar (e.g. "Home", a project
/// name, or the current workspace destination).
class BreadcrumbItem {
  final String label;
  final VoidCallback? onTap;

  const BreadcrumbItem(this.label, {this.onTap});
}

/// Sticky top bar rendering a breadcrumb trail ("Home / Project / Shots"),
/// matching the design handoff's crumb styling. On mobile, [onMenuTap] shows
/// a hamburger button that opens the sidebar drawer.
class BreadcrumbBar extends StatelessWidget {
  final List<BreadcrumbItem> crumbs;
  final VoidCallback? onMenuTap;
  final IconData menuIcon;

  /// Extra icon buttons rendered between the crumb trail and the
  /// notification bell (e.g. the project's Find & Replace action).
  final List<Widget> actions;

  /// Optional control rendered before the crumb trail, in place of the menu
  /// button -- the desktop project switcher uses this so it sits where the
  /// old sidebar's project tree used to be.
  final Widget? leading;

  const BreadcrumbBar({
    Key? key,
    required this.crumbs,
    this.onMenuTap,
    this.menuIcon = Icons.menu,
    this.actions = const [],
    this.leading,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final notion = context.notion;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      constraints: const BoxConstraints(minHeight: 45),
      decoration: BoxDecoration(
        color: Theme.of(context).appBarTheme.backgroundColor,
        border: Border(bottom: BorderSide(color: notion.border)),
      ),
      child: Row(
        children: [
          if (leading != null) ...[
            leading!,
            const SizedBox(width: 10),
          ] else if (onMenuTap != null) ...[
            IconButton(
              icon: Icon(menuIcon, size: 12),
              tooltip: 'Toggle sidebar',
              onPressed: onMenuTap,
              visualDensity: VisualDensity.compact,
            ),
            const SizedBox(width: 4),
          ],
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var i = 0; i < crumbs.length; i++) ...[
                    _CrumbLabel(crumb: crumbs[i]),
                    if (i != crumbs.length - 1)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: Text('/',
                            style: TextStyle(
                                color: notion.faint, fontSize: 12)),
                      ),
                  ],
                ],
              ),
            ),
          ),
          ...actions,
          IconButton(
            icon: const Icon(Icons.notifications_outlined, size: 12),
            tooltip: 'Show notification',
            visualDensity: VisualDensity.compact,
            onPressed: () => showTopRightNotification(
              context,
              'This is a sample notification.',
            ),
          ),
        ],
      ),
    );
  }
}

class _CrumbLabel extends StatelessWidget {
  final BreadcrumbItem crumb;
  const _CrumbLabel({required this.crumb});

  @override
  Widget build(BuildContext context) {
    final notion = context.notion;
    final isLast = crumb.onTap == null;
    return InkWell(
      onTap: crumb.onTap,
      borderRadius: BorderRadius.circular(5),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Text(
          crumb.label,
          style: TextStyle(
            fontSize: 12,
            color: isLast
                ? Theme.of(context).colorScheme.onSurface
                : notion.muted,
          ),
        ),
      ),
    );
  }
}
