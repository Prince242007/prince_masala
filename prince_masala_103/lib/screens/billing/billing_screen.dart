import 'package:firebase_auth/firebase_auth.dart';
import '../../app/access.dart';
import 'package:flutter/material.dart';

import '../../models/bill_item.dart';
import '../../controllers/billing_controller.dart';
import '../../widgets/billing/billing_input_section.dart';
import '../../widgets/billing/bill_item_card.dart';
import '../../widgets/billing/edit_bill_item_dialog.dart';
import '../../services/billing_print_service.dart';
import '../../services/sales.dart';
import '../../models/sale.dart';

class BillingScreen extends StatefulWidget {
  const BillingScreen({super.key});

  @override
  State<BillingScreen> createState() => _BillingScreenState();
}

class _BillingScreenState extends State<BillingScreen> {
  final BillingController billingController = BillingController();
  String customerName = '';
  int draft = 0;
  bool busy = false;
  Sale? awaitingSave;

  @override
  void dispose() {
    billingController.dispose();

    super.dispose();
  }

  bool get hasBillData {
    return billingController.items.isNotEmpty || customerName.trim().isNotEmpty;
  }

  Future<bool> showCancelBillDialog() async {
    if (!hasBillData) {
      return true;
    }

    final shouldCancel = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('બિલ રદ કરવું છે?'),
          content: const Text(
            'તમે ખરેખર આ બિલ રદ કરવા માંગો છો?\n\n'
            'ઉમેરેલી વસ્તુઓ અને બિલની માહિતી દૂર થઈ જશે.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(false);
              },
              child: const Text('ના, ચાલુ રાખો'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(true);
              },
              child: const Text('હા, બિલ રદ કરો'),
            ),
          ],
        );
      },
    );

    return shouldCancel ?? false;
  }

  Future<void> handleBack() async {
    if (busy || awaitingSave != null) return;
    final shouldCancel = await showCancelBillDialog();

    if (!shouldCancel || !mounted) {
      return;
    }

    billingController.clearBill();
    customerName = '';

    if (Access.isAdmin(context)) {
      Navigator.of(context).pop();
    } else {
      await FirebaseAuth.instance.signOut();
    }
  }

  void deleteItem(int index) {
    billingController.removeItem(index);
  }

  Future<void> editItem(int index) async {
    final item = billingController.items[index];

    final BillItem? updatedItem = await showDialog<BillItem>(
      context: context,
      builder: (context) {
        return EditBillItemDialog(item: item);
      },
    );

    if (updatedItem != null) {
      billingController.updateItem(index, updatedItem);
    }
  }

  Future<void> printBill() async {
    if (billingController.items.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('પહેલા બિલમાં વસ્તુ ઉમેરો.')),
        );

      return;
    }

    if (busy) return;
    if (customerName.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ગ્રાહકનું નામ દાખલ કરો.')));
      return;
    }
    setState(() => busy = true);
    try {
      if (awaitingSave == null) {
        final sale = await Sales.prepare(customerName, billingController.items);
        if (!mounted) return;
        if (!await BillingPrintService.printBill(sale)) return;
        awaitingSave = sale;
      }
      final sale = awaitingSave!;
      await Sales.record(sale);
      if (!mounted) return;
      awaitingSave = null;
      customerName = '';
      draft++;
      billingController.clearBill();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${sale.number} • બિલ સાચવ્યું')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(awaitingSave == null ? 'Print failed: $e' : 'Printed. Retry saving before leaving.')));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) {
          return;
        }

        await handleBack();
      },
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        appBar: AppBar(
          title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('બિલિંગ'),
            ValueListenableBuilder<String>(valueListenable: Sales.status,
              builder: (_, status, child) => Text(status, style: const TextStyle(fontSize: 11))),
          ]),
          leading: IconButton(
            icon: Icon(Access.isAdmin(context) ? Icons.arrow_back : Icons.logout),
            tooltip: Access.isAdmin(context) ? 'Back' : 'Sign out',
            onPressed: handleBack,
          ),
        ),
        body: AbsorbPointer(absorbing: busy, child: AnimatedBuilder(
          animation: billingController,
          builder: (context, child) {
            return Column(
              children: [
                Expanded(
                  child: AbsorbPointer(absorbing: awaitingSave != null, child: SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: EdgeInsets.only(
                      bottom: MediaQuery.of(context).viewInsets.bottom,
                    ),
                    child: Column(
                      children: [
                        BillingInputSection(
                          key: ValueKey(draft),
                          onCustomerChanged: (name) => customerName = name.trim(),
                          onAddItem: (item, enteredCustomerName) {
                            customerName = enteredCustomerName;

                            billingController.addItem(item);
                          },
                        ),

                        const Divider(height: 1),

                        if (billingController.items.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 40),
                            child: Text(
                              'હજુ કોઈ વસ્તુ ઉમેરાઈ નથી.',
                              style: TextStyle(fontSize: 16),
                            ),
                          )
                        else
                          ListView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            padding: const EdgeInsets.all(16),
                            itemCount: billingController.items.length,
                            itemBuilder: (context, index) {
                              final item = billingController.items[index];

                              return BillItemCard(
                                itemNumber: index + 1,
                                item: item,
                                onEdit: () {
                                  editItem(index);
                                },
                                onDelete: () {
                                  deleteItem(index);
                                },
                              );
                            },
                          ),
                      ],
                    ),
                  )),
                ),

                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 16,
                  ),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    boxShadow: const [
                      BoxShadow(blurRadius: 8, offset: Offset(0, -2)),
                    ],
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'કુલ',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            '₹${billingController.total.toStringAsFixed(2)}',
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 12),

                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: ElevatedButton.icon(
                          onPressed: printBill,
                          icon: const Icon(Icons.print),
                          label: Text(
                            awaitingSave != null ? 'Retry save' : busy ? '…' : 'બિલ પ્રિન્ટ કરો',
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
              ],
            );
          },
        )),
      ),
    );
  }
}
