import '../services/workspace.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:sqflite/sqflite.dart' show Database, DatabaseExecutor, ConflictAlgorithm;
import '../database/app_database.dart';

// Local records and their upload state are committed in the same SQLite transaction.
// Revisions are random tokens. Comparing the base token detects concurrent edits
// without relying on clocks on different phones.
class ShopRecords {
  static const tables = ['workers','worker_hours','worker_advances','pending_bills','wages'];
  static final changes = ValueNotifier(0);
  static final status = ValueNotifier('Checking shop records…');
  static final _random = Random.secure();
  static int newId() => 1000000 + _random.nextInt(1 << 25) * (1 << 26) + _random.nextInt(1 << 26);
  static String token() => '${newId()}-${newId()}';
  static Future<Database> get db => AppDatabase.instance.database;
  static CollectionReference<Map<String,dynamic>> get remote =>
    ShopSpace.collection('shopRecords');
  static StreamSubscription<QuerySnapshot<Map<String,dynamic>>>? _feed;
  static int _session = 0;
  static bool _online = false;
  static bool _running = false;
  static bool _retry = false;
  static String? _owner;
  static String key(String kind, Map row) {
    if (kind == 'worker_hours') return 'hours_${row["worker_id"]}_${row["date"]}';
    if (kind == 'wages') return 'wage_${row["worker_id"]}_${row["period"]}';
    return '${kind}_${row["id"]}';
  }

  static Future<void> install(DatabaseExecutor database) async {
    await database.execute('ALTER TABLE pending_bills ADD COLUMN paid TEXT');
    await database.execute('''CREATE TABLE wages(id INTEGER PRIMARY KEY, worker_id INTEGER NOT NULL,
      period TEXT NOT NULL, name TEXT, hours REAL, rate REAL, advance REAL,
      amount REAL, paid TEXT, UNIQUE(worker_id, period))''');
    await database.execute('''CREATE TABLE journal(k TEXT PRIMARY KEY, kind TEXT NOT NULL,
      body TEXT NOT NULL, rev TEXT NOT NULL, base TEXT NOT NULL,
      dirty INTEGER NOT NULL, other TEXT)''');
    // Old SQLite auto-numbers could otherwise collide across installations.
    final ids = <int,int>{};
    var expected = 0;
    // The upgrade runs inside sqflite's transaction. Fail closed on any
    // mismatch so the previous database remains available for a retry.
    for (final table in tables) {
      final original = await database.query(table);
      expected += original.length;
      for (final old in original) {
        final id = newId();
        if (table == 'workers') ids[old['id'] as int] = id;
        final values = <String,Object?>{'id':id};
        if (old.containsKey('worker_id')) {
          values['worker_id'] = ids.putIfAbsent(old['worker_id'] as int, newId);
        }
        final changed = await database.update(table,values,where:'id=?',whereArgs:[old['id']]);
        if (changed != 1) throw StateError('Worker data migration interrupted');
        await _queue(database,table,{...old,...values},false);
      }
      final count = (await database.rawQuery('SELECT COUNT(*) AS n FROM $table')).single['n'];
      if (count != original.length) throw StateError('Unexpected record count in $table');
    }
    final queued = (await database.rawQuery('SELECT COUNT(*) AS n FROM journal WHERE dirty=1')).single['n'];
    if (queued != expected) throw StateError('Incomplete shop migration');
  }

  static Future<void> _queue(DatabaseExecutor tx,String table,Map<String,Object?> row,bool deleted) async {
    final k = key(table,row);
    final old = await tx.query('journal',where:'k=?',whereArgs:[k]);
    if (old.isNotEmpty && old.first['other'] != null) {
      throw StateError('Resolve this record in Settings first');
    }
    await tx.insert('journal',{'k':k,'kind':table,'body':jsonEncode({'row':row,'deleted':deleted}),
      'rev':token(),'base':old.isEmpty ? '' : old.first['base'],'dirty':1},
      conflictAlgorithm:ConflictAlgorithm.replace);
  }

  static Future<int> insert(String table,Map<String,Object?> values) async {
    final id = newId();
    final row = {...values,'id':id};
    if (table == 'wages' && (values['amount'] as num) <= 0) {
      throw StateError('Check payment amount');
    }
    await (await db).transaction((tx) async {
      await tx.insert(table,row);
      await _queue(tx,table,row,false);
    });
    unawaited(sync());
    return id;
  }

  static Future<void> change(String table,int id,Map<String,Object?>? values) async {
    await (await db).transaction((tx) async {
      final rows = await tx.query(table,where:'id=?',whereArgs:[id]);
      if (rows.isEmpty) throw StateError('This entry has changed. Refresh first.');
      if (table == 'pending_bills' && rows.first['paid'] != null) {
        throw StateError('Already collected');
      }
      final row = {...rows.first,...?values};
      if (values == null) {
        await tx.delete(table,where:'id=?',whereArgs:[id]);
      } else {
        await tx.update(table,values,where:'id=?',whereArgs:[id]);
      }
      await _queue(tx,table,row,values == null);
    });
    unawaited(sync());
  }

