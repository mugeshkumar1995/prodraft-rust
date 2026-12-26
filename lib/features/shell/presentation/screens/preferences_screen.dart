import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/providers/font_scale_provider.dart';

/// App-wide preferences. Font size is the only setting for now -- it scales
/// every screen's text via the [MediaQuery] override in `main.dart`, so the
/// preview here shows exactly what the rest of the app will look like.
class PreferencesScreen extends ConsumerWidget {
  const PreferencesScreen({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scale = ref.watch(fontScaleProvider);
    final notifier = ref.read(fontScaleProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: const Text('Preferences')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Appearance',
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.normal)),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text('Font size',
                            style: TextStyle(fontSize: 12)),
                      ),
                      IconButton(
                        tooltip: 'Decrease font size',
                        icon: const Icon(Icons.remove),
                        onPressed: scale <= kMinFontScale
                            ? null
                            : notifier.decrease,
                      ),
                      SizedBox(
                        width: 52,
                        child: Text(
                          '${(scale * 100).round()}%',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Increase font size',
                        icon: const Icon(Icons.add),
                        onPressed: scale >= kMaxFontScale
                            ? null
                            : notifier.increase,
                      ),
                      const SizedBox(width: 4),
                      TextButton(
                        onPressed: scale == 1.0 ? null : notifier.reset,
                        child: const Text('Reset'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Divider(height: 1),
                  const SizedBox(height: 12),
                  // No manual scaling here -- the app-wide MediaQuery
                  // override in main.dart already scales this text, so it's
                  // a true preview of the setting's effect.
                  const Text(
                    'The quick brown fox jumps over the lazy dog.',
                    style: TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
