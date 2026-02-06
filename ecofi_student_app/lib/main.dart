import 'package:flutter/material.dart';
import 'login_screen.dart';

void main() => runApp(const EcoFiApp());

class EcoFiApp extends StatelessWidget {
  const EcoFiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        primaryColor: const Color(0xFF4ECCA3),
        scaffoldBackgroundColor: const Color(0xFF1A1A2E),
      ),
      home: const LoginScreen(),
    );
  }
}