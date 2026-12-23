import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class PrivacyButton extends StatelessWidget {
  const PrivacyButton({super.key});
  static const url='https://prince242007.github.io/prince_masala/';
  static const policy="Updated 18 December 2026 · Android app · com.princemasala.app\n\nPrince Vaghasiya operates Prince Masala for authorised shop staff. This policy explains how the app handles information about staff, workers and customers when the shop prepares bills, tracks payments and manages payroll.\n\nWhat we collect and why\n\nStaff accounts. Google Firebase Authentication processes the email address and password used to sign in. It also processes technical information such as IP addresses and user-agent details for security and abuse prevention. We use a user ID, staff name, active status and role to control access.\n\nCustomers and sales. Bills include the customer name entered by staff, products, quantities, prices, totals, dates and times. We record the staff name and ID, a bill ID and a randomly generated identifier for the app installation to identify sales across devices. We use customer names, dates, amounts and payment status to track outstanding balances.\n\nWorkers and payroll. We use worker names, hourly rates, attendance dates, hours worked, advances and their reasons, salary calculations and payment records to manage wages.\n\nCatalogue. Product names, search terms and prices support billing and reporting.\n\nStorage, access and sharing\n\nThe app stores records locally for offline use and synchronises data with Google Cloud Firestore when connected. A change saved offline may exist only on that device until synchronisation succeeds. Firebase connections use encryption in transit.\n\nAdministrators can access shop records, including payroll. Cashiers can view products and generate bills. The app restricts cloud access to payroll records to active administrators. Authorised personnel who manage the Firebase project may also have access.\n\nGoogle provides authentication and cloud storage. See Firebase privacy and security information. We do not sell personal information or use it for advertising.\n\nPrinting and backups\n\nWhen staff print or save a bill or report, the selected print service or storage destination receives the document. Administrators can save an encrypted backup containing shop records, bills available on that device and the online catalogue. It excludes PDF files and login credentials. The administrator chooses where to store it and must keep the passphrase safe. Restored records may sync to other shop devices.\n\nRetention and deletion\n\nWe retain account information while access is needed and business records for as long as needed to manage sales, outstanding payments, payroll, accounting and applicable legal obligations. The app has no automatic expiry period. Removing an entry from view may leave a record marked as deleted for synchronisation.\n\nUninstalling the app does not erase cloud records or separately saved PDFs and backups. Those copies must be managed separately. To request access, correction or deletion of an account or personal records, contact us below. We will verify your identity, review the relevant copies and explain any information we must retain and why.\n\nprincevaghasiya204@gmail.com\n\nPlease do not email passwords, backup passphrases or complete payroll files.";
  @override
  Widget build(BuildContext context)=>TextButton(
    child:const Text('Privacy policy • ગોપનીયતા નીતિ'),
    onPressed:()=>showDialog<void>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('Prince Masala • Privacy policy'),
      content:const SingleChildScrollView(child:SelectableText(policy)),
      actions:[
        TextButton(onPressed:() async {
          try { if(await launchUrl(Uri.parse(url),mode:LaunchMode.externalApplication)) return; }
          catch (_) {}
          if(ctx.mounted) showDialog<void>(context:ctx,builder:(_)=>const AlertDialog(content:SelectableText(url)));
        },child:const Text('View online')),
        TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Close')),
      ])));
}
