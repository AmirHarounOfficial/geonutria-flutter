import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/config/app_themes.dart';
import '../../../core/error/app_exception.dart';
import '../../../core/localization/app_lang.dart';
import '../../../core/localization/web_t.dart';
import '../../../core/settings/settings_cubit.dart';
import '../../../core/validation/validation_rules.dart';
import '../../../core/widgets/app_logo.dart';
import '../../../core/widgets/theme_picker.dart';
import '../../../core/widgets/validated_field.dart';
import '../bloc/auth_cubit.dart';
import '../data/auth_models.dart';
import '../data/auth_repository.dart';
import '../data/google_auth_service.dart';
import 'auth_content.dart';
import 'farm_scene.dart';
import 'onboarding_wizard.dart';
import 'otp_boxes.dart';

/// The highlighted service changes on its own…
const _rotateMs = 4200;

/// …and waits this long after the visitor picks one.
const _holdMs = 14000;

enum _Mode { login, forgot, reset }

enum _View { wizard, otp, login, forgot, reset }

/// Web `views/LoginView.js` together with the auth handlers of `App.js`
/// (`handleLogin`, `loginWithGoogle`, `handleRegisterSubmit`,
/// `handleVerifyOTP`). Sign-in, OTP confirmation, forgotten password and the
/// 3-step sign-up wizard all live on this one full-screen route.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _scroll = ScrollController();
  final _loginForm = GlobalKey<FormState>();
  final _forgotForm = GlobalKey<FormState>();
  final _resetForm = GlobalKey<FormState>();

  final _username = TextEditingController();
  final _password = TextEditingController();
  final _resetEmail = TextEditingController();
  final _resetPass = TextEditingController();
  String _resetCode = '';
  String _otpCode = '';

  bool _loggingIn = false;
  bool _busy = false;

  // App.js state.
  bool _isRegister = false;
  bool _isVerifyOtp = false;
  GoogleOnboarding? _googleDetails;
  Map<String, dynamic>? _regData;
  _Mode _mode = _Mode.login;

  // Rotating feature spotlight.
  int _activeIdx = 0;
  DateTime _holdUntil = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _rotate;

  // Resend cooldown.
  int _cooldown = 0;
  Timer? _cooldownTimer;

  _View? _lastView;

  _View get _view {
    if (_googleDetails != null || _isRegister) return _View.wizard;
    if (_isVerifyOtp) return _View.otp;
    return switch (_mode) {
      _Mode.login => _View.login,
      _Mode.forgot => _View.forgot,
      _Mode.reset => _View.reset,
    };
  }

  String get _lang => mounted ? (context.isArabic ? 'ar' : 'en') : AppLang.current;

  @override
  void initState() {
    super.initState();
    _rotate = Timer.periodic(const Duration(milliseconds: _rotateMs), (_) {
      if (!mounted || DateTime.now().isBefore(_holdUntil)) return;
      if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return;
      setState(() => _activeIdx = (_activeIdx + 1) % authFeatures.length);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkSessionExpired());
  }

  @override
  void dispose() {
    _rotate?.cancel();
    _cooldownTimer?.cancel();
    for (final c in [_username, _password, _resetEmail, _resetPass]) {
      c.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  // ── Feedback ──────────────────────────────────────────────────────────────

  void _say(String message, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(message),
        backgroundColor: error ? const Color(0xFFE11D48) : const Color(0xFF059669),
        behavior: SnackBarBehavior.floating,
      ));
  }

  String _authErr(AppException e) =>
      authErrorText(e.message, e.statusCode, isNetwork: e is NetworkException, lang: _lang);

  /// App.js `session-expired` toast.
  void _checkSessionExpired() {
    if (!mounted) return;
    final auth = context.read<AuthCubit>();
    if (!auth.state.sessionExpired) return;
    _say(context.l('Your session ended. Please sign in again.', 'انتهت الجلسة، سجّل الدخول مرة أخرى.'),
        error: true);
    auth.clearSessionExpiredNotice();
  }

  void _pick(String id) {
    setState(() {
      _holdUntil = DateTime.now().add(const Duration(milliseconds: _holdMs));
      _activeIdx = authFeatures.indexWhere((f) => f.id == id);
    });
  }

  // ── Cooldown ──────────────────────────────────────────────────────────────

  void _startCooldown(int seconds) {
    _cooldownTimer?.cancel();
    setState(() => _cooldown = seconds);
    if (seconds <= 0) return;
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _cooldown -= 1);
      if (_cooldown <= 0) t.cancel();
    });
  }

  /// `useEffect(() => setCooldown(regData.first_name ? 60 : 0), [isVerifyOTP])`.
  void _enterOtp() {
    _isVerifyOtp = true;
    _startCooldown(_regData?['first_name'] != null ? 60 : 0);
  }

  // ── Handlers (App.js) ─────────────────────────────────────────────────────

  Future<void> _handleLogin() async {
    if (_loggingIn || !(_loginForm.currentState?.validate() ?? false)) return;
    final repo = context.read<AuthRepository>();
    final auth = context.read<AuthCubit>();
    setState(() => _loggingIn = true);
    try {
      final r = await repo.login(_username.text, _password.text);
      TextInput.finishAutofillContext();
      _password.clear();
      auth.onAuthenticated(r);
    } on AppException catch (e) {
      if (!mounted) return;
      if (e.message.contains('Account not verified')) {
        setState(() {
          _regData = {'email': _username.text};
          _enterOtp();
        });
      } else if (e.statusCode == 429 || e is NetworkException || e.message.contains('Google')) {
        _say(_authErr(e), error: true);
      } else {
        _say(context.l('Incorrect email or password', 'البريد الإلكتروني أو كلمة المرور غير صحيحة'),
            error: true);
      }
    } catch (_) {
      if (mounted) {
        _say(context.l('Incorrect email or password', 'البريد الإلكتروني أو كلمة المرور غير صحيحة'),
            error: true);
      }
    } finally {
      if (mounted) setState(() => _loggingIn = false);
    }
  }

  Future<void> _loginWithGoogle() async {
    if (_loggingIn) return;
    final google = context.read<GoogleAuthService>();
    final repo = context.read<AuthRepository>();
    final auth = context.read<AuthCubit>();
    String? token;
    try {
      token = await google.signInAccessToken();
    } catch (_) {
      // OAuth `onError`.
      if (!mounted) return;
      _say(context.l('Google sign-in was not completed.', 'لم يكتمل الدخول بحساب Google.'), error: true);
      return;
    }
    if (token == null || !mounted) return; // closed by the user
    setState(() => _loggingIn = true);
    try {
      final outcome = await repo.googleLogin(token);
      if (!mounted) return;
      if (outcome.requiresOnboarding) {
        setState(() => _googleDetails = outcome.onboarding);
      } else {
        auth.onAuthenticated(outcome.login!);
      }
    } on AppException catch (e) {
      if (!mounted) return;
      _say(
        e.statusCode == 429 || e is NetworkException
            ? _authErr(e)
            : context.l('Google sign-in failed. Please try again.', 'تعذّر الدخول بحساب Google. حاول مرة أخرى.'),
        error: true,
      );
    } catch (_) {
      if (mounted) {
        _say(context.l('Google sign-in failed. Please try again.', 'تعذّر الدخول بحساب Google. حاول مرة أخرى.'),
            error: true);
      }
    } finally {
      if (mounted) setState(() => _loggingIn = false);
    }
  }

  RegistrationData _toData(Map<String, dynamic> p) => RegistrationData(
        firstName: p['first_name'] as String,
        lastName: p['last_name'] as String,
        email: p['email'] as String,
        password: p['password'] as String,
        phoneNumber: p['phone_number'] as String,
        address: p['address'] as String,
        dateOfBirth: p['date_of_birth'] as String,
        gender: p['gender'] as String,
        entityType: p['entity_type'] as String,
        companyName: p['company_name'] as String?,
        farms: (p['farms'] as List<Map<String, dynamic>>?),
        preferredLang: _lang,
      );

  Future<void> _handleRegisterSubmit(Map<String, dynamic> payload) async {
    final repo = context.read<AuthRepository>();
    final auth = context.read<AuthCubit>();
    final ar = context.isArabic;
    setState(() => _loggingIn = true);
    try {
      final google = _googleDetails;
      if (google != null) {
        final r = await repo.googleRegister(googleToken: google.googleToken, data: _toData(payload));
        if (mounted) setState(() => _googleDetails = null);
        auth.onAuthenticated(r);
      } else {
        final message = await repo.register(_toData(payload));
        // The account exists either way; only the wording differs when the e-mail could not be sent.
        final mailFailed = RegExp('could not be sent', caseSensitive: false).hasMatch(message);
        if (ar) {
          _say(mailFailed
              ? 'تم إنشاء الحساب، لكن تعذّر إرسال رمز التأكيد. اضغط «إعادة الإرسال».'
              : 'تم إنشاء الحساب. أرسلنا رمز التأكيد إلى بريدك.', error: mailFailed);
        } else {
          _say(mailFailed
              ? 'Account created, but the confirmation e-mail could not be sent. Use "Send again".'
              : 'Account created. We sent a confirmation code to your e-mail.', error: mailFailed);
        }
        if (!mounted) return;
        setState(() {
          _regData = payload;
          _otpCode = '';
          _enterOtp();
          _isRegister = false;
        });
      }
    } on AppException catch (e) {
      _say(_authErr(e), error: true);
    } finally {
      if (mounted) setState(() => _loggingIn = false);
    }
  }

  Future<void> _handleVerifyOtp() async {
    if (_loggingIn) return;
    final repo = context.read<AuthRepository>();
    setState(() => _loggingIn = true);
    try {
      await repo.verifyOtp('${_regData?['email'] ?? ''}', _otpCode);
      if (!mounted) return;
      _say(context.l('Your account is active. You can sign in now.', 'تم تفعيل حسابك. سجّل دخولك الآن.'));
      setState(() {
        final email = _regData?['email'];
        if (email is String && email.isNotEmpty) _username.text = email;
        _otpCode = '';
        _isVerifyOtp = false;
        _isRegister = false;
      });
    } on AppException catch (e) {
      _say(_authErr(e), error: true);
    } finally {
      if (mounted) setState(() => _loggingIn = false);
    }
  }

  Future<void> _resend() async {
    final repo = context.read<AuthRepository>();
    _startCooldown(60);
    final regEmail = _regData?['email'];
    try {
      await repo.resendOtp(regEmail is String && regEmail.isNotEmpty ? regEmail : _username.text);
      if (mounted) _say(context.at('resent'));
    } on AppException catch (e) {
      _say(_authErr(e), error: true);
    }
  }

  void _cancelOtp() => setState(() {
        _isVerifyOtp = false;
        _otpCode = '';
        _cooldownTimer?.cancel();
        _cooldown = 0;
      });

  Future<void> _submitForgot() async {
    if (_busy || !(_forgotForm.currentState?.validate() ?? false)) return;
    final repo = context.read<AuthRepository>();
    setState(() => _busy = true);
    try {
      await repo.forgotPassword(_resetEmail.text.trim());
      if (!mounted) return;
      _say(context.at('resetSent'));
      setState(() {
        _resetCode = '';
        _resetPass.clear();
        _mode = _Mode.reset;
      });
    } on AppException catch (e) {
      _say(_authErr(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submitReset() async {
    if (_busy || !(_resetForm.currentState?.validate() ?? false)) return;
    if (_resetCode.length < 6) return;
    final repo = context.read<AuthRepository>();
    setState(() => _busy = true);
    try {
      await repo.resetPassword(email: _resetEmail.text.trim(), code: _resetCode, newPassword: _resetPass.text);
      if (!mounted) return;
      _say(context.at('resetDone'));
      setState(() {
        _username.text = _resetEmail.text.trim();
        _password.clear();
        _mode = _Mode.login;
      });
    } on AppException catch (e) {
      _say(_authErr(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _cancelWizard() => setState(() {
        if (_googleDetails != null) {
          _googleDetails = null;
        } else {
          _isRegister = false;
        }
      });

  void _backFromView(_View v) {
    switch (v) {
      case _View.wizard:
        _cancelWizard();
      case _View.otp:
        _cancelOtp();
      case _View.forgot:
      case _View.reset:
        setState(() => _mode = _Mode.login);
      case _View.login:
        break;
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final view = _view;
    if (_lastView != null && _lastView != view) {
      // A phone gives every step other than plain sign-in the whole screen.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.jumpTo(0);
      });
    }
    _lastView = view;

    return BlocListener<AuthCubit, AuthState>(
      listenWhen: (a, b) => !a.sessionExpired && b.sessionExpired,
      listener: (_, _) => _checkSessionExpired(),
      child: PopScope(
        canPop: view == _View.login,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _backFromView(view);
        },
        child: Scaffold(
          body: SafeArea(
            child: LayoutBuilder(builder: (ctx, c) {
              final wide = c.maxWidth >= 1024;
              return wide ? _wideLayout(view) : _phoneLayout(view, c.maxWidth);
            }),
          ),
        ),
      ),
    );
  }

  Widget _topBar() {
    final settings = context.watch<SettingsCubit>().state;
    final dark = settings.isDark;
    return Row(
      children: [
        const AppLogo(size: 40),
        const SizedBox(width: 8),
        const Text('GeoNutria', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
        const Spacer(),
        OutlinedButton.icon(
          onPressed: () => context.read<SettingsCubit>().toggleLocale(),
          icon: const Icon(Icons.translate, size: 16),
          label: Text(context.at('langName')),
          style: OutlinedButton.styleFrom(
            visualDensity: VisualDensity.compact,
            shape: const StadiumBorder(),
          ),
        ),
        const SizedBox(width: 6),
        IconButton.outlined(
          tooltip: dark ? context.at('toLight') : context.at('toDark'),
          onPressed: () => context.read<SettingsCubit>().setMode(!dark),
          icon: Icon(dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined, size: 18),
          visualDensity: VisualDensity.compact,
        ),
        IconButton.outlined(
          tooltip: context.l('Theme', 'المظهر'),
          onPressed: () => showThemePicker(context),
          icon: const Icon(Icons.palette_outlined, size: 18),
          visualDensity: VisualDensity.compact,
        ),
      ],
    );
  }

  Widget _headline({bool center = true}) {
    final theme = Theme.of(context);
    final p = context.palette;
    return Column(
      crossAxisAlignment: center ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(children: [
            TextSpan(text: '${context.at('headline0')} '),
            TextSpan(text: context.at('headline1'), style: TextStyle(color: p.accent)),
          ]),
          textAlign: center ? TextAlign.center : TextAlign.start,
          style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w900, height: 1.2),
        ),
        const SizedBox(height: 6),
        Text(
          context.at('sub'),
          textAlign: center ? TextAlign.center : TextAlign.start,
          style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant, height: 1.5),
        ),
      ],
    );
  }

  Widget _scene() {
    final active = authFeatures[_activeIdx];
    return Semantics(
      label: context.at('sceneAlt'),
      child: FarmScene(feature: active),
    );
  }

  Widget _caption() {
    final f = authFeatures[_activeIdx];
    return Column(
      children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 400),
          child: Row(
            key: ValueKey(f.id),
            children: [
              FeatureToken(feature: f),
              const SizedBox(width: 12),
              Expanded(child: _TileText(feature: f)),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < authFeatures.length; i++)
              Semantics(
                button: true,
                label: authFeatures[i].title(context),
                child: GestureDetector(
                  onTap: () => _pick(authFeatures[i].id),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 8),
                    width: i == _activeIdx ? 22 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(4),
                      color: i == _activeIdx
                          ? context.palette.accent
                          : Theme.of(context).colorScheme.outlineVariant,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _tiles(int columns, {bool showActive = true}) {
    return LayoutBuilder(builder: (ctx, c) {
      final w = (c.maxWidth - 10 * (columns - 1)) / columns;
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (var i = 0; i < authFeatures.length; i++)
            SizedBox(
              width: w,
              child: _FeatureTile(
                feature: authFeatures[i],
                active: showActive && i == _activeIdx,
                onPick: () => _pick(authFeatures[i].id),
              ),
            ),
        ],
      );
    });
  }

  Widget _footer() => Padding(
        padding: const EdgeInsets.only(top: 28),
        child: Text(
          '© ${DateTime.now().year} ${context.at('rights')}',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      );

  Widget _phoneLayout(_View view, double width) {
    final login = view == _View.login;
    return SingleChildScrollView(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 576),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _topBar(),
              if (login) ...[
                const SizedBox(height: 14),
                _headline(),
                const SizedBox(height: 18),
                SizedBox(height: width < 640 ? 210 : 288, child: _scene()),
                const SizedBox(height: 6),
                _caption(),
              ],
              const SizedBox(height: 16),
              Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: view == _View.wizard ? 576 : 432),
                  child: _card(view),
                ),
              ),
              if (login) ...[
                const SizedBox(height: 36),
                Text(
                  context.at('services'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 16),
                _tiles(width >= 420 ? 2 : 1, showActive: false),
              ],
              _footer(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _wideLayout(_View view) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 54,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(40, 20, 40, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Align(alignment: AlignmentDirectional.centerStart, child: AppLogo(size: 56)),
                const SizedBox(height: 16),
                _headline(center: false),
                const SizedBox(height: 16),
                Expanded(child: _scene()),
                const SizedBox(height: 12),
                _tiles(4),
              ],
            ),
          ),
        ),
        Expanded(
          flex: 46,
          child: SingleChildScrollView(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _topBar(),
                const SizedBox(height: 48),
                Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: view == _View.wizard ? 576 : 432),
                    child: _card(view),
                  ),
                ),
                _footer(),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _card(_View view) {
    final theme = Theme.of(context);
    final Widget body = switch (view) {
      _View.wizard => OnboardingWizard(
          key: ValueKey('wizard-${_googleDetails != null}'),
          isGoogleMode: _googleDetails != null,
          initialFirstName: _googleDetails?.givenName ?? '',
          initialLastName: _googleDetails?.familyName ?? '',
          initialEmail: _googleDetails?.email ?? '',
          busy: _loggingIn,
          onSubmit: _handleRegisterSubmit,
          onCancel: _cancelWizard,
        ),
      _View.login => _loginCard(),
      _View.otp => _otpCard(),
      _View.forgot => _forgotCard(),
      _View.reset => _resetCard(),
    };
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      child: Container(
        key: ValueKey(view),
        padding: const EdgeInsets.fromLTRB(22, 26, 22, 22),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 30,
              offset: const Offset(0, 14),
            ),
          ],
        ),
        child: body,
      ),
    );
  }

  Widget _heading(String title, String? sub, {IconData? icon}) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Column(
        children: [
          if (icon != null) ...[
            FeatureToken(color: authHueLeaf, icon: icon, size: 52),
            const SizedBox(height: 12),
          ],
          Text(title,
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
          if (sub != null) ...[
            const SizedBox(height: 6),
            Text(sub,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ],
        ],
      ),
    );
  }

  Widget _fieldLabel(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
      );

  String? _requiredV(String? v) => (v == null || v.trim().isEmpty) ? context.at('required') : null;

  Widget _emailField(TextEditingController c, {bool emailType = false, ValueChanged<String>? onSubmitted}) {
    return TextFormField(
      controller: c,
      keyboardType: TextInputType.emailAddress,
      textDirection: TextDirection.ltr,
      autocorrect: false,
      enableSuggestions: false,
      textInputAction: TextInputAction.next,
      autofillHints: emailType ? const [AutofillHints.email] : const [AutofillHints.username],
      onFieldSubmitted: onSubmitted,
      decoration: const InputDecoration(prefixIcon: Icon(Icons.mail_outline, size: 19)),
      validator: (v) {
        final r = _requiredV(v);
        if (r != null || !emailType) return r;
        return isEmail(v!) ? null : context.l('Enter a valid e-mail address.', 'اكتب بريداً إلكترونياً صحيحاً.');
      },
    );
  }

  Widget _submit({required bool busy, required String busyText, required String text, required IconData icon, required VoidCallback onPressed, Color? color}) {
    return FilledButton(
      onPressed: busy ? null : onPressed,
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        backgroundColor: color,
        foregroundColor: color == null ? null : Colors.white,
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: busy
            ? [
                const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                const SizedBox(width: 10),
                Text(busyText),
              ]
            : [Text(text), const SizedBox(width: 8), Icon(icon, size: 20)],
      ),
    );
  }

  IconData get _forwardIcon =>
      Directionality.of(context) == TextDirection.rtl ? Icons.arrow_back : Icons.arrow_forward;
  IconData get _backIcon =>
      Directionality.of(context) == TextDirection.rtl ? Icons.arrow_forward : Icons.arrow_back;

  Widget _backToLogin(VoidCallback onPressed) => Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Center(
          child: TextButton.icon(
            onPressed: onPressed,
            icon: Icon(_backIcon, size: 18),
            label: Text(context.at('backToLogin')),
          ),
        ),
      );

  Widget _loginCard() {
    final theme = Theme.of(context);
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(context.at('welcome'), context.at('welcomeSub')),
        Form(
          key: _loginForm,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _fieldLabel(context.at('email')),
                _emailField(_username),
                const SizedBox(height: 16),
                _fieldLabel(context.at('password')),
                _PasswordField(
                  controller: _password,
                  autofill: AutofillHints.password,
                  onSubmitted: (_) => _handleLogin(),
                  validator: _requiredV,
                ),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton(
                    onPressed: () => setState(() {
                      _resetEmail.text = _username.text.contains('@') ? _username.text : '';
                      _mode = _Mode.forgot;
                    }),
                    child: Text(context.at('forgot')),
                  ),
                ),
                _submit(
                  busy: _loggingIn,
                  busyText: context.at('signingIn'),
                  text: context.at('signIn'),
                  icon: _forwardIcon,
                  onPressed: _handleLogin,
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 18),
          child: Row(
            children: [
              const Expanded(child: Divider()),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(context.at('or'), style: theme.textTheme.bodySmall),
              ),
              const Expanded(child: Divider()),
            ],
          ),
        ),
        OutlinedButton(
          onPressed: _loggingIn ? null : _loginWithGoogle,
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const _GoogleMark(),
              const SizedBox(width: 10),
              Text(context.at('google'), style: const TextStyle(fontWeight: FontWeight.w700)),
            ],
          ),
        ),
        const SizedBox(height: 22),
        const Divider(height: 1),
        const SizedBox(height: 18),
        Text(
          context.at('newHere'),
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: () => setState(() => _isRegister = true),
          icon: const Icon(Icons.person_add_alt_1_outlined, size: 20),
          label: Text(context.at('createAccount')),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(50),
            backgroundColor: p.leaf,
            foregroundColor: Colors.white,
            textStyle: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(Icons.card_giftcard, size: 15, color: p.accent),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                context.at('freeNote'),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _otpCard() {
    final theme = Theme.of(context);
    final regEmail = _regData?['email'];
    final email = regEmail is String && regEmail.isNotEmpty ? regEmail : _username.text;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(context.at('otpTitle'), context.at('otpSub'), icon: Icons.mark_email_read_outlined),
        Transform.translate(
          offset: const Offset(0, -10),
          child: Text(
            email,
            textAlign: TextAlign.center,
            textDirection: TextDirection.ltr,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
        ),
        const SizedBox(height: 10),
        OtpBoxes(
          value: _otpCode,
          label: context.at('otpLabel'),
          autoFocus: true,
          onChanged: (v) => setState(() => _otpCode = v),
        ),
        const SizedBox(height: 20),
        _submit(
          busy: _loggingIn,
          busyText: context.at('verifying'),
          text: context.at('verify'),
          icon: Icons.check,
          onPressed: _handleVerifyOtp,
        ),
        const SizedBox(height: 18),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('${context.at('noCode')} ',
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            TextButton(
              onPressed: _cooldown > 0 ? null : _resend,
              child: Text(_cooldown > 0 ? context.atResendIn(_cooldown) : context.at('resend')),
            ),
          ],
        ),
        Text(context.at('checkSpam'), textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
        _backToLogin(_cancelOtp),
      ],
    );
  }

  Widget _forgotCard() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(context.at('forgotTitle'), context.at('forgotSub'), icon: Icons.key_outlined),
        Form(
          key: _forgotForm,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _fieldLabel(context.at('email')),
              _emailField(_resetEmail, emailType: true, onSubmitted: (_) => _submitForgot()),
              const SizedBox(height: 18),
              _submit(
                busy: _busy,
                busyText: context.at('sending'),
                text: context.at('sendCode'),
                icon: _forwardIcon,
                onPressed: _submitForgot,
              ),
            ],
          ),
        ),
        _backToLogin(() => setState(() => _mode = _Mode.login)),
      ],
    );
  }

  Widget _resetCard() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(context.at('resetTitle'), context.at('resetSub'), icon: Icons.key_outlined),
        Transform.translate(
          offset: const Offset(0, -10),
          child: Text(
            _resetEmail.text,
            textAlign: TextAlign.center,
            textDirection: TextDirection.ltr,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
        ),
        const SizedBox(height: 10),
        Form(
          key: _resetForm,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              OtpBoxes(
                value: _resetCode,
                label: context.at('otpLabel'),
                autoFocus: true,
                onChanged: (v) => setState(() => _resetCode = v),
              ),
              const SizedBox(height: 20),
              _fieldLabel(context.at('newPassword')),
              _PasswordField(
                controller: _resetPass,
                autofill: AutofillHints.newPassword,
                onChanged: (_) => setState(() {}),
                // `required minLength={8}`.
                validator: (v) {
                  if (v == null || v.isEmpty) return context.at('required');
                  if (v.length < 8) return context.l('8 characters or more', '8 أحرف أو أكثر');
                  return null;
                },
              ),
              PasswordRulesView(value: _resetPass.text),
              const SizedBox(height: 20),
              _submit(
                busy: _busy,
                busyText: context.at('saving'),
                text: context.at('savePassword'),
                icon: Icons.check,
                onPressed: _submitReset,
              ),
            ],
          ),
        ),
        _backToLogin(() => setState(() => _mode = _Mode.login)),
      ],
    );
  }
}

