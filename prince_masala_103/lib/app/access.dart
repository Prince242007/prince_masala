import '../services/workspace.dart';
import 'privacy.dart';
import '../services/sales.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../screens/billing/billing_screen.dart';
import 'routes.dart';

class Access extends InheritedWidget {
  final bool admin;
  const Access({required this.admin, required super.child, super.key});
  static bool isAdmin(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<Access>()?.admin ?? false;
  @override
  bool updateShouldNotify(Access oldWidget) => admin != oldWidget.admin;
}

class Session extends StatelessWidget {
  const Session({super.key});
  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
    stream: FirebaseAuth.instance.authStateChanges(),
    builder: (_, auth) {
      if (auth.connectionState == ConnectionState.waiting) {
        return const Center(child: CircularProgressIndicator());
      }
      final user = auth.data;
      if (user == null) return MaterialApp(debugShowCheckedModeBanner: false, theme: AppTheme.lightTheme, home: const Login());
      return StreamBuilder<DocumentSnapshot<Map<String,dynamic>>>(
        key: ValueKey(user.uid),
        stream: FirebaseFirestore.instance.collection('users').doc(user.uid)
          .snapshots(includeMetadataChanges: true),
        builder: (_, snap) {
          final profile = snap.data?.data();
          final role = profile?['role'];
          if (snap.hasError || profile?['isActive'] != true ||
              !['admin','cashier','reviewer'].contains(role)) {
            return Scaffold(body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(snap.connectionState == ConnectionState.waiting
                ? 'Checking account…' : 'Access unavailable. Check your connection and account.'),
              TextButton(onPressed: FirebaseAuth.instance.signOut, child: const Text('Sign out')),
            ])));
          }
          final demo = role == 'reviewer';
          final space = demo ? ShopSpace.demo(user.uid) : const ShopSpace.shop();
          if (!ShopSpace.bind(space)) {
            return Scaffold(body: SafeArea(child: Center(child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min,children:[
                const Text('Switching between demo and shop requires a restart. In Android Settings > Apps > Prince Masala, tap Force stop and reopen. Keep app storage intact.'),
                TextButton(onPressed: FirebaseAuth.instance.signOut,child:const Text('Sign out')),
              ])))));
          }
          final admin = role == 'admin' || demo;
          final content = Access(admin: admin, child: SalesSession(
            key: ValueKey('sales-${user.uid}:$role'), uid: user.uid,
            name: profile?['name']?.toString() ?? user.uid, admin: admin,
            child: MaterialApp(
            key: ValueKey('${user.uid}:$role'),
            theme: AppTheme.lightTheme, debugShowCheckedModeBanner: false,
            routes: admin ? AppRoutes.routes : <String,WidgetBuilder>{
              '/': (_) => const BillingScreen(),
            },
            builder: (_, child) => Column(children: [
              if (demo) const Material(color: Color(0xff802626),child: SafeArea(bottom:false,
                child: Center(child:Text('Demo • Sample data only',style:TextStyle(color:Colors.white))))),
              if (snap.data!.metadata.isFromCache)
                const Material(color: Colors.amber, child: SafeArea(bottom:false,
                  child: Center(child: Text('Using saved access • sync unconfirmed')))),
              Expanded(child: child!),
            ]),
          )));
          return demo ? _DemoGate(key: ValueKey(user.uid),child:content) : content;
        },
      );
    },
  );
}

class Login extends StatefulWidget {
  const Login({super.key});
  @override
  State<Login> createState() => _LoginState();
}
class _LoginState extends State<Login> {
  final email = TextEditingController();
  final password = TextEditingController();
  bool busy = false;
  String? error;
  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }
  Future<void> submit() async {
    if (busy) return;
    setState(() {busy = true; error = null;});
    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email.text.trim(), password: password.text);
    } on FirebaseAuthException catch (e) {
      error = e.code == 'network-request-failed' ? 'Connect to the internet to sign in.'
        : 'Sign-in failed. Check your email and password.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
  @override
  Widget build(BuildContext context) => Scaffold(body: SafeArea(child: Center(
    child: SingleChildScrollView(padding: const EdgeInsets.all(24),
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 400),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Prince Masala', style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 24),
          TextField(controller: email, keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(labelText: 'Email')),
          const SizedBox(height: 16),
          TextField(controller: password, obscureText: true, onSubmitted: (_) => submit(),
            decoration: const InputDecoration(labelText: 'Password')),
          if (error != null) Text(error!, style: const TextStyle(color: Colors.red)),
          const SizedBox(height: 20),
          FilledButton(onPressed: busy ? null : submit, child: Text(busy ? 'Signing in…' : 'Sign in')),
          const PrivacyButton(),
        ]))))));
}

class _DemoGate extends StatefulWidget {
  final Widget child;
  const _DemoGate({super.key,required this.child});
  @override
  State<_DemoGate> createState()=>_DemoGateState();
}
class _DemoGateState extends State<_DemoGate> {
  late Future<void> ready = ShopSpace.seed();
  @override
  Widget build(BuildContext context)=>FutureBuilder<void>(
    future:ready, builder:(_,s){
      if(s.hasError) {
        return Scaffold(body:Center(child:Column(mainAxisSize:MainAxisSize.min,children:[
          const Text('Demo unavailable. Check connection and access.'),
          TextButton(onPressed:()=>setState(() {ready=ShopSpace.seed();}),child:const Text('Retry')),
          TextButton(onPressed:FirebaseAuth.instance.signOut,child:const Text('Sign out')),
        ])));
      }
      if(s.connectionState!=ConnectionState.done) return const Scaffold(body:Center(child:CircularProgressIndicator()));
      return widget.child;
    });
}
