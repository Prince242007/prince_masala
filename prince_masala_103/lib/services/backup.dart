import '../services/workspace.dart';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cryptography/cryptography.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart' show ConflictAlgorithm;
import '../models/sale.dart';
import 'sales.dart';
import 'shop_records.dart';

class ShopBackup {
  static String get backupProject => ShopSpace.current.reviewer == null ? Firebase.app().options.projectId : '${Firebase.app().options.projectId}:${ShopSpace.current.archive}';
  // File layout: version, salt, nonce, authenticated ciphertext and tag.
  static Future<Uint8List> crypt(List<Object> args) async {
    final bytes = args[0] as Uint8List;
    final password = args[1] as String;
    final encrypt = args[2] as bool;
    final cipher = AesGcm.with256bits();
    final random = Random.secure();
    if (!encrypt && (bytes.length < 46 || bytes.first != 1)) {
      throw const FormatException('Invalid backup');
    }
    final salt = encrypt ? List<int>.generate(16, (_) => random.nextInt(256))
        : bytes.sublist(1,17);
    final secret = await Pbkdf2(macAlgorithm:Hmac.sha256(),iterations:600000,bits:256)
        .deriveKey(secretKey:SecretKey(utf8.encode(password)),nonce:salt);
    if (encrypt) {
      final box = await cipher.encrypt(bytes,secretKey:secret);
      return Uint8List.fromList([1,...salt,...box.concatenation()]);
    }
    final box = SecretBox.fromConcatenation(bytes.sublist(17), nonceLength:12,macLength:16);
    return Uint8List.fromList(await cipher.decrypt(box,secretKey:secret));
  }

  static Future<String> saveBackup(String pass) async {
    final user = Sales.uid;
    final products = await ShopSpace.collection('items')
        .get(const GetOptions(source:Source.server)).timeout(const Duration(seconds:30));
    if (products.metadata.hasPendingWrites) throw StateError('Wait for catalogue sync.');
    final snapshot = await (await Sales.db).transaction((tx) async => {
      'space':ShopSpace.current.archive,
      'project':backupProject,
      'journal':await tx.query('journal'),
      'sales':await tx.query('sales'),
      'legacy':await tx.query('daily_bill_summary'),
      'items':{for(final doc in products.docs) doc.id: {
        ...((doc.data())..remove('updatedAt')),
      }},
    });
    final data = await compute(crypt,<Object>[
      Uint8List.fromList(utf8.encode(jsonEncode(snapshot))),pass,true]);
    if (!Sales.admin || Sales.uid != user) throw StateError('Sign in again');
    final saved = await FilePicker.platform.saveFile(fileName:
      'PrinceMasala-${DateTime.now().millisecondsSinceEpoch}.pmb',bytes:data);
    return saved == null ? 'Cancelled' : 'Encrypted device backup saved';
  }

  static Future<String> restore(String pass) async {
    final user = Sales.uid;
    final picked = await FilePicker.platform.pickFiles(withData:true);
    if (picked == null) return 'Cancelled';
    final data = await compute(crypt,<Object>[picked.files.single.bytes!,pass,false]);
    final archive = jsonDecode(utf8.decode(data)) as Map<String,dynamic>;
    if (!ShopSpace.current.accepts(archive['space']) || archive['project'] != backupProject || Sales.uid != user || !Sales.admin) {
      throw StateError('Wrong project or account');
    }
    await (await Sales.db).transaction((tx) async {
      for (final r in archive['journal'] as List) {
        await ShopRecords.restoreRow(tx,r as Map);
      }
      for (final r in archive['sales'] as List) {
        final sale = Sale.fromMap(r['id'] as String,jsonDecode(r['payload'] as String)
            as Map<String,dynamic>, pending:r['pending']==1);
        await tx.insert('sales',Sales.row(sale),conflictAlgorithm:ConflictAlgorithm.ignore);
      }
      for (final r in archive['legacy'] as List) {
        await tx.insert('daily_bill_summary',{'date':r['date'],'total':r['total'],
          'bill_count':r['bill_count']},conflictAlgorithm:ConflictAlgorithm.ignore);
      }
    });
    Sales.changes.value++;
    ShopRecords.changes.value++;
    await Sales.flush(user);
    await ShopRecords.sync();
    final firestore = FirebaseFirestore.instance;
    final items = ShopSpace.collection('items');
    try {
      final existing = await items.get(const GetOptions(source:Source.server));
      final known = existing.docs.map((e)=>e.id).toSet();
      for (final e in (archive['items'] as Map<String,dynamic>).entries) {
        if (known.contains(e.key)) continue;
        await firestore.runTransaction<void>((tx) async {
          final ref = items.doc(e.key);
          if (!(await tx.get(ref)).exists) {
            tx.set(ref,{...(e.value as Map<String,dynamic>),'updatedAt':FieldValue.serverTimestamp()});
          }
        });
      }
    } catch (_) {
      return 'Local records restored. Reconnect and repeat to finish catalogue recovery.';
    }
    return 'Missing records restored. Review pending sync and conflicts.';
  }
}
