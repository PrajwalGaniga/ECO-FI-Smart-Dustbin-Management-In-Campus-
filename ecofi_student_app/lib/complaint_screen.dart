import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'api_config.dart';

class ComplaintScreen extends StatefulWidget {
  final String usn;
  const ComplaintScreen({super.key, required this.usn});

  @override
  State<ComplaintScreen> createState() => _ComplaintScreenState();
}

class _ComplaintScreenState extends State<ComplaintScreen> {
  final TextEditingController _binIdController = TextEditingController();
  final List<String> _reasons = [
    "Overflowing Bin",
    "Bad Smell / Hygiene",
    "Scanner Not Working",
    "Damaged Structure",
    "Not Opening",
  ];
  
  final List<String> _selectedReasons = [];
  bool _isSubmitting = false;

  // Theme Constants
  static const Color kPrimary = Color(0xFF4ECCA3);
  static const Color kNavy = Color(0xFF1A1A2E);
  static const Color kCard = Color(0xFF16213E);

  Future<void> _submitComplaint() async {
    if (_binIdController.text.isEmpty || _selectedReasons.isEmpty) {
      _showSnackBar("Please provide Bin ID and at least one reason.");
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final response = await http.post(
        Uri.parse("${ApiConfig.baseUrl}/api/complaint"),
        body: {
          "usn": widget.usn,
          "bin_id": _binIdController.text.toUpperCase(),
          "reasons": _selectedReasons.join(","), // CSV format for backend
        },
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        _showSuccessDialog();
      } else {
        _showSnackBar("Submission failed. Try again later.");
      }
    } catch (e) {
      _showSnackBar("Network error. Check your connection.");
    } finally {
      setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kNavy,
      appBar: AppBar(
        title: const Text("REPORT AN ISSUE", 
          style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.5, fontSize: 14)),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildInstructionHeader(),
            const SizedBox(height: 30),
            _buildInputLabel("DUSTBIN ID"),
            _buildBinIdField(),
            const SizedBox(height: 30),
            _buildInputLabel("SELECT REASONS"),
            _buildReasonGrid(),
            const SizedBox(height: 40),
            _buildSubmitButton(),
          ],
        ),
      ),
    );
  }

  Widget _buildInstructionHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text("Help us keep the campus clean.", 
          style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Text("Report overflowing or damaged bins directly to the maintenance team.", 
          style: TextStyle(color: Colors.white.withOpacity(0.5), fontSize: 13)),
      ],
    );
  }

  Widget _buildInputLabel(String label) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(label, style: const TextStyle(color: kPrimary, fontWeight: FontWeight.w800, fontSize: 10, letterSpacing: 1.5)),
    );
  }

  Widget _buildBinIdField() {
    return Container(
      decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(15)),
      child: TextField(
        controller: _binIdController,
        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        decoration: InputDecoration(
          hintText: "e.g., BIN_04",
          hintStyle: const TextStyle(color: Colors.white10),
          prefixIcon: const Icon(Icons.qr_code_scanner_rounded, color: Colors.white24),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none),
          filled: true,
          fillColor: Colors.transparent,
        ),
      ),
    );
  }

  Widget _buildReasonGrid() {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: _reasons.map((reason) {
        final isSelected = _selectedReasons.contains(reason);
        return InkWell(
          onTap: () {
            setState(() {
              isSelected ? _selectedReasons.remove(reason) : _selectedReasons.add(reason);
            });
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: isSelected ? kPrimary : kCard,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: isSelected ? kPrimary : Colors.white.withOpacity(0.05)),
            ),
            child: Text(
              reason,
              style: TextStyle(
                color: isSelected ? kNavy : Colors.white70,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                fontSize: 12,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildSubmitButton() {
    return SizedBox(
      width: double.infinity,
      height: 60,
      child: ElevatedButton(
        onPressed: _isSubmitting ? null : _submitComplaint,
        style: ElevatedButton.styleFrom(
          backgroundColor: kPrimary,
          foregroundColor: kNavy,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
          elevation: 0,
        ),
        child: _isSubmitting 
          ? const CircularProgressIndicator(color: kNavy) 
          : const Text("SUBMIT REPORT", style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1)),
      ),
    );
  }

  void _showSuccessDialog() {
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: kCard,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Icon(Icons.check_circle_outline_rounded, color: kPrimary, size: 50),
        content: const Text("Complaint filed successfully. Our team will resolve it shortly.", 
          textAlign: TextAlign.center, style: TextStyle(color: Colors.white)),
        actions: [
          TextButton(onPressed: () { Navigator.pop(c); Navigator.pop(context); }, 
          child: const Text("OK", style: TextStyle(color: kPrimary)))
        ],
      ),
    );
  }

  void _showSnackBar(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
}