import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:async';
import 'dart:math';
import 'package:wifi_iot/wifi_iot.dart';
import 'api_config.dart';
import 'logs_screen.dart';
import 'complaint_screen.dart';

// --- MAIN DASHBOARD WIDGET ---
class DashboardScreen extends StatefulWidget {
  final Map<String, dynamic> userData;
  const DashboardScreen({super.key, required this.userData});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> with TickerProviderStateMixin {
  late Map<String, dynamic> user;
  bool _isSyncing = false;
  
  // Local storage for "Revealed" scratch cards
  final Set<String> _revealedVouchers = {};

  // Location State
  String _selectedBuilding = "Main Block"; 
  String _selectedFloor = "1st Floor";

  final Map<String, String> _routerMap = {
    "Main Block": "ECO_FI_Main_Block",
    "MBA Block": "ECO_FI_MBA",
    "Nursing": "ECO_FI_Nurse",
  };

  final List<String> _buildings = ["Main Block", "MBA Block", "Nursing", "Pharmacy", "Mechanical"];
  final List<String> _floors = ["Ground Floor", "1st Floor", "2nd Floor", "3rd Floor"];

  // Theme Colors
  static const Color kPrimary = Color(0xFF4ECCA3);
  static const Color kNavy = Color(0xFF1A1A2E);
  static const Color kCard = Color(0xFF16213E);
  static const Color kWifiBlue = Color(0xFF3498DB);
  static const Color kXeroxYellow = Color(0xFFF1C40F);
  static const Color kCanteenOrange = Color(0xFFE67E22);

  @override
  void initState() {
    super.initState();
    user = widget.userData;
    // Auto-reveal vouchers that were ALREADY redeemed
    for (var v in user['vouchers'] ?? []) {
      if (v['status'] == 'redeemed') {
        _revealedVouchers.add(v['code'] ?? "UNKNOWN");
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncWithBackend());
  }

  // --- API SYNC ---
  Future<void> _syncWithBackend() async {
    if (_isSyncing || !mounted) return;
    setState(() => _isSyncing = true);
    try {
      final res = await http.get(
        Uri.parse("${ApiConfig.profile}/${user['usn']}"),
        headers: {"ngrok-skip-browser-warning": "true"},
      ).timeout(const Duration(seconds: 10));

      if (res.statusCode == 200) {
        if (mounted) {
          setState(() {
            user = jsonDecode(res.body);
            for (var v in user['vouchers'] ?? []) {
              if (v['status'] == 'redeemed') _revealedVouchers.add(v['code'] ?? "UNKNOWN");
            }
          });
        }
      }
    } catch (e) {
      debugPrint("Sync Error: $e");
    } finally {
      if (mounted) setState(() => _isSyncing = false);
    }
  }

  // --- LOGIC: REWARD HANDLING ---
  void _onVoucherTap(Map<String, dynamic> voucher) {
    String vCode = voucher['code'] ?? "UNKNOWN";
    if (voucher['status'] == 'redeemed') return; 

    if (!_revealedVouchers.contains(vCode)) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (c) => ScratchDialog(
          voucher: voucher,
          onScratchComplete: () {
            setState(() => _revealedVouchers.add(vCode));
            Navigator.pop(context);
            _showCelebration(voucher);
          },
        ),
      );
    } else {
      String type = voucher['reward_type'] ?? "WiFi";
      if (type == "WiFi") {
        _handleWifiRedemption(voucher);
      } else {
        _showPhysicalVoucherDialog(voucher);
      }
    }
  }

  Future<void> _handleWifiRedemption(Map<String, dynamic> voucher) async {
    String targetSSID = _routerMap[_selectedBuilding] ?? "ECO_FI_Main_Block";
    String targetPass = "eco_fi_01";

    _showLoadingOverlay("Authorizing Tunnel...");
    try {
      final res = await http.post(
        Uri.parse("${ApiConfig.baseUrl}/api/redeem-voucher"),
        headers: {"Content-Type": "application/json", "ngrok-skip-browser-warning": "true"},
        body: jsonEncode({"usn": user['usn'], "code": voucher['code'] ?? "UNKNOWN"}),
      );

      if (mounted) Navigator.pop(context); 

      if (res.statusCode == 200) {
        bool connected = await WiFiForIoTPlugin.connect(
          targetSSID,
          password: targetPass,
          security: NetworkSecurity.WPA,
          joinOnce: true,
        );

        if (connected) {
          _showTimerScreen(targetSSID);
        } else {
          _showManualWifiDialog(targetSSID, targetPass);
        }
        _syncWithBackend(); 
      } else {
        _showSnackBar("Voucher invalid or expired.");
      }
    } catch (e) {
      if (mounted) Navigator.pop(context);
      _showSnackBar("Connection Failed. Check Internet.");
    }
  }