  static Future<void> _apply(DatabaseExecutor tx, String k, Map data) async {
    final kind = data['kind'] as String;
    final body = jsonDecode(data['body'] as String) as Map<String,dynamic>;
    final row = body['row'] as Map<String,dynamic>;
    if (!tables.contains(kind) || key(kind,row) != k || row['id'] is! int) {
      throw const FormatException('Invalid record');
    }
    if (body['deleted'] == true) {
      await tx.delete(kind,where:'id=?',whereArgs:[row['id']]);
    } else {
      await tx.insert(kind,row,conflictAlgorithm:ConflictAlgorithm.replace);
    }
    await tx.insert('journal',{'k':k,'kind':kind,'body':data['body'],'rev':data['rev'],
      'base':data['rev'],'dirty':0},conflictAlgorithm:ConflictAlgorithm.replace);
  }

  static Future<void> restoreRow(DatabaseExecutor tx, Map data) async {
    final k = data['k'] as String;
    if ((await tx.query('journal',where:'k=?',whereArgs:[k])).isNotEmpty) return;
    await _apply(tx,k,data);
    await tx.update('journal',{'dirty':1,'base':data['base'],'other':data['other']},
      where:'k=?',whereArgs:[k]);
  }

  static Future<void> resolve(Map row, bool local) async {
    final other = jsonDecode(row['other'] as String) as Map;
    await (await db).transaction((tx) async {
      final current = await tx.query('journal',where:'k=? AND rev=? AND other=?',
        whereArgs:[row['k'],row['rev'],row['other']]);
      if (current.isEmpty) return;
      if (local) {
        await tx.update('journal',{'base':other['rev'],'other':null,'rev':token(),'dirty':1},
          where:'k=?',whereArgs:[row['k']]);
      } else {
        await _apply(tx,row['k'] as String,other);
      }
    });
    changes.value++;
    unawaited(sync());
  }

  static void stop() {
    ++_session;
    _owner = null;
    _online = false;
    _feed?.cancel();
    _feed = null;
  }

  static void start(String uid) {
    stop();
    _owner = uid;
    status.value = 'Checking shop records…';
    final generation = _session;
    _feed = remote.snapshots(includeMetadataChanges:true).listen((snap) async {
      if (generation != _session) return;
      final reconnect = !_online && !snap.metadata.isFromCache;
      _online = !snap.metadata.isFromCache;
      try {
        final updates = reconnect ? snap.docs : snap.docChanges.where((c) => c.type != DocumentChangeType.removed &&
          !c.doc.metadata.hasPendingWrites).map((c)=>c.doc).toList();
        if (updates.isNotEmpty) {
          await (await db).transaction((tx) async {
            for (final change in updates) {
              if (change.metadata.hasPendingWrites) continue;
              final k = change.id;
              final old = await tx.query('journal',where:'k=?',whereArgs:[k]);
              final data = change.data()!;
              if (old.isNotEmpty && (old.first['dirty'] == 1 ||
                  old.first['rev'] == data['rev'] || snap.metadata.isFromCache)) continue;
              await _apply(tx,k,data);
            }
          });
          changes.value++;
        }
        await sync();
      } catch (_) { status.value = 'Shop sync error • check records'; }
    },onError:(Object e) {
      if (generation != _session) return;
      _online = false;
      _feed = null;
      status.value = e is FirebaseException
          ? 'Shop access failed • ${e.code}' : 'Shop access failed • check rules';
    });
  }

  static Future<void> sync() async {
    if (_owner == null) return;
    if (_running) {
      _retry = true;
      return;
    }
    if (_feed == null) { start(_owner!); return; }
    final generation = _session;
    _running = true;
    try {
      final database = await db;
      final queue = await database.query('journal',where:'dirty=1 AND other IS NULL');
      for (final row in queue) {
        if (!_online || generation != _session) break;
        final ref = remote.doc(row['k'] as String);
        final data = {'kind':row['kind'],'body':row['body'],'rev':row['rev']};
        final other = await FirebaseFirestore.instance.runTransaction<Map<String,dynamic>?>((tx) async {
          final current = (await tx.get(ref)).data();
          if (generation != _session) throw StateError('Signed out');
          if (current?['rev'] == row['rev']) return null;
          if (current != null && current['rev'] != row['base']) return current;
          tx.set(ref,data);
          return null;
        });
        if (other == null) {
          await database.rawUpdate('''UPDATE journal SET base=?,dirty=CASE WHEN rev=? THEN 0 ELSE 1 END
            WHERE k=? AND base=?''',[row['rev'],row['rev'],row['k'],row['base']]);
        } else {
          await database.update('journal',{'other':jsonEncode(other)},
            where:'k=? AND rev=?',whereArgs:[row['k'],row['rev']]);
        }
      }
      if (generation != _session) return;
      final left = await database.query('journal',columns:['other'],where:'dirty=1');
      final conflicts = left.where((r)=>r['other']!=null).length;
      status.value = conflicts>0 ? '$conflicts conflicts • review in Settings'
        : left.isNotEmpty ? '${left.length} pending • saved locally'
        : _online ? 'Shop records synced' : 'Shop records • offline';
    } on FirebaseException catch (e) {
      status.value = 'Shop sync pending • ${e.code}';
    } catch (_) {
      status.value = 'Shop sync pending • check access or network';
    } finally {
      _running = false;
      if (_retry) {
        _retry = false;
        if (_owner != null && _online) unawaited(sync());
      }
    }
  }
}
