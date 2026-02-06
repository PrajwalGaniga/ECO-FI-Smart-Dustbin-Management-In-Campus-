class ApiConfig {
  // Your current active ngrok link
  static const String baseUrl = "https://dawdlingly-pseudoinsane-pa.ngrok-free.dev";
  
  // API Endpoints
  static const String login = "$baseUrl/api/login";
  static const String register = "$baseUrl/api/register";
  static const String profile = "$baseUrl/api/profile";
  static const String leaderboard = "$baseUrl/api/leaderboard";
}