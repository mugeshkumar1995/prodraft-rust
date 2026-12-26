import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../config/app_theme.dart';
import '../../donation_config.dart';
import '../providers/donation_provider.dart';
import 'support_dialog.dart';

/// The "Support" pill that sits at the far right of the menu bar row.
///
/// Two states, and the difference is the whole point of the widget: before
/// donating it's a tinted pill with a label, an ask you can't miss; once
/// the user says they've donated it collapses to a quiet filled heart with
/// no label, present but no longer asking.
///
/// Renders nothing at all when [DonationConfig.isConfigured] is false, so a
/// build that still has the placeholder UPI ID simply has no donate button.
class SupportButton extends ConsumerStatefulWidget {
  const SupportButton({Key? key}) : super(key: key);

  @override
  ConsumerState<SupportButton> createState() => _SupportButtonState();
}

class _SupportButtonState extends ConsumerState<SupportButton> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    if (!DonationConfig.isConfigured) return const SizedBox.shrink();

    final notion = context.notion;
    final hasDonated = ref.watch(hasDonatedProvider);
    final accent = Theme.of(context).colorScheme.primary;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovering = true),
        onExit: (_) => setState(() => _hovering = false),
        child: GestureDetector(
          onTap: () => showSupportDialog(context),
          child: Tooltip(
            message: hasDonated
                ? 'Thanks for supporting preCine'
                : 'Support preCine',
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              padding: EdgeInsets.symmetric(
                horizontal: hasDonated ? 6 : 9,
                vertical: 3,
              ),
              decoration: BoxDecoration(
                color: hasDonated
                    ? (_hovering ? notion.hover : Colors.transparent)
                    : (_hovering ? notion.hover2 : notion.chip),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    hasDonated ? Icons.favorite : Icons.favorite_border,
                    size: 13,
                    color: hasDonated ? accent : notion.muted,
                  ),
                  if (!hasDonated) ...[
                    const SizedBox(width: 5),
                    Text(
                      'Support',
                      style: TextStyle(fontSize: 12, color: notion.muted),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
