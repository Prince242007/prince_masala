# Prince Masala | Bill history test build

Use a test account and dummy customer data. Android debug build only.
The Firebase project and package are unchanged. Keep the old project and app data.
In the default Firestore database, replace the previous users/items rules with the
complete firestore.rules from this folder and publish. Keep users/{uid} with
name (string), isActive (boolean true) and role (admin or cashier).
No products need to be imported again. From the folder with pubspec.yaml run
flutter pub get, flutter test, then flutter run on your paired phone.

## Acceptance checks
1. Note today's existing total. Start a new bill, set quantity 2 and selling price
   175.25. Cancel Android printing. The draft should remain and sales stay unchanged.
2. Save as PDF. Confirm the new bill number, Gujarati rendering, an increase of
   350.50 and one additional sale. The draft resets after successful printing.
3. Admin home > history icon. Search by customer, employee or bill number within
   the selected month. Tap a bill to inspect and reprint. Check unchanged totals.
4. In the Firebase console check bills for one record with totalPaise 35050.
   A reprint should leave the same single document. Never upload the PDF.
5. Sign in online on another device first. Use cashier access, disconnect the
   internet, record a dummy sale and reconnect with the same account. Keep the
   app open. Check that the admin sees the sale once. Restart and verify again.
6. Verify that cashier accounts cannot read bills or change catalogue prices.
   Test rules with the console simulator before using real customer data.

## Scope
New sales use the phone's local date and a random bill ID. Current-month records
sync live for admins. Older months download when selected or refreshed. Offline
views include only bills saved on this device. Keep devices on automatic Indian
local time. Allow pending uploads to finish before changing accounts or clearing
storage. An offline device cannot receive access revocations until reconnection.
The app uses Android's print result. Closing the app during printing can interrupt
recording. If saving fails after printing, use Retry save before leaving.
Earlier daily summaries stay on their original device and contribute to reports.
Earlier individual bills cannot be reconstructed. Payment collection and payroll
still use the existing local modules. The client checks totals when reading.
Rules constrain access, identity and document shape but cannot verify every line
or the actual money collected. No production signing or cloud backup is included.
