import 'package:freezed_annotation/freezed_annotation.dart';

part 'option_value.freezed.dart';
part 'option_value.g.dart';

/// Which shot dropdown field an [OptionValue] belongs to.
enum OptionField {
  status,
  shotSize,
  shotType,
  movement,
}

/// One selectable entry in a shot dropdown's master list (Status, Shot
/// Size, Shot Type, or Movement).
///
/// [key] is what gets persisted on the [Shot] row (matching the original
/// enum's `.name` for built-in values). [isBuiltIn] entries ship with the
/// app and can be renamed/reordered but not deleted.
@freezed
abstract class OptionValue with _$OptionValue {
  const factory OptionValue({
    required String id,
    required OptionField field,
    required String projectId,
    required String key,
    required String label,
    int? colorValue,
    required bool isBuiltIn,
    required int orderIndex,
    required DateTime createdAt,
    required DateTime updatedAt,
  }) = _OptionValue;

  factory OptionValue.fromJson(Map<String, dynamic> json) =>
      _$OptionValueFromJson(json);
}

/// Fallback color for a key that no longer matches any [OptionValue] (e.g.
/// a custom value was deleted after a shot selected it) -- grey, matching
/// the old enums' own "unknown/other" color.
const _fallbackColorValue = 0xFF9E9E9E;

/// Bundles a project's four dropdown-field option lists together, so
/// exporters and other non-widget code that needs to resolve every field on
/// a shot don't have to thread four separate lists through their call
/// chains individually.
class ShotOptionLookups {
  final List<OptionValue> shotSize;
  final List<OptionValue> shotType;
  final List<OptionValue> movement;
  final List<OptionValue> status;

  const ShotOptionLookups({
    required this.shotSize,
    required this.shotType,
    required this.movement,
    required this.status,
  });
}

extension OptionValueListLookup on List<OptionValue> {
  /// The matching entry for [key], or null if it's been deleted.
  OptionValue? forKey(String key) {
    for (final value in this) {
      if (value.key == key) return value;
    }
    return null;
  }

  /// Display label for [key]: the matching entry's label, or the raw key
  /// itself if that entry was deleted.
  String labelFor(String key) => forKey(key)?.label ?? key;

  /// Display color for [key]: the matching entry's color, or a neutral grey
  /// if unset or the entry was deleted.
  int colorFor(String key) => forKey(key)?.colorValue ?? _fallbackColorValue;
}
