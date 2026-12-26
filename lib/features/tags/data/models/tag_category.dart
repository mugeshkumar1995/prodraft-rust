import 'package:freezed_annotation/freezed_annotation.dart';

part 'tag_category.freezed.dart';
part 'tag_category.g.dart';

/// The role a [TagCategory] plays in the shot list.
///
/// [cast] and [location] are seeded once per project and can't be deleted or
/// renamed away from their role -- they back the Shot table's built-in Cast
/// and Location fields. [custom] categories are freely created/deleted by
/// the user and back a dynamic extra column in the shot list.
enum TagCategoryKind { cast, location, custom }

/// A named master list scoped to a project (e.g. "Cast", "Location", or a
/// user-defined category like "Props"), whose values feed a dropdown in the
/// shot list.
@freezed
abstract class TagCategory with _$TagCategory {
  const factory TagCategory({
    required String id,
    required String projectId,
    required TagCategoryKind kind,
    required String name,
    @Default(true) bool allowMultiple,
    required int orderIndex,
    required DateTime createdAt,
    required DateTime updatedAt,
  }) = _TagCategory;

  factory TagCategory.fromJson(Map<String, dynamic> json) =>
      _$TagCategoryFromJson(json);
}

/// Orders categories for UI that offers "add this to a list": the built-in
/// Cast and Location come first (they back the shot table's own fields),
/// then the user's custom lists in their display order.
///
/// Kept pure and separate from the widgets so the ordering is testable and
/// stays identical everywhere the choice is offered.
List<TagCategory> orderCategoriesForTagging(List<TagCategory> categories) {
  final cast = <TagCategory>[];
  final location = <TagCategory>[];
  final custom = <TagCategory>[];
  for (final category in categories) {
    switch (category.kind) {
      case TagCategoryKind.cast:
        cast.add(category);
      case TagCategoryKind.location:
        location.add(category);
      case TagCategoryKind.custom:
        custom.add(category);
    }
  }
  custom.sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
  return [...cast, ...location, ...custom];
}
