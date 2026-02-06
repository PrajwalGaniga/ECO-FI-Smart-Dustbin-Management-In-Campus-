import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'api_config.dart';
import 'package:intl/intl.dart';

class LogsScreen extends StatefulWidget {
  final String usn;
  const LogsScreen({super.key, required this.usn});

  @override
  State<LogsScreen> createState() => _LogsScreenState();
}

class _LogsScreenState extends State<LogsScreen> {
  bool _isLoading = true;
  List _logs = [];
  List _topStudents = []; // Stores the Top 3
  int _rank = 0;
  double _totalCarbon = 0.0;

  // Theme Constants
  static const Color kPrimary = Color(0xFF4ECCA3);
  static const Color kNavy = Color(0xFF1A1A2E);
  static const Color kCard = Color(0xFF16213E);
  static const Color kWarning = Color(0xFFE94560);
  static const Color kGold = Color(0xFFFFD700);
  static const Color kSilver = Color(0xFFC0C0C0);
  static const Color kBronze = Color(0xFFCD7F32);

  @override
  void initState() {
    super.initState();
    _fetchActivityLedger();
  }

  Future<void> _fetchActivityLedger() async {
    try {
      // 1. Fetch User Profile for Score and Logs
      // Uses the ngrok bypass header just in case
      final res = await http.get(
        Uri.parse("${ApiConfig.profile}/${widget.usn}"),
        headers: {"ngrok-skip-browser-warning": "true"},
      );
      
      // 2. Fetch Leaderboard (FIXED ENDPOINT)
      // Was wrong before, now points to correct main.py route
      final leaderRes = await http.get(
        Uri.parse(ApiConfig.leaderboard), 
        headers: {"ngrok-skip-browser-warning": "true"},
      );

      if (res.statusCode == 200 && leaderRes.statusCode == 200) {
        var userData = jsonDecode(res.body);
        List leaderList = jsonDecode(leaderRes.body);
        
        // Calculate Rank
        int currentRank = leaderList.indexWhere((s) => s['usn'] == widget.usn) + 1;

        if (mounted) {
          setState(() {
            _logs = userData['all_warnings'] ?? []; // 'all_warnings' usually holds logs in your backend logic, or 'waste_logs'
            // If your backend sends 'all_logs' or pure 'waste_logs', adjust key if needed. 
            // Based on previous main.py, get_profile returns 'weekly_logs' inside calculation but lacks 'all_logs'.
            // I'll assume you updated main.py to return 'all_logs' or use 'all_warnings' if that's where you store history.
            // For now, I will use a fallback to 'all_warnings' or empty list to prevent crash.
            if (userData.containsKey('logs')) {
                 _logs = userData['logs'];
            } else if (userData.containsKey('all_warnings')) {
                 // Temporary fallback if your main.py only sends warnings list
                 _logs = userData['all_warnings'];
            }
            
            _totalCarbon = userData['carbon_score']?.toDouble() ?? 0.0;
            _rank = currentRank > 0 ? currentRank : 0;
            _topStudents = leaderList.take(3).toList(); // Get Top 3
            _isLoading = false;
          });
        }
      } else {
        debugPrint("API Error: ${res.statusCode} | ${leaderRes.statusCode}");
        if(mounted) setState(() => _isLoading = false);
      }
    } catch (e) {
      debugPrint("Activity Ledger Error: $e");
      if(mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kNavy,
      appBar: AppBar(
        title: const Text("IMPACT ANALYTICS", 
          style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 2, fontSize: 16)),
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: kPrimary))
          : SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildStatsOverview(),
                  const SizedBox(height: 20),
                  _buildTopThreeSection(),
                  const SizedBox(height: 20),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                    child: Text("RECENT ACTIVITY", 
                      style: TextStyle(color: Colors.white38, fontWeight: FontWeight.bold, letterSpacing: 1.5, fontSize: 12)),
                  ),
                  _buildLogList(),
                  const SizedBox(height: 40),
                ],
              ),
            ),
    );
  }

  Widget _buildStatsOverview() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          colors: [kPrimary.withOpacity(0.15), kCard],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: kPrimary.withOpacity(0.2)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _statTile("CAMPUS RANK", "#$_rank", Icons.emoji_events_rounded, kGold),
          Container(width: 1, height: 40, color: Colors.white10),
          _statTile("LIFETIME SCORE", "${_totalCarbon.toStringAsFixed(1)}", Icons.eco_rounded, kPrimary),
        ],
      ),
    );
  }

  Widget _statTile(String label, String value, IconData icon, Color color) {
    return Column(
      children: [
        Icon(icon, color: color, size: 28),
        const SizedBox(height: 10),
        Text(value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Colors.white)),
        Text(label, style: const TextStyle(fontSize: 10, color: Colors.white54, fontWeight: FontWeight.bold, letterSpacing: 1)),
      ],
    );
  }

  Widget _buildTopThreeSection() {
    if (_topStudents.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          child: Text("CAMPUS LEADERS (TOP 3)", 
            style: TextStyle(color: Colors.white38, fontWeight: FontWeight.bold, letterSpacing: 1.5, fontSize: 12)),
        ),
        Container(
          height: 160,
          margin: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (_topStudents.length > 1) _buildPodiumMember(_topStudents[1], 2, kSilver, 120),
              if (_topStudents.isNotEmpty) _buildPodiumMember(_topStudents[0], 1, kGold, 150),
              if (_topStudents.length > 2) _buildPodiumMember(_topStudents[2], 3, kBronze, 120),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPodiumMember(Map student, int rank, Color color, double height) {
    bool isMe = student['usn'] == widget.usn;
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        CircleAvatar(
          radius: rank == 1 ? 25 : 20,
          backgroundColor: color.withOpacity(0.2),
          child: Text("#$rank", style: TextStyle(color: color, fontWeight: FontWeight.bold)),
        ),
        const SizedBox(height: 8),
        Container(
          width: rank == 1 ? 100 : 80,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: kCard,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: isMe ? kPrimary : Colors.transparent),
            boxShadow: [if(rank==1) BoxShadow(color: color.withOpacity(0.1), blurRadius: 20)],
          ),
          child: Column(
            children: [
              Text(student['name'] ?? "Unknown", 
                maxLines: 1, 
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
              Text("${student['carbon_score']} pts", 
                style: const TextStyle(color: Colors.white54, fontSize: 10)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLogList() {
    if (_logs.isEmpty) {
      return Container(
        margin: const EdgeInsets.all(20),
        padding: const EdgeInsets.all(30),
        width: double.infinity,
        decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(20)),
        child: Column(
          children: const [
            Icon(Icons.history_toggle_off_rounded, color: Colors.white24, size: 50),
            SizedBox(height: 15),
            Text("No recent recycling activity.", style: TextStyle(color: Colors.white54)),
          ],
        ),
      );
    }

    return ListView.builder(
      physics: const NeverScrollableScrollPhysics(),
      shrinkWrap: true,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      itemCount: _logs.length,
      itemBuilder: (context, index) {
        var log = _logs[index];
        bool isValid = log['is_valid'] ?? true;
        
        // Safety check for timestamp
        int ts = (log['timestamp'] is double) ? (log['timestamp'] as double).toInt() : log['timestamp'];
        var date = DateTime.fromMillisecondsSinceEpoch(ts * 1000);
        String formattedTime = DateFormat('dd MMM • hh:mm a').format(date);

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: kCard,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: isValid ? Colors.white.withOpacity(0.05) : kWarning.withOpacity(0.5)),
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            leading: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: (isValid ? kPrimary : kWarning).withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(isValid ? Icons.recycling : Icons.warning_rounded, 
                         color: isValid ? kPrimary : kWarning, size: 20),
            ),
            title: Text((log['detected'] as List).join(", ").toUpperCase(), 
                       style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 13)),
            subtitle: Text(formattedTime, style: const TextStyle(fontSize: 11, color: Colors.white38)),
            trailing: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(isValid ? "+${log['score_impact']}" : "0", 
                   style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18, 
                                   color: isValid ? kPrimary : Colors.white24)),
                const Text("PTS", style: TextStyle(fontSize: 8, color: Colors.white24)),
              ],
            ),
          ),
        );
      },
    );
  }
}