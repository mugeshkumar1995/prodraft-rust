import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../config/app_theme.dart';
import '../../data/upi_uri.dart';
import '../../donation_config.dart';
import '../providers/donation_provider.dart';

/// Opens the "Support ProDraft" dialog. No-op when the UPI ID hasn't been
/// filled in, so a misconfigured build can't show a dead QR code.
Future<void> showSupportDialog(BuildContext context) {
  if (!DonationConfig.isConfigured) return Future.value();
  return showDialog<void>(
    context: context,
    builder: (_) => const SupportDialog(),
  );
}

/// The donation prompt: pick an amount, then either scan the QR (desktop,
/// where there's no UPI app to hand off to) or tap through to a UPI app
/// (Android). Both routes encode the identical transaction -- see
/// [buildUpiUri].
class SupportDialog extends ConsumerStatefulWidget {
  const SupportDialog({Key? key}) : super(key: key);

  @override
  ConsumerState<SupportDialog> createState() => _SupportDialogState();
}

class _SupportDialogState extends ConsumerState<SupportDialog> {
  /// null means the "Any" chip -- the amount is left out of the URI so the
  /// payer types their own in their UPI app.
  int? _amount = DonationConfig.defaultAmount;

  bool get _canHandOffToUpiApp => !kIsWeb && Platform.isAndroid;

  String get _uri => buildUpiUri(amount: _amount);

  Future<void> _copyUpiId() async {
    await Clipboard.setData(const ClipboardData(text: DonationConfig.upiId));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('UPI ID copied')),
    );
  }

  Future<void> _openUpiApp() async {
    final uri = Uri.parse(_uri);
    // A device with no UPI app installed has nothing registered for the
    // upi: scheme, so this throws rather than silently doing nothing.
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (opened || !mounted) return;
    } catch (_) {
      if (!mounted) return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('No UPI app found. Scan the QR code instead.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final notion = context.notion;
    final theme = Theme.of(context);

    return AlertDialog(
      title: const Text('Support preCine'),
      contentPadding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
      content: SizedBox(
        width: 340,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'preCine is free and has no ads. If it saves you time on '
                'set, a small tip keeps it going.',
                style: TextStyle(fontSize: 12, color: notion.muted),
              ),
              const SizedBox(height: 16),
              _AmountChips(
                selected: _amount,
                onSelect: (amount) => setState(() => _amount = amount),
              ),
              const SizedBox(height: 18),
              // White plate regardless of theme: QR scanners need the light
              // modules light, and a dark-themed card behind a QR that
              // renders black-on-dark is unscannable.
              Center(
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: notion.border),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: QrImageView(
                    data: _uri,
                    version: QrVersions.auto,
                    size: 160,
                    backgroundColor: Colors.white,
                    // Explicit black: QrImageView otherwise inherits a
                    // theme-dependent color that goes light in dark mode.
                    eyeStyle: const QrEyeStyle(
                      eyeShape: QrEyeShape.square,
                      color: Colors.black,
                    ),
                    dataModuleStyle: const QrDataModuleStyle(
                      dataModuleShape: QrDataModuleShape.square,
                      color: Colors.black,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Scan with any UPI app',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, color: notion.faint),
              ),
              const SizedBox(height: 16),
              InkWell(
                onTap: _copyUpiId,
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: notion.chip,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          DonationConfig.upiId,
                          style: const TextStyle(
                              fontSize: 12, fontFamily: 'monospace'),
                        ),
                      ),
                      Icon(Icons.copy, size: 14, color: notion.muted),
                    ],
                  ),
                ),
              ),
              if (_canHandOffToUpiApp) ...[
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _openUpiApp,
                  icon: const Icon(Icons.open_in_new, size: 16),
                  label: const Text('Open UPI app'),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            // Grabbed before the pop: afterwards this context is defunct
            // and ScaffoldMessenger.of would throw.
            final messenger = ScaffoldMessenger.of(context);
            ref.read(hasDonatedProvider.notifier).markDonated();
            Navigator.of(context).pop();
            messenger.showSnackBar(
              const SnackBar(
                  content: Text('Thank you for supporting preCine.')),
            );
          },
          child: Text(
            'Already donated',
            style: TextStyle(color: theme.colorScheme.primary),
          ),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Maybe later'),
        ),
      ],
    );
  }
}

/// The three suggested amounts plus "Any". Selecting one rebuilds the URI,
/// which regenerates the QR code in place.
class _AmountChips extends StatelessWidget {
  final int? selected;
  final ValueChanged<int?> onSelect;

  const _AmountChips({required this.selected, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final amount in DonationConfig.suggestedAmounts) ...[
          Expanded(
            child: _Chip(
              label: '₹$amount',
              selected: selected == amount,
              onTap: () => onSelect(amount),
            ),
          ),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: _Chip(
            label: 'Any',
            selected: selected == null,
            onTap: () => onSelect(null),
          ),
        ),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _Chip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final notion = context.notion;
    final primary = Theme.of(context).colorScheme.primary;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 7),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? notion.accentSoft : Colors.transparent,
          border: Border.all(
            color: selected ? primary : notion.bstrong,
            width: selected ? 1.5 : 1,
          ),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: selected ? primary : notion.muted,
          ),
        ),
      ),
    );
  }
}
