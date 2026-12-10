import 'package:dio/dio.dart' show MultipartFile, Response;

import '../../../core/network/api_client.dart';

typedef Json = Map<String, dynamic>;

/// Every admin call the web `AdminDashboardView` and `components/admin/*`
/// make, with the same paths, query strings and bodies. `admin_id` is sent
/// exactly where the web sends it (the server checks it against the token).
class AdminRepository {
  AdminRepository(this._api);

  final ApiClient _api;

  /// Web `adminId = currentUserId`.
  int? get adminId => _api.userId;

  static List<Json> _list(dynamic d) => d is List
      ? d.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
      : <Json>[];

  static Json _map(dynamic d) =>
      d is Map ? Map<String, dynamic>.from(d) : <String, dynamic>{};

  // ── Overview ──────────────────────────────────────────────────────────────
  Future<Json> analytics() async =>
      _map(await _api.get('/admin/analytics', query: {'user_id': adminId}));

  // ── Users ─────────────────────────────────────────────────────────────────
  Future<List<Json>> users() async =>
      _list(await _api.get('/admin/users', query: {'admin_id': adminId}));

  Future<Json> userProfile(int userId) async => _map(await _api.get(
        '/admin/users/$userId/profile',
        query: {'admin_id': adminId},
      ));

  Future<void> saveCredits(int userId, int credits) => _api.put(
        '/admin/users/$userId/credits',
        body: {'admin_id': adminId, 'ai_credits': credits},
      );

  Future<void> saveFeatures(int userId, Map<String, dynamic> features) =>
      _api.put(
        '/admin/users/$userId/features',
        body: {'admin_id': adminId, 'features': features},
      );

  // ── IoT fleet ─────────────────────────────────────────────────────────────
  Future<List<Json>> devices() async =>
      _list(await _api.get('/devices', query: {'user_id': adminId}));

  Future<Json> iotHistory(int deviceId) async =>
      _map(await _api.get('/iot-history/$deviceId'));

  Future<Json> deviceReadings(int deviceId) async => _map(await _api.get(
        '/admin/devices/$deviceId/readings',
        query: {'admin_id': adminId},
      ));

  Future<void> createDevice(Json payload) =>
      _api.post('/admin/devices', body: payload);

  Future<void> updateDevice(int id, Json payload) =>
      _api.put('/admin/devices/$id', body: payload);

  /// Web: `ApiService.delete(url, { admin_id })` (JSON body).
  Future<void> deleteDevice(int id) =>
      _api.delete('/admin/devices/$id', body: {'admin_id': adminId});

  Future<Json> testMqtt(List<String> topics) async => _map(await _api.post(
        '/admin/test-mqtt',
        body: {'topics': topics, 'admin_id': adminId},
      ));

  // ── Actuators ─────────────────────────────────────────────────────────────
  Future<List<Json>> actuators() async =>
      _list(await _api.get('/admin/actuators', query: {'admin_id': adminId}));

  Future<Json> createActuator(Json payload) async =>
      _map(await _api.post('/admin/actuators', body: payload));

  Future<Json> updateActuator(int id, Json payload) async =>
      _map(await _api.put('/admin/actuators/$id', body: payload));

  Future<void> deleteActuator(int id) =>
      _api.delete('/admin/actuators/$id', query: {'admin_id': adminId});

  // ── Approvals ─────────────────────────────────────────────────────────────
  Future<List<Json>> pendingPayments() async => _list(await _api.get(
        '/admin/payments/pending',
        query: {'admin_id': adminId},
      ));

  Future<void> setPaymentStatus(int billingId, String status) => _api.put(
        '/admin/payments/$billingId/status',
        body: {'admin_id': adminId, 'status': status},
      );

  Future<Response<List<int>>> receipt(int billingId) =>
      _api.getBytes('/admin/payments/$billingId/receipt');

  // ── Tutorials ─────────────────────────────────────────────────────────────
  Future<List<Json>> tutorials() async => _list(await _api.get('/tutorials'));

  Future<Json> createTutorial(Json body) async =>
      _map(await _api.post('/tutorials', body: body));

  Future<void> updateTutorial(int id, Json body) =>
      _api.put('/tutorials/$id', body: body);

  Future<void> deleteTutorial(int id) => _api.delete('/tutorials/$id');

  Future<Json> uploadTutorialVideo(int id, MultipartFile file) async =>
      _map(await _api.upload('/tutorials/$id/video', files: {'file': file}));

  // ── Sponsored products ────────────────────────────────────────────────────
  Future<List<Json>> sponsored() async =>
      _list(await _api.get('/admin/sponsored'));

  Future<Json> createSponsored(Json body) async =>
      _map(await _api.post('/admin/sponsored', body: body));

  Future<void> updateSponsored(int id, Json body) =>
      _api.put('/admin/sponsored/$id', body: body);

  Future<void> deleteSponsored(int id) => _api.delete('/admin/sponsored/$id');

  Future<Json> uploadSponsoredImage(int id, MultipartFile file) async => _map(
      await _api.upload('/admin/sponsored/$id/image', files: {'file': file}));

  // ── AI & payment settings ─────────────────────────────────────────────────
  Future<Json> aiSettings() async => _map(await _api.get('/admin/ai-settings'));

  Future<Json> saveAiSettings(Json body) async =>
      _map(await _api.put('/admin/ai-settings', body: body));
}
