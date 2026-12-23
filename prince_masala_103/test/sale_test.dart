import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:prince_masala/models/bill_item.dart';
import 'package:prince_masala/models/sale.dart';

void main() {
  final line = BillItem(gujaratiName: 'હળદર', englishSearchName: 'haldar',
      quantity: 2, price: 175.25);
  final sale = Sale(id: 'abc12345678901234567', customer: 'Test', uid: 'uid',
    employee: 'Admin', device: '01234567890123456789', day: '2026-12-16',
    createdMs: 1797408000000, items: [line]);
  test('Reprint keeps original name, price, number and amount', () {
    final payload = jsonEncode(sale.toMap());
    line.price = 200;
    final copy = Sale.fromMap(sale.id, jsonDecode(payload) as Map<String,dynamic>);
    expect(copy.number, 'PM-20261216-abc1234567');
    expect(copy.items.single.gujaratiName, 'હળદર');
    expect(copy.paise, 35050);
    expect(copy.total, 350.50);
  });
  test('Reject inconsistent imported totals', () {
    expect(() => Sale.fromMap(sale.id, {...sale.toMap(), 'totalPaise': 1}),
        throwsFormatException);
  });
}