  // --- UI BUILDERS ---
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kNavy,
      body: RefreshIndicator(
        onRefresh: _syncWithBackend,
        color: kPrimary,
        child: CustomScrollView(
          slivers: [
            SliverAppBar(
              backgroundColor: kNavy,
              title: const Text("ECO-FI", style: TextStyle(letterSpacing: 4, fontWeight: FontWeight.w900, color: kPrimary)),
              pinned: true,
              actions: [
                IconButton(icon: const Icon(Icons.sync, color: Colors.white54), onPressed: _syncWithBackend),
              ],
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildUserHeader(),
                    const SizedBox(height: 20),
                    _buildLocationCard(),
                    const SizedBox(height: 30),
                    const Text("MY REWARDS", style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, letterSpacing: 1.5)),
                    const SizedBox(height: 15),
                    _buildVoucherList(),
                    const SizedBox(height: 100), 
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: _buildBottomNav(),
    );
  }

  Widget _buildUserHeader() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [kCard, kCard.withOpacity(0.5)]),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white10),
      ),
      child: Row(
        children: [
          CircleAvatar(backgroundColor: kPrimary.withOpacity(0.2), radius: 25, child: const Icon(Icons.person, color: kPrimary)),
          const SizedBox(width: 15),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(user['name'] ?? "Student", style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
              Text("USN: ${user['usn']} • ${user['carbon_score']} pts", style: const TextStyle(color: Colors.white54, fontSize: 12)),
            ],
          )
        ],
      ),
    );
  }

  Widget _buildLocationCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(20), border: Border.all(color: kPrimary.withOpacity(0.3))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              Icon(Icons.router, color: kPrimary, size: 16),
              SizedBox(width: 8),
              Text("TUNNEL CONNECTION POINT", style: TextStyle(color: kPrimary, fontWeight: FontWeight.bold, fontSize: 10, letterSpacing: 1)),
            ],
          ),
          const SizedBox(height: 15),
          Row(
            children: [
              Expanded(child: _dropdown(_buildings, _selectedBuilding, (v) => setState(() => _selectedBuilding = v!))),
              const SizedBox(width: 10),
              Expanded(child: _dropdown(_floors, _selectedFloor, (v) => setState(() => _selectedFloor = v!))),
            ],
          ),
        ],
      ),
    );
  }

  Widget _dropdown(List<String> items, String val, Function(String?) onChange) {
    // Safety check: ensure selected value exists in list, else default to first
    String safeVal = items.contains(val) ? val : items.first;
    
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(color: kNavy, borderRadius: BorderRadius.circular(10)),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: safeVal,
          dropdownColor: kCard,
          icon: const Icon(Icons.arrow_drop_down, color: Colors.white54),
          style: const TextStyle(color: Colors.white, fontSize: 13),
          items: items.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
          onChanged: onChange,
        ),
      ),
    );
  }

  Widget _buildVoucherList() {
    List vouchers = List.from(user['vouchers'] ?? []).reversed.toList();
    if (vouchers.isEmpty) return const Center(child: Text("No rewards yet. Recycle to earn!", style: TextStyle(color: Colors.white24)));

    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: vouchers.length,
      itemBuilder: (context, index) {
        var v = vouchers[index];
        // --- DEFENSIVE NULL CHECKS ---
        String code = v['code'] ?? "---";
        bool isRedeemed = v['status'] == 'redeemed';
        bool isRevealed = _revealedVouchers.contains(code);
        String desc = v['description'] ?? "Mystery Reward"; // Prevents NULL Crash
        
        // CARD COLOR LOGIC
        Color cardColor = Colors.grey;
        IconData icon = Icons.lock;
        String title = "MYSTERY REWARD";
        
        if (isRevealed) {
          String type = v['reward_type'] ?? "WiFi"; // Prevents NULL Crash
          if (type == "WiFi") { cardColor = kWifiBlue; icon = Icons.wifi; }
          else if (type == "Xerox") { cardColor = kXeroxYellow; icon = Icons.print; }
          else { cardColor = kCanteenOrange; icon = Icons.fastfood; }
          title = desc;
        }

        return GestureDetector(
          onTap: () => _onVoucherTap(v),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: isRedeemed 
                ? null 
                : LinearGradient(colors: isRevealed 
                    ? [cardColor.withOpacity(0.8), cardColor.withOpacity(0.4)]
                    : [const Color(0xFF6C5CE7), const Color(0xFFA29BFE)]), 
              color: isRedeemed ? Colors.white.withOpacity(0.05) : null,
              borderRadius: BorderRadius.circular(15),
              boxShadow: isRevealed && !isRedeemed ? [BoxShadow(color: cardColor.withOpacity(0.3), blurRadius: 10)] : [],
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: Colors.black26, shape: BoxShape.circle),
                  child: Icon(isRedeemed ? Icons.check : icon, color: Colors.white),
                ),
                const SizedBox(width: 15),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isRedeemed ? "REDEEMED" : title,
                        style: TextStyle(
                          color: Colors.white, 
                          fontWeight: FontWeight.bold,
                          fontSize: isRevealed ? 14 : 16,
                          letterSpacing: 1,
                          decoration: isRedeemed ? TextDecoration.lineThrough : null
                        ),
                      ),
                      if (isRevealed)
                        Text("CODE: $code", style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
                if (!isRedeemed)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                    child: Text(
                      isRevealed ? ((v['reward_type'] ?? "WiFi") == 'WiFi' ? "CONNECT" : "VIEW") : "TAP TO REVEAL",
                      style: TextStyle(color: isRevealed ? cardColor : const Color(0xFF6C5CE7), fontWeight: FontWeight.w900, fontSize: 10),
                    ),
                  )
              ],
            ),
          ),
        );
      },
    );
  }

  // --- DIALOGS & OVERLAYS ---

  void _showCelebration(Map<String, dynamic> v) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: kNavy,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: kPrimary)),
        title: const Icon(Icons.celebration, color: kPrimary, size: 50),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text("YOU WON!", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 22)),
            const SizedBox(height: 10),
            Text(v['description'] ?? "A Special Reward", textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
          ],
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text("AWESOME"))],
      ),
    );
  }

  void _showManualWifiDialog(String ssid, String pass) {
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: kCard,
        title: const Text("Manual Connection Required", style: TextStyle(color: kWifiBlue, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text("Android prevented automatic connection. Please copy these details:", style: TextStyle(color: Colors.white70, fontSize: 13)),
            const SizedBox(height: 20),
            _copyRow("Network Name", ssid),
            const SizedBox(height: 10),
            _copyRow("Password", pass),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text("CLOSE", style: TextStyle(color: Colors.white54))),
          ElevatedButton(
            onPressed: () { Navigator.pop(c); _showTimerScreen(ssid); },
            style: ElevatedButton.styleFrom(backgroundColor: kWifiBlue),
            child: const Text("I CONNECTED"),
          )
        ],
      ),
    );
  }

  Widget _copyRow(String label, String value) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: kNavy, borderRadius: BorderRadius.circular(8)),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(color: Colors.white38, fontSize: 10)),
              Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
            ],
          ),
          const Icon(Icons.copy, color: Colors.white24, size: 18),
        ],
      ),
    );
  }

  void _showPhysicalVoucherDialog(Map<String, dynamic> v) {
    Color color = (v['reward_type'] ?? 'WiFi') == 'Xerox' ? kXeroxYellow : kCanteenOrange;
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: color,
        contentPadding: const EdgeInsets.all(0),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              width: double.infinity,
              decoration: BoxDecoration(color: kNavy, borderRadius: const BorderRadius.vertical(top: Radius.circular(19))),
              child: Column(
                children: [
                  Text("SHOW TO VENDOR", style: TextStyle(color: color, fontWeight: FontWeight.bold, letterSpacing: 2)),
                  const SizedBox(height: 10),
                  Text(v['code'] ?? "ERR", style: const TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w900, letterSpacing: 5)),
                  const SizedBox(height: 5),
                  Text(v['description'] ?? "Reward", textAlign: TextAlign.center, style: const TextStyle(color: Colors.white54, fontSize: 12)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text("CLOSE", style: TextStyle(color: kNavy, fontWeight: FontWeight.bold)),
              ),
            )
          ],
        ),
      ),
    );
  }

  void _showTimerScreen(String ssid) {
    Navigator.push(context, MaterialPageRoute(builder: (context) => TunnelTimerScreen(ssid: ssid)));
  }

  void _showLoadingOverlay(String msg) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(backgroundColor: kCard, content: Row(children: [const CircularProgressIndicator(color: kPrimary), const SizedBox(width: 20), Text(msg, style: const TextStyle(color: Colors.white))])),
    );
  }

  void _showSnackBar(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m), backgroundColor: kCard));

  Widget _buildBottomNav() {
    return Container(
      padding: const EdgeInsets.all(10),
      color: kNavy,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          IconButton(icon: const Icon(Icons.home, color: kPrimary), onPressed: () {}),
          IconButton(icon: const Icon(Icons.history, color: Colors.white24), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => LogsScreen(usn: user['usn'])))),
          IconButton(icon: const Icon(Icons.bug_report, color: Colors.white24), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ComplaintScreen(usn: user['usn'])))),
        ],
      ),
    );
  }
}

