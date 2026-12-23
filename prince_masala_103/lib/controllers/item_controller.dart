import '../services/workspace.dart';
import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../data/sample_items.dart';
import '../models/item.dart';

class ItemController extends ChangeNotifier {
  final items = <Item>[];
  final _collection = ShopSpace.collection('items');
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _listener;
  bool confirmedEmpty = false;
  String status = 'Loading products…';
  bool _closed = false;

  void loadItems() {
    _listener ??= _collection.snapshots(includeMetadataChanges: true).listen((snap) {
      if (_closed) return;
      confirmedEmpty = snap.docs.isEmpty && !snap.metadata.isFromCache &&
          !snap.metadata.hasPendingWrites;
      try {
        final rows = snap.docs.where((d) => d.data()['deleted'] != true).map((d) {
          final data = d.data();
          return Item(docId: d.id, id: data['id'] as int?,
            gujaratiName: data['gujarati_name'] as String,
            searchName: data['search_name'] as String,
            price: (data['price'] as num).toDouble());
        }).toList();
        items..clear()..addAll(rows);
        status = snap.metadata.hasPendingWrites ? 'Changes pending'
          : snap.metadata.isFromCache ? 'Saved prices • sync unconfirmed'
          : '${items.length} products synced';
      } catch (_) {
        status = 'Invalid product data. Check Firestore.';
      }
      notifyListeners();
    }, onError: (Object error) {
      if (_closed) return;
      items.clear();
      confirmedEmpty = false;
      status = 'Catalogue access failed';
      notifyListeners();
    });
  }

  Map<String,dynamic> _fields(Item item) {
    if (!item.price.isFinite || item.price <= 0) throw ArgumentError('Price');
    return {'gujarati_name': item.gujaratiName, 'search_name': item.searchName,
      'price': item.price, 'updatedAt': FieldValue.serverTimestamp()};
  }

  Future<void> addItem(Item item) async =>
      _collection.doc().set({..._fields(item), 'deleted': false});
  Future<void> updateItem(Item original, Item updated) async =>
      _collection.doc(original.docId!).update(_fields(updated));
  Future<void> deleteItem(Item original) async =>
      _collection.doc(original.docId!).update({
        'deleted': true, 'updatedAt': FieldValue.serverTimestamp()});

  Future<void> importInitialCatalogue() async {
    if (!kDebugMode || !confirmedEmpty) throw StateError('Import unavailable');
    final existing = await _collection.limit(1).get(const GetOptions(source: Source.server));
    if (existing.docs.isNotEmpty) throw StateError('Already populated');
    await FirebaseFirestore.instance.runTransaction((tx) async {
      final first = await tx.get(_collection.doc('seed-001'));
      if (first.exists) throw StateError('Already imported');
      for (final item in sampleItems) {
        final key = item.id!.toString().padLeft(3, '0');
        tx.set(_collection.doc('seed-$key'), {
          ..._fields(item), 'id': item.id, 'deleted': false,
        });
      }
    });
  }

  @override
  void dispose() {
    _closed = true;
    _listener?.cancel();
    super.dispose();
  }
}
