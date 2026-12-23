import 'package:flutter_test/flutter_test.dart';
import 'package:prince_masala/data/sample_items.dart';

void main() {
  test('Initial catalogue has stable IDs and valid prices', () {
    expect(sampleItems.length, 277);
    expect(sampleItems.map((i) => i.id).toSet(), {for (var i=1; i<=277; i++) i});
    for (final item in sampleItems) {
      expect(item.price.isFinite && item.price > 0, isTrue);
      expect(item.searchName.trim(), isNotEmpty);
      expect(item.gujaratiName.trim(), isNotEmpty);
    }
  });
}
