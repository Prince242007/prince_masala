import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'edit_item_screen.dart';
import '../../controllers/item_controller.dart';
import '../../models/item.dart';
import 'add_item_screen.dart';

class ItemManagementScreen extends StatefulWidget {
  const ItemManagementScreen({super.key});

  @override
  State<ItemManagementScreen> createState() => _ItemManagementScreenState();
}

class _ItemManagementScreenState extends State<ItemManagementScreen> {
  final ItemController itemController = ItemController();

  @override
  void initState() {
    super.initState();

    itemController.loadItems();
  }

  @override
  void dispose() {
    itemController.dispose();
    super.dispose();
  }

  bool importing = false;
  Future<void> save(Future<void> Function() action) async {
    if (!mounted) return;
    try {
      await action();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Save failed. Check the catalogue and your access.')));
    }
  }

  Future<void> importCatalogue() async {
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Import 277 products?'),
      content: const Text('Upload the original Gujarati names, search names and prices to this shop. Use one online device.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Import')),
      ],
    ));
    if (!mounted || ok != true) return;
    setState(() => importing = true);
    await save(itemController.importInitialCatalogue);
    if (mounted) setState(() => importing = false);
  }

  Future<void> editItem(int index) async {
    final item = itemController.items[index];

    final Item? updatedItem = await Navigator.of(context).push<Item>(
      MaterialPageRoute(builder: (context) => EditItemScreen(item: item)),
    );

    if (updatedItem != null) {
      await save(() => itemController.updateItem(item, updatedItem));
    }
  }

  Future<void> deleteItem(int index) async {
    final item = itemController.items[index];

    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('વસ્તુ કાઢી નાખવી છે?'),
          content: Text('શું તમે "${item.gujaratiName}" કાઢી નાખવા માંગો છો?'),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop(false);
              },
              child: const Text('રદ કરો'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(context).pop(true);
              },
              child: const Text('કાઢી નાખો'),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      await save(() => itemController.deleteItem(item));
    }
  }

  Future<void> addItem() async {
    final Item? newItem = await Navigator.of(context).push<Item>(
      MaterialPageRoute(builder: (context) => const AddItemScreen()),
    );

    if (newItem != null) {
      await save(() => itemController.addItem(newItem));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: ListenableBuilder(listenable: itemController,
        builder: (_, child) => Column(crossAxisAlignment: CrossAxisAlignment.start,
          children: [const Text('વસ્તુ વ્યવસ્થાપન'),
            Text(itemController.status, style: const TextStyle(fontSize: 12))]))),
      body: AnimatedBuilder(
        animation: itemController,
        builder: (context, child) {
          if (kDebugMode && (importing || itemController.confirmedEmpty)) {
            return Center(child: FilledButton(onPressed: importing ? null : importCatalogue,
              child: Text(importing ? 'Importing…' : 'Import 277 products')));
          }
          if (itemController.items.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.inventory_2_outlined, size: 60),

                    const SizedBox(height: 12),

                    const Text(
                      'હજુ કોઈ વસ્તુ ઉમેરાઈ નથી.',
                      style: TextStyle(fontSize: 16),
                    ),

                    const SizedBox(height: 20),

                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton.icon(
                        onPressed: addItem,
                        icon: const Icon(Icons.add),
                        label: const Text(
                          'વસ્તુ ઉમેરો',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: itemController.items.length,
            itemBuilder: (context, index) {
              final item = itemController.items[index];

              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: CircleAvatar(child: Text('${index + 1}')),
                  title: Text(
                    item.gujaratiName,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    '${item.searchName} • ₹${item.price.toStringAsFixed(2)}',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.edit),
                        tooltip: 'સુધારો',
                        onPressed: () {
                          editItem(index);
                        },
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline),
                        tooltip: 'કાઢી નાખો',
                        onPressed: () {
                          deleteItem(index);
                        },
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: addItem,
        icon: const Icon(Icons.add),
        label: const Text('વસ્તુ ઉમેરો'),
      ),
    );
  }
}
