/// The UI language the HTTP layer reports in `Accept-Language` and that
/// AI requests send as `lang`. Kept in sync by `SettingsCubit`.
///
/// The web app defaults to Arabic (`App.js`: `lang = "ar"`).
class AppLang {
  AppLang._();

  static String current = 'ar';

  static bool get isAr => current != 'en';
}
