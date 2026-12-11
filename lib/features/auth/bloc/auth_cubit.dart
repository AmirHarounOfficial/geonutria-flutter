import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/error/app_exception.dart';
import '../../../core/network/app_events.dart';
import '../../../core/settings/settings_cubit.dart';
import '../../../core/storage/secure_session.dart';
import '../data/auth_models.dart';
import '../data/auth_repository.dart';

enum AuthStatus { unknown, authenticated, unauthenticated }

class AuthState extends Equatable {
  const AuthState({
    this.status = AuthStatus.unknown,
    this.userId,
    this.role,
    this.adminFlag = false,
    this.aiCredits = 0,
    this.teamCredits = 0,
    this.picture,
    this.name,
    this.email,
    this.defaultFarmId,
    this.isGoogle = false,
    this.hasPassword = true,
    this.sessionExpired = false,
  });

  final AuthStatus status;
  final int? userId;
  final String? role;
  final bool adminFlag;
  final int aiCredits;
  final int teamCredits;
  final String? picture;
  final String? name;
  final String? email;
  final int? defaultFarmId;
  final bool isGoogle;
  final bool hasPassword;

  /// True right after a 401 signed the user out (the login screen shows
  /// "Your session ended. Please sign in again.").
  final bool sessionExpired;

  /// `isAdmin = !!json.is_admin || json.role === 'Admin'`.
  bool get isAdmin => adminFlag || role == 'Admin';

  AuthState copyWith({
    AuthStatus? status,
    int? userId,
    String? role,
    bool? adminFlag,
    int? aiCredits,
    int? teamCredits,
    String? picture,
    String? name,
    String? email,
    int? defaultFarmId,
    bool? isGoogle,
    bool? hasPassword,
    bool? sessionExpired,
  }) => AuthState(
    status: status ?? this.status,
    userId: userId ?? this.userId,
    role: role ?? this.role,
    adminFlag: adminFlag ?? this.adminFlag,
    aiCredits: aiCredits ?? this.aiCredits,
    teamCredits: teamCredits ?? this.teamCredits,
    picture: picture ?? this.picture,
    name: name ?? this.name,
    email: email ?? this.email,
    defaultFarmId: defaultFarmId ?? this.defaultFarmId,
    isGoogle: isGoogle ?? this.isGoogle,
    hasPassword: hasPassword ?? this.hasPassword,
    sessionExpired: sessionExpired ?? this.sessionExpired,
  );

  @override
  List<Object?> get props => [
    status, userId, role, adminFlag, aiCredits, teamCredits, picture, name,
    email, defaultFarmId, isGoogle, hasPassword, sessionExpired,
  ];
}

/// Global session + live credit balances (App.js `applyIdentity`,
/// `credits-updated`, `refresh-credits`, `session-expired`, `profile-updated`).
/// The server is the only one that charges: balances come from response
/// headers and `GET /credits/balance`, never from client-side guesses.
class AuthCubit extends Cubit<AuthState> {
  AuthCubit(this._repo, this._session, [this._settings]) : super(const AuthState()) {
    _subs.addAll([
      AppEvents.on<CreditsUpdated>((e) {
        if (state.status != AuthStatus.authenticated) return;
        emit(state.copyWith(aiCredits: e.aiCredits, teamCredits: e.teamCredits));
      }),
      AppEvents.on<RefreshCredits>((_) => refreshCredits()),
      AppEvents.on<SessionExpired>((_) => _expire()),
      AppEvents.on<ProfileUpdated>((e) {
        emit(state.copyWith(name: e.name, picture: e.picture));
      }),
    ]);
  }

  final AuthRepository _repo;
  final SecureSession _session;
  final SettingsCubit? _settings;
  final List<StreamSubscription<dynamic>> _subs = [];

  /// Restore the saved token with `GET /me` (App.js boot).
  Future<void> bootstrap() async {
    try {
      await _session.load();
    } catch (_) {
      emit(state.copyWith(status: AuthStatus.unauthenticated));
      return;
    }
    if (!_session.isLoggedIn) {
      emit(state.copyWith(status: AuthStatus.unauthenticated));
      return;
    }
    try {
      final me = await _repo.me();
      _applyIdentity(me);
    } on NetworkException {
      // Offline at launch: keep the saved session; calls retry when online.
      String? role;
      try {
        role = await _session.role;
      } catch (_) {}
      emit(state.copyWith(status: AuthStatus.authenticated, userId: _session.userId, role: role));
    } catch (_) {
      await _repo.logout();
      emit(const AuthState(status: AuthStatus.unauthenticated));
    }
  }

  void forceUnauthenticated() {
    emit(const AuthState(status: AuthStatus.unauthenticated));
  }

  /// `completeLogin(json)`.
  void onAuthenticated(LoginResult r) => _applyIdentity(r);

  void _applyIdentity(LoginResult r) {
    emit(AuthState(
      status: AuthStatus.authenticated,
      userId: r.userId,
      role: r.role,
      adminFlag: r.isAdmin,
      aiCredits: r.aiCredits,
      teamCredits: r.teamCredits,
      picture: r.picture,
      name: r.name,
      email: r.email,
      defaultFarmId: r.defaultFarmId,
      isGoogle: r.isGoogle,
      hasPassword: r.hasPassword,
    ));
    _session.saveRole(r.role);
    _settings?.applyFromServer(lang: r.preferredLang, theme: r.uiTheme);
  }

  /// `refreshBalance()` = `GET /credits/balance`.
  Future<void> refreshCredits() async {
    if (state.status != AuthStatus.authenticated) return;
    try {
      final b = await _repo.balance();
      emit(state.copyWith(aiCredits: b.$1, teamCredits: b.$2));
    } catch (_) {
      // Non-fatal; keep last known balances.
    }
  }

  /// Older call sites reported a spend here. The server now reports the real
  /// balance in response headers, so this only re-reads it.
  void onCreditsSpent([int amount = 0]) => refreshCredits();

  void updateIdentity({String? name, String? picture, int? defaultFarmId, bool? hasPassword}) {
    emit(state.copyWith(
      name: name,
      picture: picture,
      defaultFarmId: defaultFarmId,
      hasPassword: hasPassword,
    ));
  }

  Future<void> _expire() async {
    if (state.status != AuthStatus.authenticated) return;
    await _repo.logout();
    emit(const AuthState(status: AuthStatus.unauthenticated, sessionExpired: true));
  }

  void clearSessionExpiredNotice() {
    if (state.sessionExpired) emit(state.copyWith(sessionExpired: false));
  }

  Future<void> logout() async {
    await _repo.logout();
    emit(const AuthState(status: AuthStatus.unauthenticated));
  }

  @override
  Future<void> close() {
    for (final s in _subs) {
      s.cancel();
    }
    return super.close();
  }
}
