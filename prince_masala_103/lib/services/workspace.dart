import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';

class ShopSpace {
  final String? reviewer;
  const ShopSpace.shop() : reviewer = null;
  ShopSpace.demo(String uid) : reviewer = uid {
    if (!RegExp(r'^[a-zA-Z0-9_-]{1,128}$').hasMatch(uid)) {
      throw ArgumentError('Invalid reviewer ID');
    }
  }
  String get archive => reviewer == null ? 'shop' : 'demo/$reviewer';
  String get database => reviewer == null ? 'prince_masala.db' :
      'demo_${utf8.encode(reviewer!).map((n)=>n.toRadixString(16).padLeft(2,"0")).join()}.db';
  String path(String name) {
    if (!const {'items','bills','shopRecords'}.contains(name)) {
      throw ArgumentError('Unknown shop collection');
    }
    return reviewer == null ? name : 'reviewSpaces/$reviewer/$name';
  }
  bool accepts(Object? value) => (value ?? 'shop') == archive;

  // Keep all delayed callbacks and database handles in one immutable domain.
  static ShopSpace? _bound;
  static ShopSpace get current => _bound ?? (throw StateError('No shop session'));
  static bool bind(ShopSpace space) {
    _bound ??= space;
    return current.archive == space.archive;
  }
  static CollectionReference<Map<String,dynamic>> collection(String name) =>
      FirebaseFirestore.instance.collection(current.path(name));

  static Future<void> seed() async {
    if (current.reviewer == null) throw StateError('Demo only');
    final items = collection('items');
    final workers = collection('shopRecords');
    await FirebaseFirestore.instance.runTransaction<void>((tx) async {
      if ((await tx.get(items.doc('demo-1'))).exists) return;
      const products = [
        ['હળદર','Turmeric',90],['જીરું','Cumin',180],['મરચું','Chilli',120]
      ];
      for (var i=0; i<products.length;i++) {
        final p=products[i];
        tx.set(items.doc('demo-${i+1}'),{'gujarati_name':p[0],'search_name':p[1],
          'price':p[2],'deleted':false,'updatedAt':FieldValue.serverTimestamp()});
      }
      for (var i=1; i<=2;i++) {
        final row={'id':i,'name':'Sample worker $i','hourly_rate':60.0+i};
        tx.set(workers.doc('workers_$i'),{'kind':'workers','rev':'1-$i',
          'body':jsonEncode({'row':row,'deleted':false})});
      }
    });
  }
}
