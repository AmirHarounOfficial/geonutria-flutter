import 'package:flutter/material.dart';

import '../../../core/localization/web_t.dart';

/// Words and services shown on the sign-in / sign-up screens
/// (web `components/auth/authContent.js`, `AUTH_FEATURES` + `AUTH_TXT`).

class AuthFeature {
  const AuthFeature({
    required this.id,
    required this.icon,
    required this.hue,
    required this.en,
    required this.ar,
    this.spotEn,
    this.spotAr,
  });

  final String id;
  final IconData icon;
  final Color hue;

  /// `[title, description]`.
  final List<String> en;
  final List<String> ar;

  /// Sample card shown on the farm picture (`spot`); example values, not live.
  final List<String>? spotEn;
  final List<String>? spotAr;

  String title(BuildContext c) => c.l(en[0], ar[0]);
  String desc(BuildContext c) => c.l(en[1], ar[1]);
  List<String>? spot(BuildContext c) => c.isArabic ? spotAr : spotEn;
}

/// `HUE_RGB`.
const _leaf = Color.fromARGB(255, 34, 160, 84);
const _water = Color.fromARGB(255, 22, 151, 222);
const _emerald = Color.fromARGB(255, 13, 165, 120);
const _sky = Color.fromARGB(255, 75, 116, 230);
const _violet = Color.fromARGB(255, 134, 92, 240);
const _amber = Color.fromARGB(255, 226, 142, 22);
const _rose = Color.fromARGB(255, 226, 73, 98);
const _indigo = Color.fromARGB(255, 94, 98, 226);

const authHueLeaf = _leaf;
const authHueWater = _water;
const authHueSky = _sky;

const authFeatures = <AuthFeature>[
  AuthFeature(
    id: 'sensors', icon: Icons.speed_rounded, hue: _leaf,
    ar: ['حساسات وتنبيهات', 'اعرف رطوبة وحرارة أرضك، ويوصلك تنبيه لو فيه مشكلة'],
    en: ['Sensors & alerts', 'Live soil moisture and temperature, and an alert when something is wrong'],
  ),
  AuthFeature(
    id: 'irrigation', icon: Icons.water_drop_outlined, hue: _water,
    ar: ['الري الذكي', 'شغّل الري من موبايلك أو اضبطه بمواعيد تلقائية'],
    en: ['Smart irrigation', 'Start irrigation from your phone or put it on a schedule'],
  ),
  AuthFeature(
    id: 'leaf', icon: Icons.document_scanner_outlined, hue: _emerald,
    ar: ['طبيب النبات', 'صوّر الورقة واعرف المرض وعلاجه'],
    en: ['Plant doctor', 'Photograph a leaf to get the disease and its treatment'],
    spotAr: ['نتيجة الفحص', 'الورقة سليمة'], spotEn: ['Scan result', 'Healthy leaf'],
  ),
  AuthFeature(
    id: 'satellite', icon: Icons.satellite_alt_outlined, hue: _sky,
    ar: ['صور الأقمار الصناعية', 'تابع صحة زرعك من الفضاء وأنت في مكانك'],
    en: ['Satellite view', 'Follow your crop health from space'],
  ),
  AuthFeature(
    id: 'advisor', icon: Icons.smart_toy_outlined, hue: _violet,
    ar: ['المستشار الزراعي', 'اسأل عن أي مشكلة واحصل على الحل في ثوانٍ'],
    en: ['AI agronomist', 'Ask about any problem and get an answer in seconds'],
    spotAr: ['المستشار الزراعي', 'أفضل وقت للري: الفجر'], spotEn: ['AI agronomist', 'Best time to irrigate: dawn'],
  ),
  AuthFeature(
    id: 'crops', icon: Icons.grass_rounded, hue: _amber,
    ar: ['المحصول والإنتاج', 'أنسب محصول لأرضك وكمية الإنتاج المتوقعة'],
    en: ['Crop & yield', 'The best crop for your land and the harvest to expect'],
    spotAr: ['المحصول المناسب', 'قمح'], spotEn: ['Recommended crop', 'Wheat'],
  ),
  AuthFeature(
    id: 'pesticide', icon: Icons.science_outlined, hue: _rose,
    ar: ['مستشار المبيدات', 'المبيد المناسب والجرعة الصحيحة لكل آفة'],
    en: ['Pesticide advisor', 'The right product and dose for each pest'],
    spotAr: ['الجرعة الموصى بها', '2 مل لكل لتر'], spotEn: ['Recommended dose', '2 ml per litre'],
  ),
  AuthFeature(
    id: 'accounts', icon: Icons.calculate_outlined, hue: _indigo,
    ar: ['الحسابات والتقارير', 'احسب مصاريفك وأرباحك واطبع تقرير مزرعتك'],
    en: ['Accounts & reports', 'Track costs and profit, and print your farm report'],
    spotAr: ['تقرير الموسم', 'جاهز للطباعة'], spotEn: ['Season report', 'Ready to print'],
  ),
];

