import '../localization/app_lang.dart';

/// Port of the web `utils/validationRules.js` + `PasswordRules.jsx` +
/// `authContent.js#authErrorText`. Messages are verbatim from the web app.

enum FieldStatus { valid, warning, error }

class FieldResult {
  const FieldResult(this.status, [this.message = '']);
  static const valid = FieldResult(FieldStatus.valid);
  final FieldStatus status;
  final String message;
  bool get isError => status == FieldStatus.error;
  bool get isWarning => status == FieldStatus.warning;
}

class SmartRange {
  const SmartRange({
    required this.min,
    required this.max,
    this.warnLow,
    this.warnHigh,
    this.unit = '',
    this.warnMsgEn = '',
    this.warnMsgAr = '',
    required this.errorMsgEn,
    required this.errorMsgAr,
  });
  final double min;
  final double max;
  final double? warnLow;
  final double? warnHigh;
  final String unit;
  final String warnMsgEn;
  final String warnMsgAr;
  final String errorMsgEn;
  final String errorMsgAr;
}

const Map<String, SmartRange> smartRanges = {
  'pH': SmartRange(
    min: 0, max: 14, warnLow: 3, warnHigh: 10,
    warnMsgEn: 'Extreme pH — verify your measurement instrument.',
    warnMsgAr: 'حموضة شديدة — تحقق من جهاز القياس.',
    errorMsgEn: 'pH must be between 0 and 14.',
    errorMsgAr: 'يجب أن يكون الرقم الهيدروجيني بين 0 و 14.',
  ),
  'temperature': SmartRange(
    min: -10, max: 60, warnLow: 0, warnHigh: 50, unit: '°C',
    warnMsgEn: 'Unusually extreme temperature for agriculture.',
    warnMsgAr: 'درجة حرارة غير عادية للزراعة.',
    errorMsgEn: 'Temperature must be between -10°C and 60°C.',
    errorMsgAr: 'يجب أن تكون درجة الحرارة بين -10 و 60 درجة مئوية.',
  ),
  'humidity': SmartRange(
    min: 0, max: 100, warnLow: 5, warnHigh: 98, unit: '%',
    warnMsgEn: 'Humidity reading seems unusual — please verify.',
    warnMsgAr: 'قراءة الرطوبة غير عادية — يرجى التحقق.',
    errorMsgEn: 'Humidity must be between 0% and 100%.',
    errorMsgAr: 'يجب أن تكون الرطوبة بين 0% و 100%.',
  ),
  'nitrogen': SmartRange(
    min: 0, max: 800, warnHigh: 600, unit: 'mg/kg',
    warnMsgEn: 'Very high nitrogen — confirm lab results.',
    warnMsgAr: 'نيتروجين مرتفع جداً — تحقق من نتائج المختبر.',
    errorMsgEn: 'Nitrogen must be between 0 and 800 mg/kg.',
    errorMsgAr: 'يجب أن يكون النيتروجين بين 0 و 800.',
  ),
  'phosphorus': SmartRange(
    min: 0, max: 800, warnHigh: 600, unit: 'mg/kg',
    warnMsgEn: 'Very high phosphorus — confirm lab results.',
    warnMsgAr: 'فسفور مرتفع جداً — تحقق من نتائج المختبر.',
    errorMsgEn: 'Phosphorus must be between 0 and 800 mg/kg.',
    errorMsgAr: 'يجب أن يكون الفسفور بين 0 و 800.',
  ),
  'potassium': SmartRange(
    min: 0, max: 800, warnHigh: 600, unit: 'mg/kg',
    warnMsgEn: 'Very high potassium — confirm lab results.',
    warnMsgAr: 'بوتاسيوم مرتفع جداً — تحقق من نتائج المختبر.',
    errorMsgEn: 'Potassium must be between 0 and 800 mg/kg.',
    errorMsgAr: 'يجب أن يكون البوتاسيوم بين 0 و 800.',
  ),
  'soilMoisture': SmartRange(
    min: 0, max: 100, warnLow: 5, warnHigh: 95, unit: '%',
    warnMsgEn: 'Soil moisture seems unusual — verify sensor.',
    warnMsgAr: 'رطوبة التربة غير عادية — تحقق من المستشعر.',
    errorMsgEn: 'Soil moisture must be between 0% and 100%.',
    errorMsgAr: 'يجب أن تكون رطوبة التربة بين 0% و 100%.',
  ),
  'ec': SmartRange(
    min: 0, max: 20, warnHigh: 10, unit: 'dS/m',
    warnMsgEn: 'Very high EC — potential salinity issue.',
    warnMsgAr: 'موصلية كهربائية عالية جداً — مشكلة ملوحة محتملة.',
    errorMsgEn: 'EC must be between 0 and 20 dS/m.',
    errorMsgAr: 'يجب أن تكون الموصلية الكهربائية بين 0 و 20.',
  ),
  'rainfall': SmartRange(
    min: 0, max: 5000, warnHigh: 3000, unit: 'mm',
    warnMsgEn: 'Very high rainfall value — please verify.',
    warnMsgAr: 'كمية أمطار مرتفعة جداً — يرجى التحقق.',
    errorMsgEn: 'Rainfall must be between 0 and 5000 mm.',
    errorMsgAr: 'يجب أن تكون كمية الأمطار بين 0 و 5000 ملم.',
  ),
  'duration': SmartRange(
    min: 1, max: 1440, warnHigh: 720, unit: 'min',
    warnMsgEn: 'Duration exceeds 12 hours — is this intentional?',
    warnMsgAr: 'المدة تتجاوز 12 ساعة — هل هذا مقصود؟',
    errorMsgEn: 'Duration must be between 1 and 1440 minutes.',
    errorMsgAr: 'يجب أن تكون المدة بين 1 و 1440 دقيقة.',
  ),
};

