import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/config/app_themes.dart';
import '../../../core/localization/web_t.dart';
import '../../../core/validation/validation_rules.dart';
import '../../../core/widgets/map_location_picker.dart';
import '../../../core/widgets/validated_field.dart';
import 'farm_context_fields.dart';

/// Web `components/OnboardingWizard.jsx` `TXT` (key → [en, ar]).
const Map<String, List<String>> _txt = {
  'titleGoogle': ['Complete your profile', 'أكمل بيانات حسابك'],
  'title': ['Create an account', 'إنشاء حساب جديد'],
  'lead': ['Three short steps and you are in', 'ثلاث خطوات بسيطة وتبدأ'],
  'step0': ['Your details', 'بياناتك'],
  'step1': ['About you', 'عنك'],
  'step2': ['Your farm', 'مزرعتك'],
  'firstName': ['First name', 'الاسم الأول'],
  'lastName': ['Last name', 'اسم العائلة'],
  'email': ['Email address', 'البريد الإلكتروني'],
  'emailHint': ['We will send your confirmation code to it.', 'سنرسل عليه رمز تأكيد الحساب.'],
  'password': ['Password', 'كلمة المرور'],
  'showPassword': ['Show password', 'إظهار كلمة المرور'],
  'hidePassword': ['Hide password', 'إخفاء كلمة المرور'],
  'ruleLength': ['8 characters or more', '8 أحرف أو أكثر'],
  'ruleLetter': ['Has letters', 'فيها حروف'],
  'ruleDigit': ['Has numbers', 'فيها أرقام'],
  'phone': ['Phone number', 'رقم الموبايل'],
  'address': ['Address', 'العنوان'],
  'addressHint': ['Example: Beheira - Wadi El Natrun', 'مثال: البحيرة - وادي النطرون'],
  'entity': ['Account type', 'نوع الحساب'],
  'individual': ['Individual', 'فرد'],
  'company': ['Company', 'شركة'],
  'companyName': ['Company name', 'اسم الشركة'],
  'dob': ['Date of birth', 'تاريخ الميلاد'],
  'gender': ['Gender', 'النوع'],
  'male': ['Male', 'ذكر'],
  'female': ['Female', 'أنثى'],
  'farmsTitle': ['Add your farm', 'أضف مزرعتك'],
  'farmsHint': ['This step is optional: you can skip it and add farms later from your profile.',
      'الخطوة دي اختيارية: تقدر تتخطاها وتضيف مزارعك بعدين من «الملف الشخصي».'],
  'removeFarm': ['Remove farm', 'حذف المزرعة'],
  'farmName': ['Farm name', 'اسم المزرعة'],
  'area': ['Total area (feddan)', 'المساحة (فدان)'],
  'crops': ['Crops planted', 'المحاصيل المزروعة'],
  'cropName': ['Crop name (e.g. Wheat)', 'اسم المحصول (مثال: قمح)'],
  'cropArea': ['Feddan', 'فدان'],
  'removeCrop': ['Remove crop', 'حذف المحصول'],
  'isTree': ['Is this a tree/palm crop?', 'محصول أشجار أو نخيل؟'],
  'treeName': ['Tree/palm name', 'اسم الشجرة/النخلة'],
  'treeCode': ['Code', 'الكود'],
  'removeTree': ['Remove', 'حذف'],
  'addTree': ['Add tree/palm', 'إضافة شجرة/نخلة'],
  'addCrop': ['Add another crop', 'إضافة محصول آخر'],
  'context': ['Farm details for the AI', 'بيانات المزرعة للذكاء الاصطناعي'],
  'location': ['Farm location on the map', 'موقع المزرعة على الخريطة'],
  'addFarm': ['Add another farm', 'إضافة مزرعة أخرى'],
  'back': ['Back', 'رجوع'],
  'cancel': ['I have an account', 'عندي حساب'],
  'next': ['Next', 'التالي'],
  'finish': ['Complete setup', 'إنهاء التسجيل'],
  'finishing': ['Creating your account…', 'جارٍ إنشاء الحساب…'],
  'required': ['required', 'مطلوب'],
};

extension _WizTxt on BuildContext {
  String w(String key) {
    final v = _txt[key]!;
    return l(v[0], v[1]);
  }
}

/// 3-step sign-up wizard (web `OnboardingWizard`): 1) your details, 2) about
/// you, 3) optional farms. Used for e-mail sign-up and for completing a
/// Google sign-up ([isGoogleMode]). [onSubmit] receives the cleaned payload
/// (same shape the web posts, without `preferred_lang`).
class OnboardingWizard extends StatefulWidget {
  const OnboardingWizard({
    super.key,
    required this.onSubmit,
    required this.onCancel,
    this.isGoogleMode = false,
    this.initialFirstName = '',
    this.initialLastName = '',
    this.initialEmail = '',
    this.busy = false,
  });

