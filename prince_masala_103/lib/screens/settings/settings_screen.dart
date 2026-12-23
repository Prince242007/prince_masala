import '../../app/privacy.dart';
import '../../services/shop_records.dart';
import 'records_screen.dart';
import 'package:flutter/material.dart';

import 'item_management_screen.dart';
import 'monthly_business_summary_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('સેટિંગ્સ'),
      ),

      body: ListView(
        padding: const EdgeInsets.all(16),

        children: [
          Card(child: ListTile(leading: const Icon(Icons.cloud_sync_outlined),
            title: const Text('સિંક અને બેકઅપ • Sync & backup'),
            subtitle: ValueListenableBuilder<String>(valueListenable: ShopRecords.status,
              builder: (_, value, child) => Text(value)),
            onTap: () => Navigator.push(context,MaterialPageRoute(
              builder: (_) => const RecordsScreen())))),
          ListTile(leading: const Icon(Icons.payments_outlined), title: const Text('પગારની ચુકવણી • Salary payments'),
            onTap: () => showPaid(context,true)),
          const PrivacyButton(),
          // Item Management
          Card(
            child: ListTile(
              leading: const Icon(
                Icons.inventory_2_outlined,
              ),

              title: const Text(
                'વસ્તુ વ્યવસ્થાપન',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),

              subtitle: const Text(
                'વસ્તુ ઉમેરો, સુધારો અથવા કાઢી નાખો',
              ),

              trailing: const Icon(
                Icons.arrow_forward_ios,
                size: 18,
              ),

              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (context) =>
                        const ItemManagementScreen(),
                  ),
                );
              },
            ),
          ),

          const SizedBox(height: 12),

          // Monthly Business Summary
          Card(
            child: ListTile(
              leading: const Icon(
                Icons.bar_chart_outlined,
              ),

              title: const Text(
                'માસિક વેપાર સારાંશ',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),

              subtitle: const Text(
                'મહિના પ્રમાણે બિલ અને વેચાણ જુઓ',
              ),

              trailing: const Icon(
                Icons.arrow_forward_ios,
                size: 18,
              ),

              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (context) =>
                        const MonthlyBusinessSummaryScreen(),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}