const Map<String, String> fieldToRange = {
  'N': 'nitrogen', 'P': 'phosphorus', 'K': 'potassium',
  'temp': 'temperature', 'Temperature': 'temperature',
  'hum': 'humidity', 'Humidity': 'humidity',
  'ph': 'pH', 'pH': 'pH',
  'Rainfall': 'rainfall', 'rainfall': 'rainfall',
  'moisture': 'soilMoisture', 'Soil_Moisture': 'soilMoisture',
  'ec': 'ec', 'Electrochemical_Signal': 'ec',
  'ambient_temp': 'temperature', 'Ambient_Temperature': 'temperature',
  'soil_temp': 'temperature', 'Soil_Temperature': 'temperature',
  'nitrogen': 'nitrogen', 'Nitrogen_Level': 'nitrogen',
  'phosphorus': 'phosphorus', 'Phosphorus_Level': 'phosphorus',
  'potassium': 'potassium', 'Potassium_Level': 'potassium',
  'duration_minutes': 'duration',
};

const _mobileErrEn = 'Mobile number must be 7-15 digits.';
const _mobileErrAr = 'يجب أن يكون رقم الهاتف من 7 إلى 15 رقمًا.';

bool _ar(String? lang) => (lang ?? AppLang.current) != 'en';

/// Normalises Arabic-Indic / Persian digits and the Arabic decimal comma.
String normalizeDigits(String input) {
  const ar = '٠١٢٣٤٥٦٧٨٩';
  const fa = '۰۱۲۳۴۵۶۷۸۹';
  final b = StringBuffer();
  for (final ch in input.split('')) {
    final i = ar.indexOf(ch);
    final j = fa.indexOf(ch);
    if (i >= 0) {
      b.write(i);
    } else if (j >= 0) {
      b.write(j);
    } else if (ch == '٫') {
      b.write('.');
    } else {
      b.write(ch);
    }
  }
  return b.toString();
}

double? parseNum(String? value) {
  if (value == null) return null;
  final v = normalizeDigits(value.trim());
  if (v.isEmpty) return null;
  return double.tryParse(v);
}

/// `validateField(fieldKey, value, lang)` — empty is valid (optional fields).
FieldResult validateField(String fieldKey, String? value, {String? lang}) {
  final rangeKey = fieldToRange[fieldKey];
  if (rangeKey == null) return FieldResult.valid;
  final range = smartRanges[rangeKey]!;
  if (value == null || value.trim().isEmpty) return FieldResult.valid;
  final isAr = _ar(lang);
  final n = parseNum(value);
  if (n == null) {
    return FieldResult(FieldStatus.error, isAr ? 'يجب إدخال رقم صالح.' : 'Please enter a valid number.');
  }
  if (n < range.min || n > range.max) {
    return FieldResult(FieldStatus.error, isAr ? range.errorMsgAr : range.errorMsgEn);
  }
  if (range.warnLow != null && n < range.warnLow!) {
    return FieldResult(FieldStatus.warning, isAr ? range.warnMsgAr : range.warnMsgEn);
  }
  if (range.warnHigh != null && n > range.warnHigh!) {
    return FieldResult(FieldStatus.warning, isAr ? range.warnMsgAr : range.warnMsgEn);
  }
  return FieldResult.valid;
}

/// `isFormValid` — true when no field is in the error state.
bool isFormValid(Map<String, String?> data, Iterable<String> keys, {String? lang}) =>
    keys.every((k) => !validateField(k, data[k], lang: lang).isError);

/// `sanitizeMobile`: keep digits, `+`, `-`, spaces and parentheses.
String sanitizeMobile(String value) =>
    normalizeDigits(value).replaceAll(RegExp(r'[^0-9+\-\s()]'), '');

