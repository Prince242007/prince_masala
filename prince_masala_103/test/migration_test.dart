import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:prince_masala/services/shop_records.dart';

void main() {
  test('Version 13 to 14 preserves three workers and linked payments', () async {
    sqfliteFfiInit();
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    addTearDown(db.close);
    for (final sql in <String>[
      "CREATE TABLE items ( id INTEGER PRIMARY KEY AUTOINCREMENT, gujarati_name TEXT NOT NULL, search_name TEXT NOT NULL, price REAL NOT NULL )",
      "CREATE TABLE workers ( id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, hourly_rate REAL NOT NULL )",
      "CREATE TABLE worker_hours ( id INTEGER PRIMARY KEY AUTOINCREMENT, worker_id INTEGER NOT NULL, date TEXT NOT NULL, hours REAL NOT NULL, UNIQUE(worker_id, date) )",
      "CREATE TABLE pending_bills ( id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT NOT NULL, customer_name TEXT NOT NULL, price REAL NOT NULL )",
      "CREATE TABLE daily_bill_summary ( id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT NOT NULL UNIQUE, total REAL NOT NULL, bill_count INTEGER NOT NULL DEFAULT 0 )",
      "CREATE TABLE worker_advances ( id INTEGER PRIMARY KEY AUTOINCREMENT, worker_id INTEGER NOT NULL, date TEXT NOT NULL, reason TEXT NOT NULL, amount REAL NOT NULL )",
      "CREATE TABLE IF NOT EXISTS sales ( id TEXT PRIMARY KEY, day TEXT NOT NULL, uid TEXT NOT NULL, amount INTEGER NOT NULL, payload TEXT NOT NULL, pending INTEGER NOT NULL )",
    ]) {
      await db.execute(sql);
    }
    for (final id in [1, 3, 8]) {
      await db.insert('workers',{'id':id,'name':'નામ $id','hourly_rate':id*11.5});
      await db.insert('worker_hours',{'worker_id':id,'hours':id.toDouble(),'date':'2026-12-17'});
      await db.insert('worker_advances',{'worker_id':id,'reason':'test','amount':id*100,'date':'2026-12-16'});
    }
    await db.insert('pending_bills',{'customer_name':'Demo','price':20.75,'date':'17/12/2026'});
    await db.insert('sales',{'id':'s','uid':'u','payload':'{}','pending':1,'day':'2026-12-17','amount':123});
    await db.execute('PRAGMA user_version=13');
    // onUpgrade runs in a transaction on Android.
    await db.transaction((tx) async {
      await ShopRecords.install(tx);
      await tx.execute('PRAGMA user_version=14');
    });
    final linked = await db.rawQuery('SELECT w.name,w.hourly_rate,h.hours,a.amount FROM workers w '
      'JOIN worker_hours h ON h.worker_id=w.id JOIN worker_advances a ON a.worker_id=w.id ORDER BY h.hours');
    expect(linked.length,3);
    for (final r in linked) {
      final n=(r['hours'] as num).toInt();
      expect(r['name'],'નામ $n');
      expect(r['hourly_rate'],n*11.5);
      expect(r['amount'],n*100);
    }
    expect((await db.query('sales')).single['amount'],123);
    expect((await db.query('pending_bills')).single['paid'],isNull);
    final queued=await db.query('journal',where:'dirty=1');
    expect(queued.length,10);
    for(final entry in queued) {
      final row=jsonDecode(entry['body'] as String)['row'] as Map;
      expect(entry['k'],ShopRecords.key(entry['kind'] as String,row));
    }
  });
}
