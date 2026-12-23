import 'bill_item.dart';

String dayKey(DateTime time) => time.toIso8601String().substring(0, 10);

class Sale {
  final String id, customer, uid, employee, device, day;
  final int createdMs;
  final List<BillItem> items;
  final bool pending;

  Sale({required this.id, required this.customer, required this.uid,
    required this.employee, required this.device, required this.day,
    required this.createdMs, required this.items, this.pending = true});

  DateTime get date => DateTime.parse(day);
  String get number => 'PM-${day.replaceAll('-', '')}-${id.substring(0, 10)}';
  int get paise => items.fold<int>(0, (sum, row) =>
      sum + (row.price * 100).round() * row.quantity);
  double get total => paise / 100;

  Map<String, dynamic> toMap() => {
    'customer': customer, 'uid': uid, 'employee': employee, 'device': device,
    'day': day, 'createdMs': createdMs, 'totalPaise': paise,
    'items': [for (final i in items) {
      'name': i.gujaratiName, 'search': i.englishSearchName,
      'qty': i.quantity, 'ratePaise': (i.price * 100).round(),
    }],
  };

  factory Sale.fromMap(String id, Map<String, dynamic> map, {bool pending = false}) {
    final sale = Sale(id: id, customer: map['customer'] as String,
      uid: map['uid'] as String, employee: map['employee'] as String,
      device: map['device'] as String, day: map['day'] as String,
      createdMs: map['createdMs'] as int, pending: pending,
      items: [for (final row in map['items'] as List) BillItem(
        gujaratiName: row['name'] as String, englishSearchName: row['search'] as String,
        quantity: row['qty'] as int, price: (row['ratePaise'] as int) / 100,
      )]);
    if (sale.items.isEmpty || sale.items.any((i) => i.quantity <= 0 || i.price <= 0) ||
        sale.paise != map['totalPaise'] || dayKey(sale.date) != sale.day || id.length < 10 || sale.device.length != 20) {
      throw const FormatException('Invalid bill');
    }
    return sale;
  }
}
