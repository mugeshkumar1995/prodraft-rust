import 'package:flutter_test/flutter_test.dart';
import 'package:prodraft/features/tags/data/models/tag_category.dart';

TagCategory _category(
  TagCategoryKind kind,
  String name, {
  int orderIndex = 0,
}) {
  final now = DateTime(2026, 1, 1);
  return TagCategory(
    id: '$kind-$name',
    projectId: 'p1',
    kind: kind,
    name: name,
    orderIndex: orderIndex,
    createdAt: now,
    updatedAt: now,
  );
}

void main() {
  group('orderCategoriesForTagging', () {
    test('puts Cast then Location ahead of custom lists', () {
      final ordered = orderCategoriesForTagging([
        _category(TagCategoryKind.custom, 'Props', orderIndex: 0),
        _category(TagCategoryKind.location, 'Location'),
        _category(TagCategoryKind.cast, 'Cast'),
      ]);

      expect(
        ordered.map((category) => category.name),
        ['Cast', 'Location', 'Props'],
      );
    });

    test('sorts custom lists by display order, not insertion order', () {
      final ordered = orderCategoriesForTagging([
        _category(TagCategoryKind.custom, 'Vehicles', orderIndex: 3),
        _category(TagCategoryKind.custom, 'Props', orderIndex: 1),
        _category(TagCategoryKind.cast, 'Cast'),
        _category(TagCategoryKind.custom, 'Wardrobe', orderIndex: 2),
      ]);

      expect(
        ordered.map((category) => category.name),
        ['Cast', 'Props', 'Wardrobe', 'Vehicles'],
      );
    });

    test('keeps every category — nothing is dropped', () {
      final input = [
        _category(TagCategoryKind.cast, 'Cast'),
        _category(TagCategoryKind.location, 'Location'),
        _category(TagCategoryKind.custom, 'Props', orderIndex: 1),
        _category(TagCategoryKind.custom, 'Wardrobe', orderIndex: 2),
      ];
      expect(orderCategoriesForTagging(input), hasLength(input.length));
    });

    test('handles a project whose lists have not been seeded yet', () {
      expect(orderCategoriesForTagging(const []), isEmpty);
      expect(
        orderCategoriesForTagging([_category(TagCategoryKind.custom, 'Props')])
            .single
            .name,
        'Props',
      );
    });
  });
}
