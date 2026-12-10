import '../network/api_client.dart';

/// Public flags from `GET /app-config` (routers/platform.py).
class AppConfig {
  const AppConfig({
    this.premiumAiEnabled = false,
    this.premiumAiCost = 15,
    this.satelliteAiCost = 10,
    this.advisorCost = 5,
    this.googleClientId = '',
    this.instapayHandle = '',
    this.instapayPhone = '',
  });

  final bool premiumAiEnabled;
  final int premiumAiCost;
  final int satelliteAiCost;
  final int advisorCost;
  final String googleClientId;
  final String instapayHandle;
  final String instapayPhone;

  factory AppConfig.fromJson(Map<String, dynamic> j) {
    final insta = j['instapay'] is Map ? Map<String, dynamic>.from(j['instapay']) : const {};
    int n(dynamic v, int d) => (v is num) ? v.toInt() : int.tryParse('$v') ?? d;
    return AppConfig(
      premiumAiEnabled: j['premium_ai_enabled'] == true,
      premiumAiCost: n(j['premium_ai_cost'], 15),
      satelliteAiCost: n(j['satellite_ai_cost'], 10),
      advisorCost: n(j['advisor_cost'], 5),
      googleClientId: '${j['google_client_id'] ?? ''}',
      instapayHandle: '${insta['handle'] ?? ''}',
      instapayPhone: '${insta['phone'] ?? ''}',
    );
  }

  static AppConfig _cached = const AppConfig();
  static DateTime? _at;

  static AppConfig get current => _cached;

  /// Cached for 5 minutes; [force] re-reads (e.g. after an admin change).
  static Future<AppConfig> load(ApiClient api, {bool force = false}) async {
    if (!force && _at != null && DateTime.now().difference(_at!) < const Duration(minutes: 5)) {
      return _cached;
    }
    try {
      final res = await api.get('/app-config');
      if (res is Map) {
        _cached = AppConfig.fromJson(Map<String, dynamic>.from(res));
        _at = DateTime.now();
      }
    } catch (_) {}
    return _cached;
  }
}
