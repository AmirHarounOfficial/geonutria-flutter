import '../../../core/error/app_exception.dart';
import '../../../core/network/api_client.dart';
import '../../../core/storage/secure_session.dart';
import 'auth_models.dart';

/// The backend auth router (`routers/auth.py`, no prefix). Persists the
/// signed token via [SecureSession].
class AuthRepository {
  AuthRepository(this._api, this._session);

  final ApiClient _api;
  final SecureSession _session;

  /// `POST /login {username: username.trim(), password}`.
  Future<LoginResult> login(String username, String password) async {
    final data = await _api.post(
      '/login',
      body: {'username': username.trim(), 'password': password},
    );
    final result = LoginResult.fromJson(_asMap(data));
    await _persist(result);
    return result;
  }

  /// `POST /google-login {token}` — logs in or asks for onboarding.
  Future<GoogleLoginOutcome> googleLogin(String googleAccessToken) async {
    final data = await _api.post('/google-login', body: {'token': googleAccessToken});
    final map = _asMap(data);
    if (map['status'] == 'requires_onboarding') {
      return GoogleLoginOutcome.needsOnboarding(GoogleOnboarding.fromJson(map));
    }
    final result = LoginResult.fromJson(map);
    await _persist(result);
    return GoogleLoginOutcome.loggedIn(result);
  }

  /// `POST /google-register` — wizard payload + `google_token` + `preferred_lang`.
  Future<LoginResult> googleRegister({
    required String googleToken,
    required RegistrationData data,
  }) async {
    final res = await _api.post(
      '/google-register',
      body: {'google_token': googleToken, ...data.toJson(includeCredentials: false)},
    );
    final result = LoginResult.fromJson(_asMap(res));
    await _persist(result);
    return result;
  }

  /// `POST /register` — returns the server message (an OTP is e-mailed).
  Future<String> register(RegistrationData data) async {
    final res = await _api.post('/register', body: data.toJson());
    return '${_asMap(res)['message'] ?? ''}';
  }

  /// `POST /verify-otp {email, otp_code}`.
  Future<String> verifyOtp(String email, String otpCode) async {
    final res = await _api.post('/verify-otp', body: {'email': email, 'otp_code': otpCode});
    return '${_asMap(res)['message'] ?? ''}';
  }

  /// `POST /resend-otp {email}`.
  Future<void> resendOtp(String email) =>
      _api.post('/resend-otp', body: {'email': email.trim()});

  /// `POST /forgot-password {email}`.
  Future<void> forgotPassword(String email) =>
      _api.post('/forgot-password', body: {'email': email.trim()});

  /// `POST /reset-password {email, otp_code, new_password}`.
  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) => _api.post(
    '/reset-password',
    body: {'email': email.trim(), 'otp_code': code, 'new_password': newPassword},
  );

  /// `GET /me` — the identity of the saved token.
  Future<LoginResult> me() async {
    final res = await _api.get('/me');
    final map = _asMap(res);
    return LoginResult.fromJson({...map, 'token': _session.tokenSync ?? ''});
  }

  /// `GET /credits/balance` → (ai_credits, team_credits).
  Future<(int, int)> balance() async {
    final map = _asMap(await _api.get('/credits/balance'));
    return (
      (map['ai_credits'] as num?)?.toInt() ?? 0,
      (map['team_credits'] as num?)?.toInt() ?? 0,
    );
  }

  /// `POST /logout-all` — signs out every session of this account.
  Future<void> logoutEverywhere() => _api.post('/logout-all');

  Future<void> logout() async {
    _api.reports.useUser(null);
    await _session.clear();
  }

  Future<void> _persist(LoginResult r) {
    if (r.token.isEmpty) throw const AppException('Unexpected server response');
    return _session.save(userId: r.userId, token: r.token, role: r.role);
  }

  Map<String, dynamic> _asMap(dynamic data) {
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    throw const AppException('Unexpected server response');
  }
}

/// Sign-up payload shared by `/register` and `/google-register`
/// (`RegisterRequest` / `GoogleRegisterRequest` in server-backend schemas).
class RegistrationData {
  const RegistrationData({
    required this.firstName,
    required this.lastName,
    required this.email,
    required this.password,
    required this.phoneNumber,
    required this.address,
    required this.dateOfBirth,
    required this.gender,
    this.entityType = 'Individual',
    this.companyName,
    this.farms,
    this.preferredLang = 'ar',
  });

  final String firstName;
  final String lastName;
  final String email;
  final String password;
  final String phoneNumber;
  final String address;

  /// `YYYY-MM-DD`.
  final String dateOfBirth;
  final String gender;
  final String entityType;
  final String? companyName;
  final List<Map<String, dynamic>>? farms;
  final String preferredLang;

  Map<String, dynamic> toJson({bool includeCredentials = true}) => {
    'first_name': firstName,
    'last_name': lastName,
    if (includeCredentials) 'email': email,
    if (includeCredentials) 'password': password,
    'phone_number': phoneNumber,
    'address': address,
    'entity_type': entityType,
    'company_name': entityType == 'Company' ? (companyName ?? '') : '',
    'date_of_birth': dateOfBirth,
    'gender': gender,
    'farms': farms,
    'preferred_lang': preferredLang,
  };
}