/// `validateMobile` — empty is valid.
FieldResult validateMobile(String? value, {String? lang}) {
  final isAr = _ar(lang);
  if (value == null || value.isEmpty) return FieldResult.valid;
  final digits = normalizeDigits(value).replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.length < 7 || digits.length > 15) {
    return FieldResult(FieldStatus.error, isAr ? _mobileErrAr : _mobileErrEn);
  }
  if (RegExp(r'[a-zA-Zا-ي]').hasMatch(value)) {
    return FieldResult(
      FieldStatus.error,
      isAr ? 'رقم الهاتف يجب أن يحتوي على أرقام فقط.' : 'Phone number must contain digits only.',
    );
  }
  return FieldResult.valid;
}

/// `computeAge(dateOfBirth)`.
int? computeAge(String? dateOfBirth) {
  if (dateOfBirth == null || dateOfBirth.isEmpty) return null;
  final dob = DateTime.tryParse(dateOfBirth);
  if (dob == null) return null;
  final today = DateTime.now();
  var age = today.year - dob.year;
  final monthDiff = today.month - dob.month;
  if (monthDiff < 0 || (monthDiff == 0 && today.day < dob.day)) age--;
  return age;
}

// ── Passwords ────────────────────────────────────────────────────────────────

final RegExp _hasLetter = RegExp(r'\p{L}', unicode: true);
final RegExp _hasDigit = RegExp(r'\p{Nd}', unicode: true);

/// Sign-up / reset rule (`PasswordRules.jsx`): 8+ chars, any-script letter
/// and digit — the same test the server applies.
bool passwordOk(String value) =>
    value.length >= 8 && _hasLetter.hasMatch(value) && _hasDigit.hasMatch(value);

bool passwordHasLength(String v) => v.length >= 8;
bool passwordHasLetter(String v) => _hasLetter.hasMatch(v);
bool passwordHasDigit(String v) => _hasDigit.hasMatch(v);

/// Profile change-password rule (ProfileView.js: ASCII letters and digits).
bool profilePasswordOk(String value) =>
    value.length >= 8 && RegExp(r'[A-Za-z]').hasMatch(value) && RegExp(r'\d').hasMatch(value);

bool isEmail(String value) =>
    RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value.trim());

// ── Auth error text (authContent.js) ─────────────────────────────────────────

class _AuthErr {
  const _AuthErr(this.first, this.second, this.ar, this.en);
  final String first;
  final String? second;
  final String ar;
  final String en;
}

const _authErrors = [
  _AuthErr('already registered', 'mobile', 'رقم الموبايل مسجّل من قبل. جرّب تسجيل الدخول.',
      'This phone number is already registered. Try signing in.'),
  _AuthErr('already registered', null, 'هذا البريد مسجّل من قبل. جرّب تسجيل الدخول.',
      'This e-mail is already registered. Try signing in.'),
  _AuthErr('invalid or expired', null, 'الرمز غير صحيح أو انتهت صلاحيته. اطلب رمزاً جديداً.',
      'That code is wrong or has expired. Ask for a new one.'),
  _AuthErr('at least 8 characters', null, 'كلمة المرور يجب ألا تقل عن 8 أحرف.',
      'The password must be at least 8 characters.'),
  _AuthErr('letters and numbers', null, 'كلمة المرور يجب أن تحتوي على حروف وأرقام.',
      'The password must contain letters and numbers.'),
  _AuthErr('date of birth', null, 'تاريخ الميلاد غير صحيح.', 'The date of birth is not valid.'),
  _AuthErr('google', null, 'هذا الحساب مسجّل بحساب Google. اضغط «الدخول بحساب Google».',
      'This account uses Google sign-in. Use "Continue with Google".'),
];

/// `authErrorText(err, lang)`. [statusCode] 0 / null with a network error
/// returns the (already localized) message unchanged.
String authErrorText(String message, int? statusCode, {bool isNetwork = false, String? lang}) {
  final ar = _ar(lang);
  if (isNetwork) return message;
  if (statusCode == 429) {
    final m = RegExp(r'(\d+)\s*minute').firstMatch(message)?.group(1);
    if (ar) {
      return m != null
          ? 'محاولات كثيرة. انتظر $m دقيقة ثم حاول مرة أخرى.'
          : 'محاولات كثيرة. انتظر قليلاً ثم حاول مرة أخرى.';
    }
    return message.isNotEmpty ? message : 'Too many attempts. Please wait and try again.';
  }
  final lower = message.toLowerCase();
  for (final e in _authErrors) {
    if (lower.contains(e.first) && (e.second == null || lower.contains(e.second!))) {
      return ar ? e.ar : e.en;
    }
  }
  if (ar) {
    return RegExp(r'[؀-ۿ]').hasMatch(message) ? message : 'حدث خطأ. حاول مرة أخرى.';
  }
  return message.isNotEmpty ? message : 'Something went wrong. Please try again.';
}
