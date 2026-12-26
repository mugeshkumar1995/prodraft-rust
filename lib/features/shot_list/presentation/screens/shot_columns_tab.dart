import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../config/app_theme.dart';
import '../../../tags/presentation/providers/tag_providers.dart';
import '../providers/shot_column_settings_provider.dart';
import '../widgets/shot_columns.dart';

/// Customize Columns tab: shows/hides and reorders every column of the
/// desktop Shots table, plus toggles for any custom category columns.
///
/// Reads and writes [shotColumnSettingsProvider], the same provider the Shot
/// List screen reads to build its table -- toggling or dragging a row here
/// updates the Shots tab immediately, and vice versa via the quick column
/// picker still available from the Shots toolbar.
class ShotColumnsTab extends ConsumerWidget {
  final String projectId;

  const ShotColumnsTab({Key? key, required this.projectId}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(shotColumnSettingsProvider);
    final notifier = ref.read(shotColumnSettingsProvider.notifier);
    final customCategories = ref.watch(customTagCategoriesProvider(projectId));
    final notion = context.notion;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Expanded(
                child: Text(
                  'Customize Columns',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.normal),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              TextButton.icon(
                onPressed: () => notifier.setAllVisible(
                  customCategories.map((c) => c.id),
                ),
                icon: const Icon(Icons.done_all, size: 12),
                label: const Text('Check all'),
              ),
              TextButton.icon(
                onPressed: notifier.resetToDefaults,
                icon: const Icon(Icons.restart_alt, size: 12),
                label: const Text('Reset to defaults'),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 16, 14),
          child: Text(
            'Choose which columns appear in the Shots table, and drag to '
            'reorder them. Changes apply immediately.',
            style: TextStyle(color: notion.muted, fontSize: 12, height: 1.4),
          ),
        ),
        Expanded(
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              border: Border.all(color: notion.border),
              borderRadius: BorderRadius.circular(9),
            ),
            clipBehavior: Clip.antiAlias,
            child: ReorderableListView.builder(
              buildDefaultDragHandles: false,
              itemCount: settings.order.length,
              onReorder: notifier.reorder,
              // Custom category toggles aren't reorderable, so they ride along
              // as a footer inside the same scroll view instead of a sibling
              // outside it -- otherwise their height doesn't count against the
              // Expanded's budget and the tab overflows once there are enough
              // categories to not fit the remaining space.
              footer: customCategories.isEmpty
                  ? null
                  : Column(
                      key: const ValueKey('custom-category-columns'),
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Divider(height: 1, color: notion.border),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(15, 12, 15, 4),
                          child: Text(
                            'Custom category columns',
                            style: TextStyle(
                                fontWeight: FontWeight.normal,
                                fontSize: 12,
                                color: notion.muted),
                          ),
                        ),
                        for (final category in customCategories)
                          _ColumnRow(
                            label: category.name,
                            checked: settings.visibleCustomCategoryIds
                                .contains(category.id),
                            onTap: () => notifier.setCustomCategoryVisible(
                              category.id,
                              !settings.visibleCustomCategoryIds
                                  .contains(category.id),
                            ),
                          ),
                      ],
                    ),
              itemBuilder: (context, index) {
                final column = settings.order[index];
                final isVisible = settings.visible.contains(column);
                return _ColumnRow(
                  key: ValueKey(column),
                  index: index,
                  label: _titleCase(column.label),
                  checked: isVisible,
                  locked: !column.canHide,
                  onTap: column.canHide
                      ? () => notifier.setVisible(column, !isVisible)
                      : null,
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  /// "SHOT SIZE" -> "Shot size" for the friendlier column-picker labels.
  String _titleCase(String upper) {
    final lower = upper.toLowerCase();
    return lower.isEmpty ? lower : lower[0].toUpperCase() + lower.substring(1);
  }
}

/// One row of the Columns list: a square checkbox (fills accent when
/// checked), the column label, an "Always shown" sublabel for locked
/// columns, and a drag handle -- matching the design handoff's `colRows`.
class _ColumnRow extends StatelessWidget {
  final String label;
  final bool checked;
  final bool locked;
  final VoidCallback? onTap;
  final int? index;

  const _ColumnRow({
    Key? key,
    required this.label,
    required this.checked,
    this.locked = false,
    this.onTap,
    this.index,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final notion = context.notion;
    final accent = Theme.of(context).colorScheme.primary;

    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: notion.border)),
        ),
        child: Row(
          children: [
            Container(
              width: 19,
              height: 19,
              decoration: BoxDecoration(
                color: checked ? accent : Colors.transparent,
                border: Border.all(
                  color: checked ? accent : notion.bstrong,
                  width: 1.6,
                ),
                borderRadius: BorderRadius.circular(5),
              ),
              child: checked
                  ? const Icon(Icons.check, size: 12, color: Colors.white)
                  : null,
            ),
            const SizedBox(width: 13),
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: locked ? notion.faint : null,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (locked) ...[
              const SizedBox(width: 8),
              Text('Always shown',
                  style: TextStyle(fontSize: 12, color: notion.faint)),
            ],
            const Spacer(),
            if (index != null)
              ReorderableDragStartListener(
                index: index!,
                child: Icon(Icons.drag_handle, color: notion.faint, size: 12),
              )
            else
              Icon(Icons.drag_handle, color: notion.faint, size: 12),
          ],
        ),
      ),
    );
  }
}
