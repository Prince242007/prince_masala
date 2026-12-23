import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../models/sale.dart';
import '../../services/billing_print_service.dart';
import '../../services/sales.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  DateTime month = DateTime.now();
  List<Sale> records = [];
  String query = '';
  String? day;
  String? note;
  int generation = 0;

  @override
  void initState() {
    super.initState();
    Sales.changes.addListener(load);
    load();
  }

  @override
  void dispose() {
    Sales.changes.removeListener(load);
    super.dispose();
  }

  Future<void> load() async {
    final id = ++generation;
    final list = await Sales.history(month);
    if (mounted && id == generation) setState(() => records = list);
  }

  Future<void> select(int offset) async {
    final target = DateTime(month.year, month.month + offset);
    setState(() {
      month = target;
      day = null;
      records = [];
      note = 'Checking online…';
    });
    await load();
    try {
      final result = await Sales.month(target).get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 15));
      if (!mounted || month != target) return;
      await Sales.merge(result.docs);
      if (mounted && month == target) setState(() => note = Sales.warning);
    } catch (_) {
      if (mounted && month == target) setState(() => note = 'Showing saved bills only • refresh when online');
    }
  }

  Future<void> details(Sale sale) => showModalBottomSheet<void>(
    context: context, isScrollControlled: true, useSafeArea: true,
    builder: (ctx) => SafeArea(child: SizedBox(height: MediaQuery.sizeOf(ctx).height * .78,
      child: Column(children: [
        ListTile(title: Text(sale.number), subtitle: Text(
          '${sale.customer} • ${sale.day}\n${sale.employee} • Device ${sale.device.substring(0, 6)}'),
          trailing: IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(ctx))),
        const Divider(),
        Expanded(child: ListView(children: [
          for (final item in sale.items) ListTile(title: Text(item.gujaratiName),
            subtitle: Text('${item.quantity} × ₹${item.price.toStringAsFixed(2)}'),
            trailing: Text('₹${item.amount.toStringAsFixed(2)}')),
        ])),
        ListTile(title: Text('કુલ  ₹${sale.total.toStringAsFixed(2)}'),
          trailing: FilledButton.icon(icon: const Icon(Icons.print), label: const Text('Reprint'),
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await BillingPrintService.printBill(sale);
              } catch (_) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Could not print this bill')));
              }
            })),
      ]))),
  );

  @override
  Widget build(BuildContext context) {
    final matches = records.where((sale) => (day == null || sale.day == day) &&
      [sale.customer, sale.number, sale.employee, sale.day, sale.id]
        .any((field) => field.toLowerCase().contains(query))).toList();
    final total = matches.fold<int>(0, (sum, sale) => sum + sale.paise);
    final today = DateTime.now();
    return Scaffold(
      appBar: AppBar(title: const Text('બિલ ઇતિહાસ'), actions: [
        IconButton(tooltip: 'Refresh month', onPressed: () => select(0), icon: const Icon(Icons.refresh)),
      ]),
      body: SafeArea(child: Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(onPressed: () => select(-1), icon: const Icon(Icons.chevron_left)),
          TextButton.icon(icon: const Icon(Icons.calendar_today), label: Text(day ?? dayKey(month).substring(0,7)),
            onPressed: () async {
              final last = DateTime(month.year, month.month + 1, 0);
              final selected = await showDatePicker(context: context, initialDate: month,
                firstDate: DateTime(month.year, month.month), lastDate: last);
              if (mounted && selected != null) setState(() => day = dayKey(selected));
            }),
          if (day != null) IconButton(onPressed: () => setState(() => day = null), icon: const Icon(Icons.clear)),
          IconButton(onPressed: DateTime(month.year, month.month + 1).isAfter(today)
              ? null : () => select(1), icon: const Icon(Icons.chevron_right)),
        ]),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(decoration: const InputDecoration(
            hintText: 'Customer, bill number or staff', prefixIcon: Icon(Icons.search)),
            onChanged: (v) => setState(() => query = v.trim().toLowerCase()))),
        ListTile(title: Text('${matches.length} bills • ₹${(total / 100).toStringAsFixed(2)}'),
          subtitle: ValueListenableBuilder<String>(valueListenable: Sales.status,
            builder: (_, value, child) => Text(note ?? value))),
        Expanded(child: matches.isEmpty ? const Center(child: Text('No matching bills on this device'))
          : ListView.builder(itemCount: matches.length, itemBuilder: (_, index) {
              final sale = matches[index];
              final time = TimeOfDay.fromDateTime(DateTime.fromMillisecondsSinceEpoch(sale.createdMs));
              return ListTile(title: Text(sale.customer), isThreeLine: true,
                subtitle: Text('${sale.number}\n${sale.day} • ${time.format(context)} • ${sale.employee}'),
                trailing: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('₹${sale.total.toStringAsFixed(2)}'),
                  if (sale.pending) const Text('Pending sync'),
                ]), onTap: () => details(sale));
            })),
      ])),
    );
  }
}