  final ValueChanged<Map<String, dynamic>> onSubmit;
  final VoidCallback onCancel;
  final bool isGoogleMode;
  final String initialFirstName;
  final String initialLastName;
  final String initialEmail;
  final bool busy;

  @override
  State<OnboardingWizard> createState() => _OnboardingWizardState();
}

class _OnboardingWizardState extends State<OnboardingWizard> {
  final _topKey = GlobalKey();
  final _formKey = GlobalKey<FormState>();
  int _step = 1;
  bool _showPassword = false;

  late final _firstName = TextEditingController(text: widget.initialFirstName);
  late final _lastName = TextEditingController(text: widget.initialLastName);
  late final _email = TextEditingController(text: widget.initialEmail);
  final _password = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  final _companyName = TextEditingController();
  final _dob = TextEditingController();

  String _entityType = 'Individual';
  String _gender = 'Male';
  final List<_FarmDraft> _farms = [_FarmDraft()];

  @override
  void dispose() {
    for (final c in [_firstName, _lastName, _email, _password, _phone, _address, _companyName, _dob]) {
      c.dispose();
    }
    for (final f in _farms) {
      f.dispose();
    }
    super.dispose();
  }

  void _toTop() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _topKey.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 300));
      }
    });
  }

  void _nextStep() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_step == 2 && _entityType == 'Company' && _companyName.text.isEmpty) return;
    setState(() => _step = (_step + 1).clamp(1, 3));
    _toTop();
  }

  void _prevStep() {
    setState(() => _step = (_step - 1).clamp(1, 3));
    _toTop();
  }

  /// Payload clean-up exactly as the web `handleSubmit`.
  void _submit() {
    if (widget.busy) return;
    final farms = <Map<String, dynamic>>[];
    for (final f in _farms) {
      if (f.name.text.trim().isEmpty && f.lat == null) continue;
      final crops = <Map<String, dynamic>>[];
      for (final c in f.crops) {
        if (c.name.text.trim().isEmpty) continue;
        crops.add({
          'crop_name': c.name.text.trim(),
          'planted_area': c.area.text.isNotEmpty ? (parseNum(c.area.text) ?? 0.0) : 0.0,
          'is_tree': c.isTree,
          'trees': c.isTree
              ? [
                  for (final t in c.trees)
                    if (t.name.text.trim().isNotEmpty)
                      {'tree_name': t.name.text.trim(), 'tree_code': t.code.text.trim()},
                ]
              : <Map<String, dynamic>>[],
        });
      }
      final ctx = {
        for (final e in f.context.entries)
          if (e.value.isNotEmpty) e.key: e.value,
      };
      farms.add({
        'farm_name': f.name.text,
        'area': f.area.text.isNotEmpty ? (parseNum(f.area.text) ?? 0.0) : 0.0,
        'latitude': f.lat,
        'longitude': f.lng,
        'crops': crops,
        if (ctx.isNotEmpty) 'context': ctx,
      });
    }
    widget.onSubmit({
      'first_name': _firstName.text,
      'last_name': _lastName.text,
      'email': _email.text,
      'password': _password.text,
      'phone_number': _phone.text,
      'address': _address.text,
      'entity_type': _entityType,
      'company_name': _companyName.text,
      'date_of_birth': _dob.text,
      'gender': _gender,
      'farms': farms.isEmpty ? null : farms,
    });
  }

  /// Removes a draft row, disposing its controllers after the frame that
  /// stops using them.
  void _remove(_Disposable Function() take) {
    late final _Disposable gone;
    setState(() => gone = take());
    WidgetsBinding.instance.addPostFrameCallback((_) => gone.dispose());
  }

  String? _required(String? v) => (v == null || v.isEmpty) ? context.w('required') : null;

  Future<void> _pickDob() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final current = DateTime.tryParse(_dob.text);
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? DateTime(today.year - 30, today.month, today.day),
      firstDate: DateTime(1900, 1, 1),
      lastDate: today,
      initialEntryMode: DatePickerEntryMode.calendar,
      helpText: context.w('dob'),
    );
    if (picked == null) return;
    String two(int n) => n.toString().padLeft(2, '0');
    setState(() => _dob.text = '${picked.year}-${two(picked.month)}-${two(picked.day)}');
  }

  Widget _label(String text, {bool required = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text.rich(
        TextSpan(children: [
          TextSpan(text: text),
          if (required)
            const TextSpan(text: ' *', style: TextStyle(color: Color(0xFFF43F5E))),
        ]),
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
      ),
    );
  }

  Widget _field({
    required String label,
    required TextEditingController controller,
    bool required = true,
    IconData? icon,
    String? hint,
    TextInputType? keyboard,
    bool ltr = false,
    bool readOnly = false,
    List<String>? autofill,
    String? Function(String?)? validator,
    Widget? suffix,
    bool obscure = false,
    ValueChanged<String>? onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _label(label, required: required),
        TextFormField(
          controller: controller,
          readOnly: readOnly,
          obscureText: obscure,
          keyboardType: keyboard,
          autofillHints: autofill,
          textDirection: ltr ? TextDirection.ltr : null,
          autocorrect: !ltr,
          enableSuggestions: !ltr,
          onChanged: onChanged,
          decoration: InputDecoration(
            hintText: hint,
            prefixIcon: icon == null ? null : Icon(icon, size: 19),
            suffixIcon: suffix,
          ),
          validator: validator ?? (required ? _required : null),
        ),
      ],
    );
  }

  Widget _segmented<T>(T value, List<(T, String, IconData?)> options, ValueChanged<T> onChanged) {
    return SegmentedButton<T>(
      showSelectedIcon: false,
      segments: [
        for (final (id, text, icon) in options)
          ButtonSegment<T>(value: id, label: Text(text), icon: icon == null ? null : Icon(icon, size: 17)),
      ],
      selected: {value},
      onSelectionChanged: (s) => onChanged(s.first),
    );
  }

  // ── Steps ────────────────────────────────────────────────────────────────

  Widget _step1() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _field(
                label: context.w('firstName'),
                controller: _firstName,
                autofill: const [AutofillHints.givenName],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _field(
                label: context.w('lastName'),
                controller: _lastName,
                autofill: const [AutofillHints.familyName],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _field(
          label: context.w('email'),
          controller: _email,
          icon: Icons.mail_outline,
          keyboard: TextInputType.emailAddress,
          ltr: true,
          readOnly: widget.isGoogleMode,
          autofill: const [AutofillHints.email],
          // `type=email required`.
          validator: (v) {
            if (v == null || v.isEmpty) return context.w('required');
            if (!isEmail(v)) return context.l('Enter a valid e-mail address.', 'اكتب بريداً إلكترونياً صحيحاً.');
            return null;
          },
        ),
        if (!widget.isGoogleMode)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(context.w('emailHint'), style: Theme.of(context).textTheme.bodySmall),
          ),
        if (!widget.isGoogleMode) ...[
          const SizedBox(height: 16),
          _field(
            label: context.w('password'),
            controller: _password,
            icon: Icons.lock_outline,
            ltr: true,
            obscure: !_showPassword,
            autofill: const [AutofillHints.newPassword],
            onChanged: (_) => setState(() {}),
            suffix: IconButton(
              tooltip: _showPassword ? context.w('hidePassword') : context.w('showPassword'),
              icon: Icon(_showPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 19),
              onPressed: () => setState(() => _showPassword = !_showPassword),
            ),
            // `required minLength=8` + `setCustomValidity(passwordOk ? '' : rules)`.
            validator: (v) {
              if (v == null || v.isEmpty) return context.w('required');
              if (!passwordOk(v)) {
                return '${context.w('ruleLength')} · ${context.w('ruleLetter')} · ${context.w('ruleDigit')}';
              }
              return null;
            },
          ),
          PasswordRulesView(value: _password.text),
        ],
        const SizedBox(height: 16),
        _field(
          label: context.w('phone'),
          controller: _phone,
          icon: Icons.phone_outlined,
          hint: '01xxxxxxxxx',
          keyboard: TextInputType.phone,
          ltr: true,
          autofill: const [AutofillHints.telephoneNumber],
        ),
        const SizedBox(height: 16),
        _field(
          label: context.w('address'),
          controller: _address,
          icon: Icons.location_on_outlined,
          hint: context.w('addressHint'),
          autofill: const [AutofillHints.fullStreetAddress],
        ),
      ],
    );
  }

  Widget _step2() {
    final age = computeAge(_dob.text);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _label(context.w('entity'), required: true),
        _segmented<String>(_entityType, [
          ('Individual', context.w('individual'), Icons.person_outline),
          ('Company', context.w('company'), Icons.business_outlined),
        ], (v) => setState(() => _entityType = v)),
        if (_entityType == 'Company') ...[
          const SizedBox(height: 16),
          _field(
            label: context.w('companyName'),
            controller: _companyName,
            autofill: const [AutofillHints.organizationName],
          ),
        ],
        const SizedBox(height: 20),
        _label(context.w('dob'), required: true),
        TextFormField(
          controller: _dob,
          readOnly: true,
          textDirection: TextDirection.ltr,
          onTap: _pickDob,
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.cake_outlined, size: 19),
            suffixIcon: Icon(Icons.calendar_today_outlined, size: 18),
            hintText: 'YYYY-MM-DD',
          ),
          validator: _required,
        ),
        if (_dob.text.isNotEmpty && age != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              context.l('Age: $age years', 'العمر: $age سنة'),
              style: TextStyle(fontWeight: FontWeight.w600, color: context.palette.leafStrong, fontSize: 13),
            ),
          ),
        const SizedBox(height: 20),
        _label(context.w('gender'), required: true),
        _segmented<String>(_gender, [
          ('Male', context.w('male'), null),
          ('Female', context.w('female'), null),
        ], (v) => setState(() => _gender = v)),
      ],
    );
  }

  Widget _step3() {
    final theme = Theme.of(context);
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: p.leaf.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.spa_outlined, size: 19, color: p.leafStrong),
              const SizedBox(width: 8),
              Expanded(
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: '${context.w('farmsTitle')}\n', style: const TextStyle(fontWeight: FontWeight.w800)),
                  TextSpan(text: context.w('farmsHint')),
                ])),
              ),
            ],
          ),
        ),
        for (var fi = 0; fi < _farms.length; fi++) ...[
          const SizedBox(height: 16),
          _farmPanel(fi, theme),
        ],
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: () => setState(() => _farms.add(_FarmDraft())),
          icon: const Icon(Icons.add, size: 18),
          label: Text(context.w('addFarm')),
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
        ),
      ],
    );
  }

  Widget _farmPanel(int fi, ThemeData theme) {
    final farm = _farms[fi];
    final p = context.palette;
    final numFmt = [FilteringTextInputFormatter.allow(RegExp(r'[0-9.٠-٩]'))];
    final boxDeco = BoxDecoration(
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5)),
    );
    return Container(
      key: ObjectKey(farm),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  context.l('Farm ${fi + 1}', 'مزرعة ${fi + 1}'),
                  style: TextStyle(fontWeight: FontWeight.w800, color: p.accentStrong, fontSize: 16),
                ),
              ),
              if (_farms.length > 1)
                IconButton(
                  tooltip: context.w('removeFarm'),
                  icon: const Icon(Icons.delete_outline, color: Color(0xFFE11D48)),
                  onPressed: () => _remove(() => _farms.removeAt(fi)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _field(label: context.w('farmName'), controller: farm.name, required: false),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 130,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _label(context.w('area')),
                    TextField(
                      controller: farm.area,
                      textDirection: TextDirection.ltr,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: numFmt,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _label(context.w('crops')),
          for (var ci = 0; ci < farm.crops.length; ci++)
            Builder(builder: (_) {
              final crop = farm.crops[ci];
              return Container(
                key: ObjectKey(crop),
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: boxDeco,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: crop.name,
                            decoration: InputDecoration(hintText: context.w('cropName'), isDense: true),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 80,
                          child: TextField(
                            controller: crop.area,
                            textDirection: TextDirection.ltr,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            inputFormatters: numFmt,
                            decoration: InputDecoration(hintText: context.w('cropArea'), isDense: true),
                          ),
                        ),
                        if (farm.crops.length > 1)
                          IconButton(
                            tooltip: context.w('removeCrop'),
                            icon: const Icon(Icons.close, size: 17),
                            onPressed: () => _remove(() => farm.crops.removeAt(ci)),
                          ),
                      ],
                    ),
                    CheckboxListTile(
                      value: crop.isTree,
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(context.w('isTree'), style: const TextStyle(fontWeight: FontWeight.w600)),
                      onChanged: (v) => setState(() => crop.isTree = v ?? false),
                    ),
                    if (crop.isTree)
                      Container(
                        padding: const EdgeInsetsDirectional.only(start: 12),
                        decoration: BoxDecoration(
                          border: BorderDirectional(
                            start: BorderSide(color: p.accent.withValues(alpha: 0.3), width: 2),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (var ti = 0; ti < crop.trees.length; ti++)
                              Padding(
                                key: ObjectKey(crop.trees[ti]),
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: TextField(
                                        controller: crop.trees[ti].name,
                                        decoration: InputDecoration(hintText: context.w('treeName'), isDense: true),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    SizedBox(
                                      width: 96,
                                      child: TextField(
                                        controller: crop.trees[ti].code,
                                        decoration: InputDecoration(hintText: context.w('treeCode'), isDense: true),
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: context.w('removeTree'),
                                      icon: const Icon(Icons.close, size: 16),
                                      onPressed: () => _remove(() => crop.trees.removeAt(ti)),
                                    ),
                                  ],
                                ),
                              ),
                            TextButton.icon(
                              onPressed: () => setState(() => crop.trees.add(_TreeDraft())),
                              icon: const Icon(Icons.add, size: 15),
                              label: Text(context.w('addTree')),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              );
            }),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => setState(() => farm.crops.add(_CropDraft())),
              icon: const Icon(Icons.add, size: 15),
              label: Text(context.w('addCrop')),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: boxDeco,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _label(context.w('context')),
                FarmContextFields(
                  value: farm.context,
                  onChanged: (ctx) => setState(() => farm.context = ctx),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _label(context.w('location')),
          MapLocationPicker(
            latitude: farm.lat,
            longitude: farm.lng,
            label: context.w('location'),
            onChanged: (lat, lng) => setState(() {
              farm.lat = lat;
              farm.lng = lng;
            }),
          ),
        ],
      ),
    );
  }

  Widget _stepper() {
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    const icons = [Icons.person_outline, Icons.badge_outlined, Icons.spa_outlined];
    return Row(
      children: [
        for (var i = 0; i < 3; i++)
          Expanded(
            child: Column(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _step > i + 1
                        ? p.leaf
                        : _step == i + 1
                            ? p.accent
                            : scheme.surfaceContainerHighest,
                  ),
                  child: Icon(
                    _step > i + 1 ? Icons.check : icons[i],
                    size: 18,
                    color: _step >= i + 1 ? Colors.white : scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  context.w('step$i'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: _step == i + 1 ? FontWeight.w800 : FontWeight.w600,
                    color: _step == i + 1 ? scheme.onSurface : scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final p = context.palette;
    return Column(
      key: _topKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          widget.isGoogleMode ? context.w('titleGoogle') : context.w('title'),
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 6),
        Text(context.w('lead'), textAlign: TextAlign.center, style: theme.textTheme.bodyMedium),
        const SizedBox(height: 20),
        _stepper(),
        const SizedBox(height: 24),
        Form(
          key: _formKey,
          child: AutofillGroup(
            child: switch (_step) {
              1 => _step1(),
              2 => _step2(),
              _ => _step3(),
            },
          ),
        ),
        const SizedBox(height: 24),
        const Divider(height: 1),
        const SizedBox(height: 16),
        Row(
          children: [
            TextButton.icon(
              onPressed: _step > 1 ? _prevStep : widget.onCancel,
              icon: Icon(isRtl ? Icons.arrow_forward : Icons.arrow_back, size: 18),
              label: Text(_step > 1 ? context.w('back') : context.w('cancel')),
            ),
            const Spacer(),
            if (_step < 3)
              FilledButton(
                onPressed: _nextStep,
                style: FilledButton.styleFrom(minimumSize: const Size(150, 48)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(context.w('next')),
                    const SizedBox(width: 6),
                    Icon(isRtl ? Icons.arrow_back : Icons.arrow_forward, size: 19),
                  ],
                ),
              )
            else
              FilledButton(
                onPressed: widget.busy ? null : _submit,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(150, 48),
                  backgroundColor: p.leaf,
                  foregroundColor: Colors.white,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: widget.busy
                      ? [
                          const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          ),
                          const SizedBox(width: 8),
                          Text(context.w('finishing')),
                        ]
                      : [
                          const Icon(Icons.check, size: 19),
                          const SizedBox(width: 6),
                          Text(context.w('finish')),
                        ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

abstract class _Disposable {
  void dispose();
}

class _FarmDraft implements _Disposable {
  final name = TextEditingController();
  final area = TextEditingController();
  double? lat;
  double? lng;
  Map<String, String> context = {};
  final List<_CropDraft> crops = [_CropDraft()];

  @override
  void dispose() {
    name.dispose();
    area.dispose();
    for (final c in crops) {
      c.dispose();
    }
  }
}

class _CropDraft implements _Disposable {
  final name = TextEditingController();
  final area = TextEditingController();
  bool isTree = false;
  final List<_TreeDraft> trees = [];

  @override
  void dispose() {
    name.dispose();
    area.dispose();
    for (final t in trees) {
      t.dispose();
    }
  }
}

class _TreeDraft implements _Disposable {
  final name = TextEditingController();
  final code = TextEditingController();

  @override
  void dispose() {
    name.dispose();
    code.dispose();
  }
}
