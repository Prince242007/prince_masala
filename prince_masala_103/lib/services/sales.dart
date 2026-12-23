import '../services/workspace.dart';
import 'shop_records.dart';
import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import '../database/app_database.dart';
import '../models/bill_item.dart';
import '../models/sale.dart';

class Sales {
  static final changes = ValueNotifier<int>(0);
  static final status = ValueNotifier<String>('Checking bills…');
  static final _sending = <String>{};
  static CollectionReference<Map<String,dynamic>> get bills =>
      ShopSpace.collection('bills');
  static Future<Database> get db => AppDatabase.instance.database;
  static String get uid => FirebaseAuth.instance.currentUser!.uid;
  static String? failedUid;
  static String employee = '';
  static String? warning;
  static bool cached = true;
  static bool admin = false;

  static Future<Sale> prepare(String customer, List<BillItem> lines) async {
    final who = uid;
    final name = employee;
    final now = DateTime.now();
    final database = await db;
    await database.insert('shop_device', {'id': 1, 'token': bills.doc().id},
        conflictAlgorithm: ConflictAlgorithm.ignore);
    final token = (await database.query('shop_device')).first['token'] as String;
    final sale = Sale(id: bills.doc().id, customer: customer.trim(), uid: who,
      employee: name, device: token, day: dayKey(now),
      createdMs: now.millisecondsSinceEpoch, items: List.of(lines));
    if (sale.customer.isEmpty || sale.customer.length > 250 || lines.length > 500 ||
        sale.paise <= 0 || jsonEncode(sale.toMap()).length > 250000) {
      throw const FormatException('Check customer name and bill size');
    }
    return Sale.fromMap(sale.id, sale.toMap(), pending: true);
  }

  static Map<String,Object> row(Sale sale) => {
    'id': sale.id, 'day': sale.day, 'uid': sale.uid, 'amount': sale.paise,
    'payload': jsonEncode(sale.toMap()), 'pending': sale.pending ? 1 : 0,
  };

  static Future<void> record(Sale sale) async {
    await (await db).insert('sales', row(sale), conflictAlgorithm: ConflictAlgorithm.ignore);
    changes.value++;
    unawaited(flush(sale.uid));
  }

  static Future<void> flush(String who) async {
    if (FirebaseAuth.instance.currentUser?.uid != who) return;
    try {
      final database = await db;
      final queue = await database.query('sales', where: 'pending=1 AND uid=?',
        whereArgs: [who]);
      if (FirebaseAuth.instance.currentUser?.uid != who) return;
      status.value = queue.isEmpty ? (warning ?? (!admin ? 'No pending bills' : cached ? 'Saved locally • sync unconfirmed' : 'Bills synced'))
          : '${queue.length} pending • ${failedUid == who ? "check access" : "saved locally"}';
      for (final entry in queue) {
        final id = entry['id'] as String;
        if (!_sending.add(id)) continue;
        unawaited(_send(database, who, id, entry['payload'] as String));
      }
    } catch (_) {
      status.value = 'Local bill storage unavailable';
    }
  }

  static Future<void> _send(Database database, String who, String id, String data) async {
    try {
      await bills.doc(id).set(jsonDecode(data) as Map<String,dynamic>);
      await database.update('sales', {'pending': 0}, where: 'id=?', whereArgs: [id]);
      failedUid = null;
      changes.value++;
      unawaited(flush(who));
    } catch (_) {
      failedUid = who;
      if (FirebaseAuth.instance.currentUser?.uid == who) {
        status.value = 'Saved locally • upload failed, retrying';
      }
    } finally {
      _sending.remove(id);
    }
  }

  static Query<Map<String,dynamic>> month(DateTime date) => bills
    .where('day', isGreaterThanOrEqualTo: dayKey(DateTime(date.year, date.month)))
    .where('day', isLessThan: dayKey(DateTime(date.year, date.month + 1)));

  static Future<void> merge(List<DocumentSnapshot<Map<String,dynamic>>> docs) async {
    final database = await db;
    final batch = database.batch();
    var count = 0;
    for (final doc in docs) {
      if (doc.metadata.hasPendingWrites) continue;
      try {
        final sale = Sale.fromMap(doc.id, doc.data()!);
        batch.insert('sales', row(sale), conflictAlgorithm: ConflictAlgorithm.ignore);
        count++;
      } catch (_) {
        warning = 'Unrecognised bill • check records';
      }
    }
    if (count > 0) {
      await batch.commit(noResult: true);
      changes.value++;
    }
  }

  static Future<List<Sale>> history(DateTime month) async {
    final rows = await (await db).query('sales', where: 'day >= ? AND day < ?',
      whereArgs: [dayKey(DateTime(month.year, month.month)),
        dayKey(DateTime(month.year, month.month + 1))]);
    return rows.map((r) => Sale.fromMap(r['id'] as String,
        jsonDecode(r['payload'] as String) as Map<String,dynamic>,
        pending: r['pending'] == 1)).toList()
      ..sort((a,b) => b.createdMs.compareTo(a.createdMs));
  }
}

class SalesSession extends StatefulWidget {
  final String uid, name;
  final bool admin;
  final Widget child;
  const SalesSession({super.key, required this.uid, required this.name,
    required this.admin, required this.child});
  @override
  State<SalesSession> createState() => _SalesSessionState();
}

class _SalesSessionState extends State<SalesSession> {
  StreamSubscription<QuerySnapshot<Map<String,dynamic>>>? feed;
  Timer? timer;
  String day = '';
  @override
  void initState() {
    super.initState();
    if (widget.admin) ShopRecords.start(widget.uid);
    Sales.admin = widget.admin;
    Sales.cached = true;
    Sales.warning = null;
    tick();
    timer = Timer.periodic(const Duration(seconds: 30), (_) => tick());
  }
  void tick() {
    final now = DateTime.now();
    if (day != dayKey(now)) {
      day = dayKey(now);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Sales.changes.value++;
      });
    }
    if (widget.admin && (feed == null || watchedMonth != day.substring(0,7))) {
      watchedMonth = day.substring(0,7);
      feed?.cancel();
      feed = Sales.month(now).snapshots(includeMetadataChanges: true).listen((snap) async {
        if (!mounted) return;
        Sales.cached = snap.metadata.isFromCache;
        if (!Sales.cached) Sales.warning = null;
        try {
          await Sales.merge([for (final change in snap.docChanges)
            if (change.type == DocumentChangeType.added && change.doc != null)
              change.doc!]);
          if (mounted) await Sales.flush(widget.uid);
        } catch (_) {
          Sales.status.value = 'Could not refresh bill history';
        }
      }, onError: (Object error) {
        if (!mounted) return;
        Sales.warning = 'History unavailable • check rules';
        feed = null;
      });
    }
    if (widget.admin) unawaited(ShopRecords.sync());
    unawaited(Sales.flush(widget.uid));
  }
  String watchedMonth = '';
  @override
  void dispose() {
    feed?.cancel();
    if (widget.admin) ShopRecords.stop();
    timer?.cancel();
    super.dispose();
  }
  @override
  Widget build(BuildContext context) {
    Sales.employee = widget.name;
    return widget.child;
  }
}
