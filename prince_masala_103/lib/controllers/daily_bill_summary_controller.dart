import 'package:flutter/material.dart';

import '../database/app_database.dart';

class DailyBillSummaryController extends ChangeNotifier {
  double todayTotal = 0.0;
  int todayBillCount = 0;

  String get today {
    final now = DateTime.now();

    return '${now.year}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
  }

  Future<void> loadTodayTotal() async {
    final values = (await getCurrentMonthSummary())[today];
    todayTotal = values?['total'] ?? 0.0;
    todayBillCount = values?['bill_count'] ?? 0;
  }

  Future<Map<String, Map<String, dynamic>>> getCurrentMonthSummary() async {
    final db = await AppDatabase.instance.database;

    final now = DateTime.now();

    final monthStart = '${now.year}-${now.month.toString().padLeft(2, '0')}-01';

    final nextMonth = DateTime(now.year, now.month + 1, 1);

    final nextMonthStart =
        '${nextMonth.year}-'
        '${nextMonth.month.toString().padLeft(2, '0')}-01';

    final data = await db.query(
      'daily_bill_summary',
      where: 'date >= ? AND date < ?',
      whereArgs: [monthStart, nextMonthStart],
      orderBy: 'date ASC',
    );

    final Map<String, Map<String, dynamic>> summary = {};

    for (final row in data) {
      final date = row['date'] as String;

      summary[date] = {
        'total': (row['total'] as num).toDouble(),
        'bill_count': (row['bill_count'] as num?)?.toInt() ?? 0,
      };
    }

    final rows = await db.rawQuery('''
      SELECT day, SUM(amount) AS paise, COUNT(*) AS n FROM sales
      WHERE day >= ? AND day < ? GROUP BY day
    ''', [monthStart, nextMonthStart]);
    for (final row in rows) {
      final key = row['day'] as String;
      final old = summary[key];
      summary[key] = {
        'total': (old?['total'] ?? 0.0) + (row['paise'] as int) / 100,
        'bill_count': (old?['bill_count'] ?? 0) + (row['n'] as int),
      };
    }
    return summary;
  }
}
