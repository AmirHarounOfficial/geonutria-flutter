import 'package:equatable/equatable.dart';

/// Identity returned by `/login`, `/google-login`, `/google-register`
/// (`issue_login_payload`) and `/me`.
class LoginResult extends Equatable {
  const LoginResult({
    required this.token,
    required this.userId,
    required this.aiCredits,
    required this.teamCredits,
    this.role,
    this.isAdmin = false,
    this.name,
    this.email,
    this.picture,
    this.defaultFarmId,
    this.preferredLang,
    this.uiTheme,
    this.isGoogle = false,
    this.hasPassword = true,
  });

  final String token;
  final int userId;
  final int aiCredits;
  final int teamCredits;
  final String? role;
  final bool isAdmin;
  final String? name;
  final String? email;
  final String? picture;
  final int? defaultFarmId;
  final String? preferredLang;
  final String? uiTheme;
  final bool isGoogle;
  final bool hasPassword;

  /// Kept for older call sites.
  String? get locale => preferredLang;

  factory LoginResult.fromJson(Map<String, dynamic> j) => LoginResult(
    token: '${j['token'] ?? ''}',
    userId: (j['user_id'] as num).toInt(),
    aiCredits: (j['ai_credits'] as num?)?.toInt() ?? 0,
    teamCredits: (j['team_credits'] as num?)?.toInt() ?? 0,
    role: j['role'] as String?,
    // `isAdmin = !!json.is_admin || json.role === 'Admin'` (App.js).
    isAdmin: j['is_admin'] == true || j['role'] == 'Admin',
    name: j['name'] as String?,
    email: j['email'] as String?,
    picture: j['picture'] as String?,
    defaultFarmId: (j['default_farm_id'] as num?)?.toInt(),
    preferredLang: j['preferred_lang'] as String?,
    uiTheme: j['ui_theme'] as String?,
    isGoogle: j['is_google'] == true,
    hasPassword: j['has_password'] != false,
  );

  @override
  List<Object?> get props => [token, userId, aiCredits, teamCredits, role, isAdmin];
}

/// Returned by `/google-login` when the Google account is new and the backend
/// asks the client to complete onboarding (`status == requires_onboarding`).
class GoogleOnboarding extends Equatable {
  const GoogleOnboarding({
    required this.email,
    required this.givenName,
    required this.familyName,
    required this.picture,
    required this.googleToken,
    this.locale,
  });

  final String email;
  final String givenName;
  final String familyName;
  final String picture;
  final String googleToken;
  final String? locale;

  factory GoogleOnboarding.fromJson(Map<String, dynamic> j) => GoogleOnboarding(
    email: '${j['email'] ?? ''}',
    givenName: '${j['given_name'] ?? ''}',
    familyName: '${j['family_name'] ?? ''}',
    picture: '${j['picture'] ?? ''}',
    googleToken: '${j['google_token'] ?? ''}',
    locale: j['locale'] as String?,
  );

  @override
  List<Object?> get props => [email, googleToken];
}

/// Wrapper for `/google-login`, which either logs in or requests onboarding.
class GoogleLoginOutcome {
  GoogleLoginOutcome.loggedIn(this.login) : onboarding = null;
  GoogleLoginOutcome.needsOnboarding(this.onboarding) : login = null;

  final LoginResult? login;
  final GoogleOnboarding? onboarding;

  bool get requiresOnboarding => onboarding != null;
}
