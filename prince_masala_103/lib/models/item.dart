class Item {
  final int? id;
  final String? docId;
  final String gujaratiName;
  final String searchName;
  final double price;

  Item({
    this.id,
    this.docId,
    required this.gujaratiName,
    required this.searchName,
    required this.price,
  });
}