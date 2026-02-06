import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'api_config.dart';
import 'register_screen.dart';
import 'dashboard_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController usnController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();

  Future<void> login() async {
    try {
      final response = await http.post(
        Uri.parse(ApiConfig.login),
        headers: {
          "Content-Type": "application/json",
          // ADD THIS LINE BELOW TO BYPASS NGROK WARNING
          "ngrok-skip-browser-warning": "true", 
        },
        body: jsonEncode({
          "usn": usnController.text,
          "password": passwordController.text,
        }),
      );

      // Diagnostic: Print the body to see if you get HTML or JSON
      debugPrint("Response Body: ${response.body}"); 

      final result = jsonDecode(response.body);

      if (result['status'] == 'success') {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => DashboardScreen(userData: result['user_data'])),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result['message'])));
      }
    } catch (e) {
      debugPrint("Login Error: $e");
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error: ${e.toString()}")));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(25.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.eco, size: 80, color: Color(0xFF4ECCA3)),
            const SizedBox(height: 20),
            const Text("Eco-Fi Login", style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Color(0xFF4ECCA3))),
            const SizedBox(height: 30),
            TextField(controller: usnController, decoration: const InputDecoration(hintText: "USN", prefixIcon: Icon(Icons.badge))),
            const SizedBox(height: 15),
            TextField(controller: passwordController, obscureText: true, decoration: const InputDecoration(hintText: "Password", prefixIcon: Icon(Icons.lock))),
            const SizedBox(height: 25),
            ElevatedButton(
              onPressed: login,
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF4ECCA3), minimumSize: const Size(double.infinity, 50)),
              child: const Text("LOGIN", style: TextStyle(color: Color(0xFF1A1A2E))),
            ),
            TextButton(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const RegisterScreen())),
              child: const Text("New User? Register Here", style: TextStyle(color: Color(0xFF4ECCA3))),
            )
          ],
        ),
      ),
    );
  }
}