/// Password input with a show/hide toggle (web `PasswordField`).
class _PasswordField extends StatefulWidget {
  const _PasswordField({
    required this.controller,
    required this.autofill,
    this.validator,
    this.onSubmitted,
    this.onChanged,
  });

  final TextEditingController controller;
  final String autofill;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<String>? onChanged;

  @override
  State<_PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<_PasswordField> {
  bool _shown = false;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: widget.controller,
      obscureText: !_shown,
      textDirection: TextDirection.ltr,
      autocorrect: false,
      enableSuggestions: false,
      autofillHints: [widget.autofill],
      textInputAction: TextInputAction.done,
      onFieldSubmitted: widget.onSubmitted,
      onChanged: widget.onChanged,
      validator: widget.validator,
      decoration: InputDecoration(
        prefixIcon: const Icon(Icons.lock_outline, size: 19),
        suffixIcon: IconButton(
          tooltip: _shown ? context.at('hidePassword') : context.at('showPassword'),
          icon: Icon(_shown ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 19),
          onPressed: () => setState(() => _shown = !_shown),
        ),
      ),
    );
  }
}

class _TileText extends StatelessWidget {
  const _TileText({required this.feature});
  final AuthFeature feature;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(feature.title(context), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
        const SizedBox(height: 2),
        Text(
          feature.desc(context),
          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant, height: 1.4),
        ),
      ],
    );
  }
}

/// Web `FeatureTile`.
class _FeatureTile extends StatelessWidget {
  const _FeatureTile({required this.feature, required this.active, required this.onPick});
  final AuthFeature feature;
  final bool active;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface.withValues(alpha: 0.85),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: active ? feature.hue.withValues(alpha: 0.45) : theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
          width: active ? 2 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onPick,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FeatureToken(feature: feature, size: 40),
              const SizedBox(width: 10),
              Expanded(child: _TileText(feature: feature)),
            ],
          ),
        ),
      ),
    );
  }
}

/// The small multi-colour "G" of the Google button.
class _GoogleMark extends StatelessWidget {
  const _GoogleMark();

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      shaderCallback: (r) => const SweepGradient(
        colors: [Color(0xFFEA4335), Color(0xFFFBBC05), Color(0xFF34A853), Color(0xFF4285F4), Color(0xFFEA4335)],
      ).createShader(r),
      child: const Text('G', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Colors.white)),
    );
  }
}
