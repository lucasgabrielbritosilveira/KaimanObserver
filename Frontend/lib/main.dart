import 'package:flutter/material.dart';

import 'models/computer.dart';
import 'screens/computers_screen.dart';
import 'theme.dart';

void main() {
  runApp(const KaimanObserverApp());
}

class KaimanObserverApp extends StatelessWidget {
  const KaimanObserverApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Kaiman Observer',
      debugShowCheckedModeBanner: false,
      theme: buildKaimanTheme(),
      home: const ComputersScreen(),
    );
  }
}
