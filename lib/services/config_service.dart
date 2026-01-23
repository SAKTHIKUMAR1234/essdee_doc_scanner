import 'package:shared_preferences/shared_preferences.dart';

class ConfigService {
  static const String _keyBaseUrl = 'base_url';

  // Singleton pattern
  static final ConfigService _instance = ConfigService._internal();
  factory ConfigService() => _instance;
  ConfigService._internal();

  /// Saves the base URL for the backend connection.
  Future<bool> saveBaseUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    // Ensure URL doesn't have trailing slash for consistency
    String cleanUrl = url.trim();
    if (cleanUrl.endsWith('/')) {
      cleanUrl = cleanUrl.substring(0, cleanUrl.length - 1);
    }
    return await prefs.setString(_keyBaseUrl, cleanUrl);
  }

  /// Retrieves the stored base URL.
  Future<String?> getBaseUrl() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyBaseUrl);
  }

  /// Checks if the app is configured (has a base URL).
  Future<bool> isConfigured() async {
    final url = await getBaseUrl();
    return url != null && url.isNotEmpty;
  }

  /// Clears the stored configuration.
  Future<bool> clearConfig() async {
    final prefs = await SharedPreferences.getInstance();
    return await prefs.remove(_keyBaseUrl);
  }
}
