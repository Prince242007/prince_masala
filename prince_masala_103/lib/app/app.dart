import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import 'access.dart';

class PrinceMasalaApp extends StatelessWidget {
  const PrinceMasalaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,

      title: 'Prince Masala',

      theme: AppTheme.lightTheme,

      builder: (_, child) => const Session(),

    );
  }
}