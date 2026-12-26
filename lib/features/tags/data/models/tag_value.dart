import 'package:freezed_annotation/freezed_annotation.dart';

part 'tag_value.freezed.dart';
part 'tag_value.g.dart';

/// One entry in a [TagCategory]'s master list (e.g. one cast member, one
/// location, or one value of a custom category).
@freezed
abstract class TagValue with _$TagValue {
  const factory TagValue({
    required String id,
    required String categoryId,
    required String projectId,
    required String name,
    required int orderIndex,
    required DateTime createdAt,
    required DateTime updatedAt,
  }) = _TagValue;

  factory TagValue.fromJson(Map<String, dynamic> json) =>
      _$TagValueFromJson(json);
}
