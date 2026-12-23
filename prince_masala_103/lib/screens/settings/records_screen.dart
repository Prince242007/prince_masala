import 'dart:convert';
import 'package:flutter/material.dart';
import '../../services/shop_records.dart';
import '../../services/sales.dart';
import '../../services/backup.dart';

Future<void> showPaid(BuildContext context,bool wages) async {
  final records = await (await ShopRecords.db).query(wages ? 'wages':'pending_bills',
    where:'paid IS NOT NULL',orderBy:'paid DESC');
  if (!context.mounted) return;
  await Navigator.push(context,MaterialPageRoute<void>(builder: (_) => Scaffold(
    appBar:AppBar(title:Text(wages ? 'Salary payments':'Collected payments')),
    body:records.isEmpty ? const Center(child:Text('No payments yet')) :
      ListView.builder(itemCount:records.length,itemBuilder:(_,i) {
        final row=records[i];
        final amount = (row[wages?'amount':'price'] as num).toStringAsFixed(2);
        return ListTile(title:Text('${row[wages?"name":"customer_name"]} • ₹$amount'),
          subtitle:Text('Paid ${row["paid"].toString().substring(0,10)} • ${row[wages?"period":"date"]}'));
      }))));
}

Future<void> recordSalary(BuildContext context,int id,String name,double hours,
    double rate,double advance) async {
  final period = DateTime.now().toIso8601String().substring(0,7);
  final amount = (hours*rate*100-advance*100).round()/100;
  final ok = await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
    title:const Text('Record completed payment?'),
    content:Text('$name • $period\n₹${amount.toStringAsFixed(2)}\nOnly confirm after paying. One record per month.'),
    actions:[
      TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),
      FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Paid')),
    ]));
  if (ok!=true || !context.mounted) return;
  String message;
  try {
    final db = await ShopRecords.db;
    final rows = await db.rawQuery('''SELECT name,hourly_rate,
      (SELECT COALESCE(SUM(hours),0) FROM worker_hours WHERE worker_id=? AND date LIKE ?) AS hours,
      (SELECT COALESCE(SUM(amount),0) FROM worker_advances WHERE worker_id=? AND date LIKE ?) AS advance
      FROM workers WHERE id=?''',[id,'$period%',id,'$period%',id]);
    final r = rows.single;
    if (r['hours']!=hours || r['advance']!=advance || r['hourly_rate']!=rate || r['name']!=name) {
      throw StateError('Reopen worker details');
    }
    await ShopRecords.insert('wages',{'worker_id':id,'period':period,'name':name,
      'hours':hours,'rate':rate,'advance':advance,'amount':amount,'paid':DateTime.now().toIso8601String()});
    message = 'Payment recorded';
  } catch (_) {message = 'Check existing payments and refresh the salary before retrying.';}
  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(message)));
}

class RecordsScreen extends StatefulWidget {
  const RecordsScreen({super.key});
  @override
  State<RecordsScreen> createState() => _RecordsScreenState();
}

class _RecordsScreenState extends State<RecordsScreen> {
  bool busy = false;
  List<Map<String,Object?>> conflicts = [];
  @override
  void initState() {
    super.initState();
    ShopRecords.status.addListener(refresh);
    refresh();
  }
  @override
  void dispose() {
    ShopRecords.status.removeListener(refresh);
    super.dispose();
  }
  Future<void> refresh() async {
    final list = await (await ShopRecords.db).query('journal',where:'other IS NOT NULL');
    if(mounted) setState(()=>conflicts=list);
  }
  Future<void> archive(bool restore) async {
    final field = TextEditingController();
    final pass = await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(
      title:Text(restore?'Restore missing records':'Encrypt backup'),
      content:TextField(controller:field,obscureText:true,
        decoration:const InputDecoration(labelText:'Passphrase • 12+ characters')),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),
        FilledButton(onPressed:(){
          if(field.text.trim().length>=12) Navigator.pop(ctx,field.text);
        },child:const Text('Choose file')),
      ]));
    if(pass==null || !mounted) return;
    setState(()=>busy=true);
    String msg;
    try {
      msg=restore ? await ShopBackup.restore(pass) : await ShopBackup.saveBackup(pass);
    } catch (_) {msg=restore ? 'Check the passphrase, file and connection.' : 'Backup failed. Check internet and storage.';}
    if (!mounted) return;
    setState(()=>busy=false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(msg)));
    await refresh();
  }
  Future<void> resolve(Map row) async {
    final other=jsonDecode(row['other'] as String) as Map;
    final choice=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:Text('Review ${row["kind"]}'),
      content:SingleChildScrollView(child:Text('This device\n${row["body"]}\n\nOnline\n${other["body"]}')),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Later')),
        TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Keep online')),
        TextButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Keep device')),
      ]));
    if(choice==null || !mounted) return;
    await ShopRecords.resolve(row,choice);
    await refresh();
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar:AppBar(title:const Text('Sync & backup')),
    body:ListView(padding:const EdgeInsets.all(18),children:[
      for(final state in [ShopRecords.status,Sales.status])
        ValueListenableBuilder<String>(valueListenable:state,builder:(_,text,child)=>
          ListTile(leading:const Icon(Icons.cloud_outlined),title:Text(text))),
      OutlinedButton(onPressed:busy?null:() async {
        await Sales.flush(Sales.uid);
        await ShopRecords.sync();
        await refresh();
      },child:const Text('Retry sync')),
      for(final row in conflicts) Card(child:ListTile(title:Text('${row["kind"]}'),
        subtitle:const Text('Conflicting edits • tap to review'),onTap:()=>resolve(row))),
      const Divider(height:36),
      const Text('Encrypted backup',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
      const SizedBox(height:12),
      const Text('Includes bills and shop data saved on this phone plus the online catalogue. Open older months first to download their bills. PDFs and logins are excluded. Keep the passphrase separately. It cannot be reset.'),
      const SizedBox(height:16),
      if(busy) const LinearProgressIndicator(),
      FilledButton(onPressed:busy?null:()=>archive(false),child:const Text('Save encrypted backup')),
      OutlinedButton(onPressed:busy?null:()=>archive(true),child:const Text('Restore missing records')),
      const Text('Existing entries are kept. Restored shop entries can sync to other phones. Use a backup from this shop only.'),
    ]));
}
