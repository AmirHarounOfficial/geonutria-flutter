import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../config/app_themes.dart';
import '../localization/app_lang.dart';
import '../network/api_client.dart';
import '../storage/secure_session.dart';

class SettingsState extends Equatable {
  const SettingsState({required this.locale, required this.themeId});

  final Locale locale;

  /// One of the 8 web theme ids ([appPalettes]).
  final String themeId;

  AppPalette get palette => paletteById(themeId);
  bool get isDark => palette.dark;
  ThemeMode get themeMode => isDark ? ThemeMode.dark : ThemeMode.light;
  bool get isAr => locale.languageCode == 'ar';

  SettingsState copyWith({Locale? locale, String? themeId}) =>
      SettingsState(locale: locale ?? this.locale, themeId: themeId ?? this.themeId);

  @override
  List<Object?> get props => [locale, themeId];
}

/// Language + theme, persisted locally and — when signed in — on the account
/// (`PUT /profile/update {preferred_lang}` / `{ui_theme}`), like `App.js`.
class SettingsCubit extends Cubit<SettingsState> {
  SettingsCubit(this._session, [this._api])
    : super(const SettingsState(locale: Locale('ar'), themeId: defaultLightTheme));

  final SecureSession _session;
  final ApiClient? _api;

  static const _kLastLight = 'gn_theme_light';
  static const _kLastDark = 'gn_theme_dark';

  Future<void> load() async {
    final localeCode = await _session.readLocale();
    var themeId = await _session.readThemeId();
    if (!isValidThemeId(themeId)) {
      // Legacy: the old build stored 'light'/'dark'/'system'.
      final legacy = await _session.readThemeMode();
      themeId = legacy == 'dark' ? defaultDarkTheme : defaultLightTheme;
    }
    final code = localeCode == 'en' ? 'en' : 'ar';
    AppLang.current = code;
    emit(SettingsState(locale: Locale(code), themeId: themeId!));
  }

  bool get _signedIn => (_api?.token ?? '').isNotEmpty;

  void _syncProfile(Map<String, dynamic> body) {
    if (!_signedIn) return;
    // Fire-and-forget, exactly like the web app.
    _api!.put('/profile/update', body: body).catchError((_) => null);
  }

  Future<void> setLocale(String code, {bool sync = true}) async {
    if (code != 'en' && code != 'ar') return;
    AppLang.current = code;
    await _session.writeLocale(code);
    emit(state.copyWith(locale: Locale(code)));
    if (sync) _syncProfile({'preferred_lang': code});
  }

  Future<void> toggleLocale() => setLocale(state.isAr ? 'en' : 'ar');

  /// `chooseTheme(id)`.
  Future<void> setTheme(String id, {bool sync = true}) async {
    if (!isValidThemeId(id)) return;
    final p = paletteById(id);
    await _session.writeThemeId(id);
    await _session.writeValue(p.dark ? _kLastDark : _kLastLight, id);
    emit(state.copyWith(themeId: id));
    if (sync) _syncProfile({'ui_theme': id});
  }

  /// Light/Dark segmented control: jump to the last theme used in that mode.
  Future<void> setMode(bool dark) async {
    if (dark == state.isDark) return;
    final last = await _session.readValue(dark ? _kLastDark : _kLastLight);
    final id = isValidThemeId(last) && paletteById(last).dark == dark
        ? last!
        : (dark ? defaultDarkTheme : defaultLightTheme);
    await setTheme(id);
  }

  Future<void> toggleTheme() => setMode(!state.isDark);

  /// Apply `preferred_lang` / `ui_theme` from `/login` or `/me` without
  /// echoing them back to the server.
  Future<void> applyFromServer({String? lang, String? theme}) async {
    if (lang == 'en' || lang == 'ar') await setLocale(lang!, sync: false);
    if (isValidThemeId(theme)) await setTheme(theme!, sync: false);
  }
}
