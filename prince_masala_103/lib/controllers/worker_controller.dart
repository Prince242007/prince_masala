import '../services/shop_records.dart';
import 'package:flutter/material.dart';

import '../database/app_database.dart';
import '../models/worker.dart';

class WorkerController extends ChangeNotifier {
  final List<Worker> workers = [];

  Future<void> loadWorkers() async {
    final db = await AppDatabase.instance.database;

    final data = await db.query(
      'workers',
      orderBy: 'id ASC',
    );

    workers.clear();

    for (final row in data) {
      workers.add(
        Worker(
          id: row['id'] as int,
          name: row['name'] as String,
          hourlyRate: (row['hourly_rate'] as num).toDouble(),
        ),
      );
    }

    if (!_closed) notifyListeners();
  }

  Future<void> addWorker(Worker worker) async {


    await ShopRecords.insert(
      'workers',
      {
        'name': worker.name,
        'hourly_rate': worker.hourlyRate,
      },
    );

    await loadWorkers();
  }

  Future<void> updateWorker(
    int index,
    Worker updatedWorker,
  ) async {
    final oldWorker = workers[index];

    if (oldWorker.id == null) {
      return;
    }



    await ShopRecords.change('workers', oldWorker.id!, {
        'name': updatedWorker.name,
        'hourly_rate': updatedWorker.hourlyRate,
      });

    await loadWorkers();
  }

  Future<void> deleteWorker(int index) async {
    final worker = workers[index];

    if (worker.id == null) {
      return;
    }



    await ShopRecords.change('workers', worker.id!, null);

    await loadWorkers();
  }
  bool _closed = false;
  @override
  void dispose() {
    _closed = true;
    super.dispose();
  }
}