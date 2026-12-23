import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:prince_masala/services/backup.dart';
import 'package:prince_masala/services/shop_records.dart';

void main() {
  test('Two phones address the same attendance day and wage period', () {
    final row = {'id': 17,'worker_id': 8,'date':'2026-12-17','period':'2026-12'};
    for (final kind in ['worker_hours','wages']) {
      expect(ShopRecords.key(kind,row),ShopRecords.key(kind,{...row,'id':18}));
      expect(ShopRecords.key(kind,row),isNot(ShopRecords.key(kind,{...row,'worker_id':9})));
    }
    expect(ShopRecords.key('worker_advances',row),
      isNot(ShopRecords.key('worker_advances',{...row,'id':18})));
  });

  test('Backup authenticates before decoding Gujarati data', () async {
    final raw = Uint8List.fromList(utf8.encode('હળદર ₹350.50'));
    const pass = 'demo test only passphrase';
    final encrypted = await ShopBackup.crypt([raw,pass,true]);
    expect(await ShopBackup.crypt([encrypted,pass,false]),orderedEquals(raw));
    encrypted[30] ^= 1;
    await expectLater(ShopBackup.crypt([encrypted,pass,false]),throwsA(anything));
  },timeout:const Timeout(Duration(minutes:3)));
}
