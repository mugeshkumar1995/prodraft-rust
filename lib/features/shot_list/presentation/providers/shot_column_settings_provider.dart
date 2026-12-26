import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/shot_columns.dart';

const _orderPrefsKey = 'shot_column_settings.order';
const _visiblePrefsKey = 'shot_column_settings.visible';
const _visibleCustomCategoryIdsPrefsKey =
    'shot_column_settings.visible_custom_category_ids';
const _widthsPrefsKey = 'shot_column_settings.widths';

/// Which shot table columns are visible, and in what order.
///
/// Shared across the Shot List table and the Customize Columns tab: changing
/// it in either place updates the other immediately, since both read the
/// same [shotColumnSettingsProvider].
class ShotColumnSettings {
  final List<ShotColumn> order;
  final Set<ShotColumn> visible;

  /// IDs of user-defined custom categories (see `TagCategory`) whose column
  /// is currently shown. Custom columns always render after the fixed
  /// [ShotColumn] columns, in the category's own order -- they aren't part
  /// of [order] since a plain enum can't carry a dynamic id.
  final Set<String> visibleCustomCategoryIds;

  /// User-dragged column widths, keyed by column. A column absent from this
  /// map uses its built-in default width (see [widthOf]).
  final Map<ShotColumn, double> widths;

  const ShotColumnSettings({
    required this.order,
    required this.visible,
    this.visibleCustomCategoryIds = const {},
    this.widths = const {},
  });

  factory ShotColumnSettings.defaults() => ShotColumnSettings(
        order: ShotColumnMeta.defaultOrder,
        visible: ShotColumnMeta.defaults,
      );

  /// Visible columns, in the user's chosen order. This is what the table
  /// header, rows, and in-grid editor actually iterate over.
  List<ShotColumn> get visibleOrdered =>
      order.where(visible.contains).toList();

  /// On-screen width to render [column] at: the user's saved override if
  /// they've dragged its header divider, otherwise the column's default.
  double widthOf(ShotColumn column) => widths[column] ?? column.minWidth;

  ShotColumnSettings copyWith({
    List<ShotColumn>? order,
    Set<ShotColumn>? visible,
    Set<String>? visibleCustomCategoryIds,
    Map<ShotColumn, double>? widths,
  }) {
    return ShotColumnSettings(
      order: order ?? this.order,
      visible: visible ?? this.visible,
      visibleCustomCategoryIds:
          visibleCustomCategoryIds ?? this.visibleCustomCategoryIds,
      widths: widths ?? this.widths,
    );
  }
}

class ShotColumnSettingsNotifier extends StateNotifier<ShotColumnSettings> {
  ShotColumnSettingsNotifier() : super(ShotColumnSettings.defaults()) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();

    final orderNames = prefs.getStringList(_orderPrefsKey);
    final visibleNames = prefs.getStringList(_visiblePrefsKey);
    final customCategoryIds =
        prefs.getStringList(_visibleCustomCategoryIdsPrefsKey);
    final widthEntries = prefs.getStringList(_widthsPrefsKey);

    if (orderNames == null &&
        visibleNames == null &&
        widthEntries == null) return;

    // Merge saved order with any newly-added enum values so future columns
    // still show up even for users who saved settings before they existed.
    final savedOrder = (orderNames ?? const [])
        .map(_columnFromName)
        .whereType<ShotColumn>()
        .toList();
    final missing =
        ShotColumn.values.where((c) => !savedOrder.contains(c));
    final order = [...savedOrder, ...missing];

    final visible = visibleNames == null
        ? state.visible
        : visibleNames.map(_columnFromName).whereType<ShotColumn>().toSet();

    Map<ShotColumn, double>? widths;
    if (widthEntries != null) {
      widths = {};
      for (final entry in widthEntries) {
        final separator = entry.indexOf(':');
        if (separator < 0) continue;
        final column = _columnFromName(entry.substring(0, separator));
        final width = double.tryParse(entry.substring(separator + 1));
        if (column != null && width != null) widths[column] = width;
      }
    }

    state = state.copyWith(
      order: order,
      visible: visible,
      visibleCustomCategoryIds: customCategoryIds?.toSet(),
      widths: widths,
    );
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _orderPrefsKey,
      state.order.map((c) => c.name).toList(),
    );
    await prefs.setStringList(
      _visiblePrefsKey,
      state.visible.map((c) => c.name).toList(),
    );
    await prefs.setStringList(
      _visibleCustomCategoryIdsPrefsKey,
      state.visibleCustomCategoryIds.toList(),
    );
    await prefs.setStringList(
      _widthsPrefsKey,
      state.widths.entries.map((e) => '${e.key.name}:${e.value}').toList(),
    );
  }

  static ShotColumn? _columnFromName(String name) {
    for (final column in ShotColumn.values) {
      if (column.name == name) return column;
    }
    return null;
  }

  void setVisible(ShotColumn column, bool isVisible) {
    // The description column always stays on -- an all-dropdown row would
    // carry no information about what the shot actually is.
    if (!column.canHide && !isVisible) return;

    final next = {...state.visible};
    if (isVisible) {
      next.add(column);
    } else {
      next.remove(column);
    }
    state = state.copyWith(visible: next);
    _persist();
  }

  /// Shows every fixed column plus every given custom category column, for
  /// the Columns tab's "Check all" button.
  void setAllVisible(Iterable<String> customCategoryIds) {
    state = state.copyWith(
      visible: ShotColumn.values.toSet(),
      visibleCustomCategoryIds: customCategoryIds.toSet(),
    );
    _persist();
  }

  /// Shows or hides a custom category's dynamic column. Called both from
  /// the Columns tab's toggles and automatically when a category is
  /// created/deleted in the Custom Categories tab.
  void setCustomCategoryVisible(String categoryId, bool isVisible) {
    final next = {...state.visibleCustomCategoryIds};
    if (isVisible) {
      next.add(categoryId);
    } else {
      next.remove(categoryId);
    }
    state = state.copyWith(visibleCustomCategoryIds: next);
    _persist();
  }

  /// Smallest width a dragged column can shrink to -- small enough for tight
  /// columns like S.NO, but never so small its header/cell content becomes
  /// unusable.
  static const double _minColumnWidth = 40;

  /// Sets [column]'s width to [width] (clamped to a sane minimum) and
  /// persists it immediately, so a drag-resize is saved without any explicit
  /// "save" step.
  void setColumnWidth(ShotColumn column, double width) {
    final clamped = width < _minColumnWidth ? _minColumnWidth : width;
    state = state.copyWith(widths: {...state.widths, column: clamped});
    _persist();
  }

  void reorder(int oldIndex, int newIndex) {
    final order = [...state.order];
    if (newIndex > oldIndex) newIndex -= 1;
    final column = order.removeAt(oldIndex);
    order.insert(newIndex, column);
    state = state.copyWith(order: order);
    _persist();
  }

  void resetToDefaults() {
    state = ShotColumnSettings.defaults();
    _persist();
  }
}

/// App-wide shot table column preferences (visibility + order). Not tied to
/// a specific project -- the layout is a personal viewing preference.
final shotColumnSettingsProvider =
    StateNotifierProvider<ShotColumnSettingsNotifier, ShotColumnSettings>(
  (ref) => ShotColumnSettingsNotifier(),
);