// --- SCRATCH CARD WIDGET ---
class ScratchDialog extends StatefulWidget {
  final Map<String, dynamic> voucher;
  final VoidCallback onScratchComplete;
  const ScratchDialog({super.key, required this.voucher, required this.onScratchComplete});

  @override
  State<ScratchDialog> createState() => _ScratchDialogState();
}

class _ScratchDialogState extends State<ScratchDialog> {
  double _opacity = 1.0;
  
  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Colors.transparent,
      contentPadding: EdgeInsets.zero,
      content: SizedBox(
        width: 300,
        height: 300,
        child: Stack(
          children: [
            // 1. The Reward (Hidden Layer)
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFF1A1A2E),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.white, width: 2),
              ),
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.star, color: Color(0xFFF1C40F), size: 60),
                    const SizedBox(height: 20),
                    Text(widget.voucher['description'] ?? "Mystery Reward", textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                    const SizedBox(height: 20),
                    ElevatedButton(onPressed: widget.onScratchComplete, child: const Text("CLAIM IT"))
                  ],
                ),
              ),
            ),
            // 2. The Scratch Layer (Top)
            AnimatedOpacity(
              duration: const Duration(milliseconds: 500),
              opacity: _opacity,
              child: GestureDetector(
                onPanUpdate: (details) {
                  setState(() {
                    _opacity -= 0.05;
                    if (_opacity < 0) _opacity = 0;
                  });
                  if (_opacity <= 0.2) {
                    widget.onScratchComplete();
                  }
                },
                child: Container(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Color(0xFF6C5CE7), Color(0xFFA29BFE)]),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: const [
                        Icon(Icons.touch_app, color: Colors.white, size: 50),
                        SizedBox(height: 10),
                        Text("RUB TO REVEAL", style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 20)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// --- TIMER SCREEN ---
class TunnelTimerScreen extends StatefulWidget {
  final String ssid;
  const TunnelTimerScreen({super.key, required this.ssid});
  @override State<TunnelTimerScreen> createState() => _TunnelTimerScreenState();
}

class _TunnelTimerScreenState extends State<TunnelTimerScreen> {
  int _sec = 300;
  Timer? _timer;
  @override void initState() { super.initState(); _timer = Timer.periodic(const Duration(seconds: 1), (t) { if (_sec > 0) setState(() => _sec--); else { t.cancel(); Navigator.pop(context); } }); }
  @override void dispose() { _timer?.cancel(); super.dispose(); }
  @override Widget build(BuildContext context) { return Scaffold(backgroundColor: Colors.black, body: Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [const Icon(Icons.bolt, color: Color(0xFF4ECCA3), size: 100), Text("${_sec ~/ 60}:${(_sec % 60).toString().padLeft(2, '0')}", style: const TextStyle(fontSize: 80, color: Colors.white, fontWeight: FontWeight.bold)), const Text("ECO-FI TUNNEL ACTIVE", style: TextStyle(color: Color(0xFF4ECCA3), letterSpacing: 2)), const SizedBox(height: 50), Text("Connected to: ${widget.ssid}", style: const TextStyle(color: Colors.white54)), const SizedBox(height: 50), TextButton(onPressed: () => Navigator.pop(context), child: const Text("STOP SESSION", style: TextStyle(color: Colors.red)))]))); }
}