/// `AUTH_TXT` (key → [en, ar]).
const Map<String, List<String>> _authTxt = {
  'headline0': ['Your whole farm,', 'مزرعتك كلها'],
  'headline1': ['in your pocket', 'في موبايلك'],
  'sub': ['Watch your land, run irrigation and ask the expert — any time, anywhere.',
      'تابع أرضك، شغّل الري، واسأل الخبير — في أي وقت ومن أي مكان.'],
  'services': ['Everything your farm needs in one place', 'كل ما تحتاجه مزرعتك في مكان واحد'],
  'sceneAlt': ['Drawing of a small farm with a sensor, a sprinkler and a satellite watching the crops.',
      'رسم لمزرعة صغيرة فيها حساس، رشاش ري، وقمر صناعي يتابع الزرع.'],
  'langName': ['العربية', 'English'],
  'toDark': ['Dark mode', 'الوضع الليلي'],
  'toLight': ['Light mode', 'الوضع النهاري'],
  'welcome': ['Welcome', 'أهلاً بك'],
  'welcomeSub': ['Sign in and check on your farm', 'سجّل دخولك وتابع مزرعتك'],
  'email': ['Email address', 'البريد الإلكتروني'],
  'password': ['Password', 'كلمة المرور'],
  'showPassword': ['Show password', 'إظهار كلمة المرور'],
  'hidePassword': ['Hide password', 'إخفاء كلمة المرور'],
  'forgot': ['Forgot your password?', 'نسيت كلمة المرور؟'],
  'signIn': ['Sign in', 'دخول'],
  'signingIn': ['Signing in…', 'جارٍ الدخول…'],
  'or': ['or', 'أو'],
  'google': ['Continue with Google', 'الدخول بحساب Google'],
  'newHere': ['New to GeoNutria?', 'أول مرة تستخدم جيونوتريا؟'],
  'createAccount': ['Create an account', 'إنشاء حساب جديد'],
  'freeNote': ['Signing up is free and comes with gift credits to try the AI services.',
      'التسجيل مجاني، ومعه رصيد هدية لتجربة خدمات الذكاء الاصطناعي.'],
  'otpTitle': ['Confirm your account', 'تأكيد الحساب'],
  'otpSub': ['Enter the 6-digit code sent to your e-mail', 'اكتب الرمز المكوّن من 6 أرقام المرسل إلى بريدك'],
  'otpLabel': ['Confirmation code', 'رمز التأكيد'],
  'verify': ['Confirm and activate', 'تأكيد وتفعيل الحساب'],
  'verifying': ['Confirming…', 'جارٍ التأكيد…'],
  'noCode': ["Didn't get the code?", 'لم يصلك الرمز؟'],
  'resend': ['Send again', 'إعادة الإرسال'],
  'resent': ['We sent a new code to your e-mail.', 'أرسلنا رمزاً جديداً إلى بريدك.'],
  'backToLogin': ['Back to sign in', 'رجوع لتسجيل الدخول'],
  'checkSpam': ['If you cannot find the message, look in your spam folder.',
      'لو لم تجد الرسالة، افتح مجلد الرسائل غير المرغوبة (Spam).'],
  'forgotTitle': ['Reset your password', 'استرجاع كلمة المرور'],
  'forgotSub': ['Enter your e-mail and we will send you a code to change your password.',
      'اكتب بريدك الإلكتروني، وسنرسل لك رمزاً لتغيير كلمة المرور.'],
  'sendCode': ['Send the code', 'إرسال الرمز'],
  'sending': ['Sending…', 'جارٍ الإرسال…'],
  'resetTitle': ['New password', 'كلمة مرور جديدة'],
  'resetSub': ['Enter the code from the e-mail, then your new password.',
      'اكتب الرمز الذي وصلك على البريد، ثم كلمة المرور الجديدة.'],
  'newPassword': ['New password', 'كلمة المرور الجديدة'],
  'savePassword': ['Save password', 'حفظ كلمة المرور'],
  'saving': ['Saving…', 'جارٍ الحفظ…'],
  'resetSent': ['If that e-mail is registered, a code will arrive within minutes.',
      'لو البريد مسجّل عندنا، سيصلك رمز خلال دقائق.'],
  'resetDone': ['Password changed. You can sign in now.', 'تم تغيير كلمة المرور. سجّل دخولك الآن.'],
  'rights': ['GeoNutria — smart farming', 'جيونوتريا — الزراعة الذكية'],
  // FarmScene CHIP_TXT
  'moisture': ['Soil moisture', 'رطوبة التربة'],
  'irrigating': ['Irrigation on', 'الري يعمل'],
  'left': ['left', 'متبقي'],
  'health': ['Crop health', 'صحة الزرع'],
  'excellent': ['Excellent', 'ممتازة'],
  // Required-field bubble (browser `required` validation).
  'required': ['required', 'مطلوب'],
};

extension AuthTxtX on BuildContext {
  /// Sign-in screen copy (`AUTH_TXT[lang][key]`).
  String at(String key) {
    final v = _authTxt[key];
    if (v == null) return key;
    return l(v[0], v[1]);
  }

  /// `resendIn(s)`.
  String atResendIn(int s) => l('Send again in ${s}s', 'إعادة الإرسال بعد $s ثانية');
}
