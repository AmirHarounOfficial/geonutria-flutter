import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/config/app_themes.dart';
import '../../../core/context/farm_context.dart';
import '../../../core/localization/web_t.dart';
import '../../../core/network/api_client.dart';
import '../../../core/settings/settings_cubit.dart';
import '../../../core/storage/secure_session.dart';
import '../../../core/validation/validation_rules.dart';
import '../../../core/widgets/image_pick_sheet.dart';
import '../../auth/bloc/auth_cubit.dart';
import '../bloc/profile_cubit.dart';
import '../data/profile_models.dart';
import '../data/profile_repository.dart';
import 'assets_view.dart';
import 'profile_strings.dart';
import 'profile_widgets.dart';

T? _maybeRead<T>(BuildContext context) {
  try {
    return context.read<T>();
  } catch (_) {
    return null;
  }
}

/// Port of the web `views/ProfileView.js` (profile + farms & assets).
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (ctx) => ProfileCubit(
        ProfileRepository(ctx.read<ApiClient>()),
        ctx.read<AuthCubit>(),
        session: _maybeRead<SecureSession>(ctx),
        farmContext: _maybeRead<FarmContextCubit>(ctx),
      )..load(),
      child: const _ProfileView(),
    );
  }
}

class _ProfileView extends StatefulWidget {
  const _ProfileView();

  @override
  State<_ProfileView> createState() => _ProfileViewState();
}

class _ProfileViewState extends State<_ProfileView> {
  String _subTab = 'profile';

  @override
  Widget build(BuildContext context) {
    final pt = context.pt;
    final loading = context.select((ProfileCubit c) => c.state.loading);
    if (loading) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 8),
            Text(pt.loading, style: const TextStyle(fontSize: 13, color: Colors.grey)),
          ],
        ),
      );
    }
    return Column(
      children: [
        _SubTabs(
          selected: _subTab,
          onSelect: (t) => setState(() => _subTab = t),
        ),
        Expanded(
          child: IndexedStack(
            index: _subTab == 'profile' ? 0 : 1,
            children: const [_ProfileTab(), AssetsView()],
          ),
        ),
      ],
    );
  }
}

class _SubTabs extends StatelessWidget {
  const _SubTabs({required this.selected, required this.onSelect});
  final String selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final pt = context.pt;
    final scheme = Theme.of(context).colorScheme;
    Widget tab(String id, String label) {
      final active = selected == id;
      return Semantics(
        selected: active,
        button: true,
        child: InkWell(
          onTap: () => onSelect(id),
          child: Container(
            padding: const EdgeInsets.fromLTRB(4, 12, 4, 10),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: active ? context.palette.accent : Colors.transparent,
                  width: 2,
                ),
              ),
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: active ? context.palette.accent : scheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5))),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(child: tab('profile', pt.tabProfile)),
          const SizedBox(width: 32),
          Flexible(child: tab('assets', pt.tabAssets)),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Profile tab
// ═══════════════════════════════════════════════════════════════════════════

class _ProfileTab extends StatelessWidget {
  const _ProfileTab();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 1024;
        const personal = _PersonalInfoCard();
        final side = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _AppearanceCard(),
            const _PasswordCard(),
            const SizedBox(height: 24),
            const _TeamCard(),
          ],
        );
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
          children: [
            const _Header(),
            const SizedBox(height: 24),
            if (wide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Expanded(child: personal),
                  const SizedBox(width: 24),
                  Expanded(child: side),
                ],
              )
            else ...[
              personal,
              const SizedBox(height: 24),
              side,
            ],
          ],
        );
      },
    );
  }
}

class _Header extends StatefulWidget {
  const _Header();

  @override
  State<_Header> createState() => _HeaderState();
}

class _HeaderState extends State<_Header> {
  bool _busy = false;
  ProfileNotice? _notice;

