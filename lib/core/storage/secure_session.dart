import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Persists the signed session the backend issues on `/login`.
///
/// The backend (`services/security.py`) authenticates every non-public call
/// with `Authorization: Bearer <token>` (HS256 JWT, 14-day TTL). The token is
/// cached in memory so the Dio interceptor can attach it synchronously; the
/// user id is cached too because many endpoints still carry `user_id`, which
/// the server checks against the token.
class SecureSession {
  SecureSession({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const _kUserId = 'user_id';
  static const _kToken = 'token';
  static const _kRole = 'role';
  static const _kLocale = 'locale';
  static const _kThemeMode = 'theme_mode';
  static const _kThemeId = 'gn_theme';

  int? _cachedUserId;
  String? _cachedToken;

  int? get userId => _cachedUserId;

  /// Current bearer token (null when signed out).
  String? get tokenSync => _cachedToken;

  Future<void> load() async {
    final raw = await _storage.read(key: _kUserId);
    _cachedUserId = raw == null ? null : int.tryParse(raw);
    _cachedToken = await _storage.read(key: _kToken);
    // A session saved by an older build (user_token_<id>, no JWT) cannot
    // authenticate against the current server: treat it as signed out.
    if (_cachedToken == null || _cachedToken!.isEmpty || _cachedToken!.startsWith('user_token_')) {
      _cachedToken = null;
      _cachedUserId = null;
    }
  }

  Future<void> save({required int userId, required String token, String? role}) async {
    _cachedUserId = userId;
    _cachedToken = token;
    await _storage.write(key: _kUserId, value: '$userId');
    await _storage.write(key: _kToken, value: token);
    if (role != null) await _storage.write(key: _kRole, value: role);
  }

  /// Replace the token only (a password change returns a fresh one and signs
  /// out other sessions).
  Future<void> updateToken(String token) async {
    _cachedToken = token;
    await _storage.write(key: _kToken, value: token);
  }

  Future<void> saveRole(String? role) async {
    if (role == null) return;
    await _storage.write(key: _kRole, value: role);
  }

  Future<String?> get token async => _cachedToken ?? await _storage.read(key: _kToken);
  Future<String?> get role => _storage.read(key: _kRole);

  bool get isLoggedIn => _cachedUserId != null && (_cachedToken?.isNotEmpty ?? false);

  // --- UI preferences ---

  Future<String?> readLocale() => _storage.read(key: _kLocale);
  Future<void> writeLocale(String code) => _storage.write(key: _kLocale, value: code);

  Future<String?> readThemeMode() => _storage.read(key: _kThemeMode);
  Future<void> writeThemeMode(String mode) => _storage.write(key: _kThemeMode, value: mode);

  Future<String?> readThemeId() => _storage.read(key: _kThemeId);
  Future<void> writeThemeId(String id) => _storage.write(key: _kThemeId, value: id);

  /// Generic small key/value store (web localStorage equivalents such as
  /// `gn_active_farm_<uid>`, `gn_last_device_<uid>`, `geonutria_global_context`).
  Future<String?> readValue(String key) => _storage.read(key: key);
  Future<void> writeValue(String key, String? value) =>
      value == null ? _storage.delete(key: key) : _storage.write(key: key, value: value);

  Future<void> clear() async {
    _cachedUserId = null;
    _cachedToken = null;
    await _storage.delete(key: _kUserId);
    await _storage.delete(key: _kToken);
    await _storage.delete(key: _kRole);
  }
}