  Future<void> _upload() async {
    final pt = context.pt;
    final cubit = context.read<ProfileCubit>();
    final file = await pickImage(context);
    if (file == null || !mounted) return;
    setState(() {
      _busy = true;
      _notice = null;
    });
    try {
      final image = UploadImage.of(await file.readAsBytes(), file.name);
      if (image == null) throw Exception();
      await cubit.uploadPhoto(image);
      if (mounted) setState(() => _notice = ProfileNotice.ok(pt.photoSaved));
    } catch (e) {
      if (mounted) setState(() => _notice = ProfileNotice.err(errorMessage(e, pt.error)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove() async {
    final pt = context.pt;
    setState(() => _busy = true);
    try {
      await context.read<ProfileCubit>().removePhoto();
    } catch (e) {
      if (mounted) setState(() => _notice = ProfileNotice.err(errorMessage(e, pt.error)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pt = context.pt;
    final profile = context.select((ProfileCubit c) => c.state.profile);
    final scheme = Theme.of(context).colorScheme;
    final accent = context.palette.accent;
    final muted = scheme.onSurface.withValues(alpha: 0.6);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: _busy ? null : _upload,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: scheme.surface, width: 4),
                  boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 8)],
                ),
                child: ProfileAvatar(
                  url: profile?.hasPicture == true ? fullImageUrl(profile!.picture) : null,
                  initials: initialsOf(profile?.name),
                  onError: () => context.read<ProfileCubit>().clearPicture(),
                ),
              ),
              if (_busy)
                const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                profile?.name ?? '',
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      (profile?.subscriptionPlan.isNotEmpty ?? false)
                          ? profile!.subscriptionPlan
                          : pt.freePlan,
                      style: TextStyle(color: accent, fontWeight: FontWeight.w500, fontSize: 13),
                    ),
                  ),
                  Text('•', style: TextStyle(color: muted)),
                  Text(
                    profile?.email ?? '',
                    textDirection: TextDirection.ltr,
                    style: TextStyle(color: muted, fontSize: 13),
                  ),
                  if (profile?.isGoogle == true)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: scheme.onSurface.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text('Google', style: TextStyle(fontSize: 11)),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  TextButton.icon(
                    onPressed: _busy ? null : _upload,
                    style: TextButton.styleFrom(
                      foregroundColor: accent,
                      backgroundColor: accent.withValues(alpha: 0.1),
                      minimumSize: const Size(0, 40),
                    ),
                    icon: const Icon(Icons.photo_camera_outlined, size: 16),
                    label: Text(pt.changePhoto, style: const TextStyle(fontWeight: FontWeight.w600)),
                  ),
                  if (profile?.hasPicture == true)
                    TextButton(
                      onPressed: _busy ? null : _remove,
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFFF43F5E),
                        backgroundColor: const Color(0xFFF43F5E).withValues(alpha: 0.1),
                        minimumSize: const Size(0, 40),
                      ),
                      child: Text(pt.removePhoto, style: const TextStyle(fontWeight: FontWeight.w600)),
                    ),
                ],
              ),
              if (_notice != null) ...[
                const SizedBox(height: 8),
                NoticeBox(_notice),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

// ── Personal information ───────────────────────────────────────────────────

class _PersonalInfoCard extends StatefulWidget {
  const _PersonalInfoCard();

  @override
  State<_PersonalInfoCard> createState() => _PersonalInfoCardState();
}

class _PersonalInfoCardState extends State<_PersonalInfoCard> {
  final _formKey = GlobalKey<FormState>();
  final _given = TextEditingController();
  final _family = TextEditingController();
  final _mobile = TextEditingController();
  final _address = TextEditingController();
  final _company = TextEditingController();
  String _dob = '';
  String _sex = 'Other';
  String _userType = 'Individual';
  String _mobileError = '';
  bool _saving = false;
  ProfileNotice? _notice;

  @override
  void initState() {
    super.initState();
    final p = context.read<ProfileCubit>().state.profile;
    if (p != null) _hydrate(p);
  }

  /// `fetchProfileData` → `setFormData`.
  void _hydrate(UserProfile p) {
    final nameParts = p.name.split(' ');
    _given.text = p.givenName.isNotEmpty ? p.givenName : nameParts.first;
    _family.text = p.familyName.isNotEmpty ? p.familyName : nameParts.skip(1).join(' ');
    _mobile.text = p.mobile.isNotEmpty && p.mobile != '0000' ? p.mobile : '';
    _dob = p.dateOfBirth;
    _sex = const {'Male', 'Female', 'Other'}.contains(p.sex) ? p.sex : 'Other';
    _address.text = p.address;
    _company.text = p.companyName;
    _userType = const {'Individual', 'Company'}.contains(p.userType) ? p.userType : 'Individual';
  }

  @override
  void dispose() {
    _given.dispose();
    _family.dispose();
    _mobile.dispose();
    _address.dispose();
    _company.dispose();
    super.dispose();
  }

  void _onMobileChanged(String value) {
    final sanitized = sanitizeMobile(value);
    if (sanitized != value) {
      _mobile.value = TextEditingValue(
        text: sanitized,
        selection: TextSelection.collapsed(offset: sanitized.length),
      );
    }
    final result = validateMobile(sanitized, lang: context.isArabic ? 'ar' : 'en');
    setState(() => _mobileError = result.isError ? result.message : '');
  }

  Future<void> _pickDob() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final current = DateTime.tryParse(_dob);
    final picked = await showDatePicker(
      context: context,
      initialDate: current != null && !current.isAfter(today) ? current : today,
      firstDate: DateTime(1900),
      lastDate: today,
    );
    if (picked == null) return;
    String two(int v) => v.toString().padLeft(2, '0');
    setState(() => _dob = '${picked.year}-${two(picked.month)}-${two(picked.day)}');
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_mobileError.isNotEmpty) return;
    final pt = context.pt;
    setState(() {
      _saving = true;
      _notice = null;
    });
    try {
      await context.read<ProfileCubit>().saveProfile({
        'given_name': _given.text,
        'family_name': _family.text,
        'mobile': _mobile.text,
        'date_of_birth': _dob.isEmpty ? null : _dob,
        'sex': _sex,
        'address': _address.text,
        'company_name': _company.text,
        'user_type': _userType,
      });
      if (mounted) setState(() => _notice = ProfileNotice.ok(pt.saved));
    } catch (e) {
      if (mounted) setState(() => _notice = ProfileNotice.err(errorMessage(e, pt.saveFailed)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pt = context.pt;
    final narrow = MediaQuery.sizeOf(context).width < 640;

    Widget pair(Widget a, Widget b, {bool stackOnPhone = false}) => stackOnPhone && narrow
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [a, const SizedBox(height: 16), b],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [Expanded(child: a), const SizedBox(width: 16), Expanded(child: b)],
          );

    Widget labelled(String label, Widget field) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [FieldLabel(label), field],
    );

    Widget select(String value, Map<String, String> options, ValueChanged<String> onChanged) =>
        DropdownButtonFormField<String>(
          initialValue: value,
          isExpanded: true,
          decoration: profileInput(context),
          items: [
            for (final e in options.entries)
              DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (v) {
            if (v != null) setState(() => onChanged(v));
          },
        );

    final age = computeAge(_dob);
    return SectionCard(
      icon: Icons.person_outline,
      title: pt.personalInfo,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            pair(
              labelled(
                pt.firstName,
                TextFormField(
                  controller: _given,
                  decoration: profileInput(context),
                  validator: (v) => (v ?? '').isEmpty ? pt.required : null,
                ),
              ),
              labelled(
                pt.lastName,
                TextFormField(controller: _family, decoration: profileInput(context)),
              ),
            ),
            const SizedBox(height: 16),
            labelled(
              pt.mobile,
              TextField(
                controller: _mobile,
                keyboardType: TextInputType.phone,
                textDirection: TextDirection.ltr,
                textAlign: context.isArabic ? TextAlign.right : TextAlign.left,
                onChanged: _onMobileChanged,
                decoration: profileInput(
                  context,
                  hint: '+20 1XX XXX XXXX',
                  error: _mobileError.isEmpty ? null : _mobileError,
                ),
              ),
            ),
            const SizedBox(height: 16),
            pair(
              stackOnPhone: true,
              labelled(
                pt.dateOfBirth,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: _pickDob,
                      child: InputDecorator(
                        decoration: profileInput(context).copyWith(
                          suffixIcon: _dob.isEmpty
                              ? const Icon(Icons.calendar_today_outlined, size: 18)
                              : IconButton(
                                  icon: const Icon(Icons.clear, size: 18),
                                  onPressed: () => setState(() => _dob = ''),
                                ),
                        ),
                        child: Text(_dob, textDirection: TextDirection.ltr),
                      ),
                    ),
                    if (_dob.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          pt.ageYears(age),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: context.palette.leaf,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              labelled(
                pt.gender,
                select(_sex, {'Male': pt.male, 'Female': pt.female, 'Other': pt.other}, (v) => _sex = v),
              ),
            ),
            const SizedBox(height: 16),
            labelled(pt.address, TextField(controller: _address, decoration: profileInput(context))),
            const SizedBox(height: 16),
            pair(
              labelled(
                pt.accountType,
                select(
                  _userType,
                  {'Individual': pt.individual, 'Company': pt.companyType},
                  (v) => _userType = v,
                ),
              ),
              labelled(pt.company, TextField(controller: _company, decoration: profileInput(context))),
            ),
            const SizedBox(height: 16),
            if (_notice != null) ...[NoticeBox(_notice), const SizedBox(height: 16)],
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(
                backgroundColor: context.palette.accent,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(44),
              ),
              icon: _saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.save_outlined, size: 16),
              label: Text(pt.saveChanges),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Appearance ─────────────────────────────────────────────────────────────

class _AppearanceCard extends StatelessWidget {
  const _AppearanceCard();

  @override
  Widget build(BuildContext context) {
    final settings = _maybeRead<SettingsCubit>(context);
    // Web renders the card only when `onThemeChange` is provided.
    if (settings == null) return const SizedBox.shrink();
    final pt = context.pt;
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: SectionCard(
        icon: Icons.palette_outlined,
        title: pt.appearance,
        subtitle: pt.appearanceHint,
        child: BlocBuilder<SettingsCubit, SettingsState>(
          bloc: settings,
          buildWhen: (a, b) => a.themeId != b.themeId,
          builder: (context, s) => ThemeGrid(
            themeId: s.themeId,
            onChange: (id) => settings.setTheme(id),
          ),
        ),
      ),
    );
  }
}

/// Web `ThemeGrid` (`columns={4}`: 2 per row on phones, 4 from 640 px).
class ThemeGrid extends StatelessWidget {
  const ThemeGrid({super.key, required this.themeId, required this.onChange});
  final String themeId;
  final ValueChanged<String> onChange;

  @override
  Widget build(BuildContext context) {
    final columns = MediaQuery.sizeOf(context).width >= 640 ? 4 : 2;
    final scheme = Theme.of(context).colorScheme;
    Widget group(bool dark, String label) {
      final themes = appPalettes.where((p) => p.dark == dark).toList();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(dark ? Icons.dark_mode_outlined : Icons.light_mode_outlined, size: 12,
                  color: scheme.onSurface.withValues(alpha: 0.6)),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                  color: scheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          GridView.count(
            crossAxisCount: columns,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 1.6,
            children: [
              for (final t in themes)
                _ThemeTile(theme: t, active: t.id == themeId, onTap: () => onChange(t.id)),
            ],
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        group(false, context.l('Light themes', 'ثيمات فاتحة').toUpperCase()),
        const SizedBox(height: 16),
        group(true, context.l('Dark themes', 'ثيمات داكنة').toUpperCase()),
      ],
    );
  }
}

class _ThemeTile extends StatelessWidget {
  const _ThemeTile({required this.theme, required this.active, required this.onTap});
  final AppPalette theme;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = context.palette.accent;
    final scheme = Theme.of(context).colorScheme;
    final [canvas, ink, tAccent, leaf] = theme.swatch;
    final dark = theme.dark;
    return Semantics(
      selected: active,
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: active ? accent : scheme.outlineVariant.withValues(alpha: 0.6),
              width: active ? 2 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(color: canvas, borderRadius: BorderRadius.circular(8)),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        width: 12,
                        decoration: BoxDecoration(
                          color: dark ? ink : Colors.white.withValues(alpha: 0.75),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: dark ? ink : Colors.white,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              FractionallySizedBox(
                                widthFactor: 0.75,
                                child: Container(
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: dark
                                        ? Colors.white.withValues(alpha: 0.55)
                                        : ink.withValues(alpha: 0.8),
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                ),
                              ),
                              Row(
                                children: [
                                  Container(
                                    width: 24,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      color: tAccent,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(color: leaf, shape: BoxShape.circle),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      theme.name(context.isArabic),
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (active) Icon(Icons.check, size: 13, color: accent),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Password ───────────────────────────────────────────────────────────────

class _PasswordCard extends StatefulWidget {
  const _PasswordCard();

  @override
  State<_PasswordCard> createState() => _PasswordCardState();
}

class _PasswordCardState extends State<_PasswordCard> {
  final _formKey = GlobalKey<FormState>();
  final _old = TextEditingController();
  final _new = TextEditingController();
  String _passError = '';
  ProfileNotice? _notice;
  bool _busy = false;

  @override
  void dispose() {
    _old.dispose();
    _new.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final pt = context.pt;
    setState(() {
      _passError = '';
      _notice = null;
    });
    if (!_formKey.currentState!.validate()) return;
    final pw = _new.text;
    if (!profilePasswordOk(pw)) {
      setState(() => _passError = pt.pwRules);
      return;
    }
    setState(() => _busy = true);
    try {
      await context.read<ProfileCubit>().changePassword(oldPassword: _old.text, newPassword: pw);
      _old.clear();
      _new.clear();
      if (mounted) setState(() => _notice = ProfileNotice.ok(pt.pwDone));
    } catch (e) {
      if (mounted) setState(() => _passError = errorMessage(e, pt.error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pt = context.pt;
    final hasPassword = context.select((ProfileCubit c) => c.state.profile?.hasPassword ?? false);
    final title = hasPassword ? pt.updatePassword : pt.createPassword;
    const rose = Color(0xFFE11D48);
    return SectionCard(
      icon: Icons.key_outlined,
      title: title,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!hasPassword) ...[
              Text(pt.googleNote, style: TextStyle(fontSize: 12, color: context.palette.leaf)),
              const SizedBox(height: 16),
            ],
            if (hasPassword) ...[
              FieldLabel(pt.oldPassword),
              TextFormField(
                controller: _old,
                obscureText: true,
                decoration: profileInput(context),
                validator: (v) => (v ?? '').isEmpty ? pt.required : null,
              ),
              const SizedBox(height: 16),
            ],
            FieldLabel(pt.newPassword),
            TextFormField(
              controller: _new,
              obscureText: true,
              decoration: profileInput(context),
              validator: (v) => (v ?? '').isEmpty ? pt.required : null,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : _submit,
              style: FilledButton.styleFrom(
                backgroundColor: context.palette.ink,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(44),
              ),
              child: Text(title),
            ),
            if (_notice != null) ...[const SizedBox(height: 16), NoticeBox(_notice)],
            if (_passError.isNotEmpty) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: rose.withValues(alpha: 0.08),
                  border: Border.all(color: rose.withValues(alpha: 0.3)),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.warning_amber_rounded, size: 16, color: rose),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _passError,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: rose),
                          ),
                          const SizedBox(height: 4),
                          Opacity(
                            opacity: 0.7,
                            child: Row(
                              children: [
                                const Icon(Icons.verified_user_outlined, size: 12, color: rose),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(pt.pwRules, style: const TextStyle(fontSize: 10, color: rose)),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ── Team ───────────────────────────────────────────────────────────────────

class _TeamCard extends StatefulWidget {
  const _TeamCard();

  @override
  State<_TeamCard> createState() => _TeamCardState();
}

class _TeamCardState extends State<_TeamCard> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _credits = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _credits.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    if (!_formKey.currentState!.validate()) return;
    final shared = _credits.text.trim().isEmpty ? null : parseNum(_credits.text)?.truncate();
    setState(() => _busy = true);
    try {
      await context.read<ProfileCubit>().addTeamMember(_email.text.trim(), shared);
      _email.clear();
      _credits.clear();
    } catch (e) {
      if (mounted) await showAlert(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove(int memberId) async {
    try {
      await context.read<ProfileCubit>().removeTeamMember(memberId);
    } catch (e) {
      if (mounted) await showAlert(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pt = context.pt;
    final team = context.select((ProfileCubit c) => c.state.team);
    final scheme = Theme.of(context).colorScheme;
    final accent = context.palette.accent;
    final tint = scheme.onSurface.withValues(alpha: 0.05);
    return SectionCard(
      icon: Icons.group_outlined,
      title: pt.teamManagement,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 160),
            child: team.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      pt.noTeam,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 13, color: Colors.grey),
                    ),
                  )
                : ListView.separated(
                    shrinkWrap: true,
                    itemCount: team.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, i) {
                      final m = team[i];
                      return Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(12)),
                        child: Row(
                          children: [
                            ProfileAvatar(
                              url: (m.picture ?? '').isNotEmpty ? fullImageUrl(m.picture) : null,
                              initials: initialsOf(m.name),
                              size: 32,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    m.name,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                                  ),
                                  Opacity(
                                    opacity: 0.6,
                                    child: Text(
                                      m.email,
                                      overflow: TextOverflow.ellipsis,
                                      textDirection: TextDirection.ltr,
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '${fmtValue(m.sharedCredits)} CR',
                                style: TextStyle(fontSize: 12, color: accent),
                              ),
                            ),
                            IconButton(
                              tooltip: pt.remove,
                              onPressed: () => _remove(m.memberId),
                              icon: const Icon(Icons.delete_outline, size: 18, color: Colors.red),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: tint,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FieldLabel(pt.memberEmail),
                  TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    textDirection: TextDirection.ltr,
                    decoration: profileInput(context),
                    validator: (v) {
                      final s = (v ?? '').trim();
                      if (s.isEmpty) return pt.required;
                      if (!isEmail(s)) return pt.invalidEmail;
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  FieldLabel(pt.sharedCredits),
                  TextField(
                    controller: _credits,
                    keyboardType: TextInputType.number,
                    decoration: profileInput(context, hint: pt.sharedHint),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.tonalIcon(
                    onPressed: _busy ? null : _add,
                    icon: const Icon(Icons.person_add_alt_1_outlined, size: 16),
                    label: Text(pt.addMember),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
