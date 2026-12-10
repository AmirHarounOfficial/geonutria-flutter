import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/config/app_themes.dart';
import '../../core/config/env.dart';
import '../../core/context/farm_context.dart';
import '../../core/localization/web_t.dart';
import '../../core/network/api_client.dart';
import '../../core/network/app_events.dart';
import '../../core/network/paywall_notifier.dart';
import '../../core/settings/settings_cubit.dart';
import '../../core/storage/secure_session.dart';
import '../../core/widgets/app_logo.dart';
import '../../core/widgets/theme_picker.dart';
import '../accounting/ui/accounting_screen.dart';
import '../admin/ui/admin_screen.dart';
import '../advanced_ai/advanced_ai_screen.dart';
import '../auth/bloc/auth_cubit.dart';
import '../billing/billing_screen.dart';
import '../billing/ui/paywall_popup.dart';
import '../consultant/consultant_screen.dart';
import '../control/bloc/control_cubit.dart';
import '../control/data/control_repository.dart';
import '../control/ui/control_screen.dart';
import '../crop_advisor/crop_advisor_screen.dart';
import '../dashboard/ui/dashboard_screen.dart';
import '../devices/bloc/devices_cubit.dart';
import '../devices/data/devices_repository.dart';
import '../devices/ui/my_devices_screen.dart';
import '../farm_context/farm_hierarchy_cubit.dart';
import '../help/help_guide_sheet.dart';
import '../leaf_doctor/leaf_doctor_screen.dart';
import '../notifications/notification_bell.dart';
import '../pesticide/pesticide_screen.dart';
import '../profile/ui/profile_screen.dart' show ProfileScreen;
import '../report/export_report_sheet.dart';
import '../satellite/satellite_screen.dart';
import '../support/support_chat.dart';
import '../vermicompost/vermicompost_screen.dart';
import '../water_irrigation/water_irrigation_screen.dart';
import '../yield_predict/yield_screen.dart';

/// One screen of the app (web `activeTab` id).
class _Tab {
  const _Tab(this.id, this.icon, this.builder, {this.adminOnly = false});
  final String id;
  final IconData icon;
  final WidgetBuilder builder;
  final bool adminOnly;
}

/// Every screen, in the web desktop sidebar order, then the screens the web
/// reaches only through links (profile via the avatar; leaf and consultant via
/// notifications) and My Devices (kept from the app, listed under "More").
final List<_Tab> _tabs = [
  _Tab('dashboard', Icons.dashboard_outlined, (_) => const DashboardScreen()),
  _Tab('control', Icons.bolt_outlined, (_) => const ControlScreen()),
  _Tab('irrigation', Icons.water_drop_outlined, (_) => const WaterIrrigationScreen()),
  _Tab('crops', Icons.grass_outlined, (_) => const CropAdvisorScreen()),
  _Tab('yield', Icons.trending_up, (_) => const YieldScreen()),
  _Tab('satellite', Icons.satellite_alt_outlined, (_) => const SatelliteScreen()),
  _Tab('pesticide', Icons.science_outlined, (_) => const PesticideScreen()),
  _Tab('advanced_ai', Icons.auto_awesome_outlined, (_) => const AdvancedAiScreen()),
  _Tab('billing', Icons.account_balance_wallet_outlined, (_) => const BillingScreen()),
  _Tab('accounting', Icons.calculate_outlined, (_) => const AccountingScreen()),
  _Tab('vermicompost', Icons.compost_outlined, (_) => const VermicompostScreen()),
  _Tab('admin', Icons.shield_outlined, (_) => const AdminScreen(), adminOnly: true),
  _Tab('profile', Icons.person_outline, (_) => const ProfileScreen()),
  _Tab('leaf', Icons.eco_outlined, (_) => const LeafDoctorScreen()),
  _Tab('consultant', Icons.smart_toy_outlined, (_) => const ConsultantScreen()),
  _Tab('my_devices', Icons.router_outlined, (_) => const MyDevicesScreen()),
];

/// Desktop sidebar entries (web App.js NavBtn order).
const _sidebarIds = [
  'dashboard', 'control', 'irrigation', 'crops', 'yield', 'satellite', 'pesticide',
  'advanced_ai', 'billing', 'accounting', 'vermicompost', 'my_devices', 'admin',
];

/// Phone bottom bar (web MobileNav PRIMARY) + "More".
const _primaryIds = ['dashboard', 'control', 'irrigation', 'advanced_ai'];

/// "More" grid order (web MobileNav MORE), plus My Devices.
const _moreIds = [
  'satellite', 'crops', 'yield', 'pesticide', 'accounting', 'vermicompost',
  'my_devices', 'billing', 'profile', 'admin',
];

/// MobileNav TXT labels (short, for the bottom bar and More sheet).
String _shortLabel(BuildContext c, String id) => switch (id) {
  'dashboard' => c.l('Home', 'الرئيسية'),
  'control' => c.l('Control', 'التحكم'),
  'irrigation' => c.l('Irrigation', 'الري'),
  'advanced_ai' => c.l('AI', 'الذكاء'),
  'crops' => c.l('Crop advisor', 'مستشار المحاصيل'),
  'yield' => c.l('Yield forecast', 'توقعات الحصاد'),
  'satellite' => c.l('Satellite', 'الأقمار الصناعية'),
  'pesticide' => c.l('Pesticides', 'المبيدات'),
  'billing' => c.l('Credits & billing', 'الرصيد والدفع'),
  'accounting' => c.l('Accounts', 'الحسابات'),
  'vermicompost' => c.l('Vermicompost', 'السماد الدودي'),
  'admin' => c.l('Admin panel', 'لوحة الإدارة'),
  'profile' => c.l('My account', 'حسابي'),
  'my_devices' => c.l('My devices', 'أجهزتي'),
  _ => _title(c, id),
};

/// Page titles (web sidebar labels: t.titles / t.nav / t.control.title).
String _title(BuildContext c, String id) => switch (id) {
  'control' => WebT.has('control.title') ? c.wt('control.title') : c.l('Control', 'التحكم'),
  'billing' => c.wt('nav.billing'),
  'admin' => c.wt('nav.admin'),
  'vermicompost' => c.l('Vermicompost', 'السماد الدودي'),
  'profile' => c.l('My account', 'حسابي'),
  'my_devices' => c.l('My devices', 'أجهزتي'),
  _ => WebT.has('titles.$id') ? c.wt('titles.$id') : id,
};

/// Main signed-in container (web App.js shell + MobileNav).
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  String _active = 'dashboard';
  final Set<String> _activated = {'dashboard'};
  PaywallNotifier? _paywall;
  bool _paywallOpen = false;
  final List<StreamSubscription<dynamic>> _subs = [];

  late final DevicesCubit _devicesCubit;
  late final ControlCubit _controlCubit;
  late final FarmHierarchyCubit _farmHierarchyCubit;
  late final FarmContextCubit _farmContextCubit;
  late final NotificationsCubit _notificationsCubit;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final api = context.read<ApiClient>();
    final auth = context.read<AuthCubit>();
    _devicesCubit = DevicesCubit(DevicesRepository(api))..load();
    _controlCubit = ControlCubit(ControlRepository(api))..load();
    _farmHierarchyCubit = FarmHierarchyCubit(api, auth)..loadHierarchy();
    _farmContextCubit = FarmContextCubit(api, context.read<SecureSession>())..init(defaultFarmId: auth.state.defaultFarmId);
    _notificationsCubit = NotificationsCubit(api)..start();
    _paywall = context.read<PaywallNotifier>()..addListener(_onPaywall);
    _subs.addAll([
      AppEvents.on<NavigateTab>((e) => _select(e.tab)),
      AppEvents.on<OpenSupport>((e) {
        if (mounted) openSupportChat(context, mode: e.mode, userId: e.userId, screen: _active);
      }),
      AppEvents.on<FarmsChanged>((_) => _farmHierarchyCubit.loadHierarchy()),
    ]);
    // Credits are re-read whenever the app returns (web: window focus).
    auth.refreshCredits();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      context.read<AuthCubit>().refreshCredits();
      _notificationsCubit.load();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final s in _subs) {
      s.cancel();
    }
    _paywall?.removeListener(_onPaywall);
    _devicesCubit.close();
    _controlCubit.close();
    _farmHierarchyCubit.close();
    _farmContextCubit.close();
    _notificationsCubit.close();
    super.dispose();
  }

  void _onPaywall() {
    if (_paywallOpen || !mounted) return;
    _paywallOpen = true;
    PaywallPopup.show(context, onTopUp: () => _select('billing')).whenComplete(() {
      _paywallOpen = false;
      if (mounted) context.read<AuthCubit>().refreshCredits();
    });
  }

  void _select(String id) {
    final isAdmin = context.read<AuthCubit>().state.isAdmin;
    final tab = _tabs.where((t) => t.id == id).firstOrNull;
    if (tab == null || (tab.adminOnly && !isAdmin)) return;
    if (!mounted) return;
    setState(() {
      _active = id;
      _activated.add(id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = context.select<AuthCubit, bool>((c) => c.state.isAdmin);
    if (_tabs.firstWhere((t) => t.id == _active).adminOnly && !isAdmin) _active = 'dashboard';
    final wide = MediaQuery.of(context).size.width >= 1024;

    final body = IndexedStack(
      index: _tabs.indexWhere((t) => t.id == _active),
      children: [
        for (final t in _tabs)
          _activated.contains(t.id) && (!t.adminOnly || isAdmin)
              ? TickerMode(enabled: t.id == _active, child: Builder(builder: t.builder))
              : const SizedBox.shrink(),
      ],
    );

    return MultiBlocProvider(
      providers: [
        BlocProvider.value(value: _devicesCubit),
        BlocProvider.value(value: _controlCubit),
        BlocProvider.value(value: _farmHierarchyCubit),
        BlocProvider.value(value: _farmContextCubit),
        BlocProvider.value(value: _notificationsCubit),
      ],
      child: Scaffold(
        appBar: _Header(
          title: _title(context, _active),
          onProfile: () => _select('profile'),
          onBilling: () => _select('billing'),
          onHelp: () => showHelpGuide(context, _active),
        ),
        body: wide
            ? Row(
                children: [
                  _Sidebar(
                    active: _active,
                    isAdmin: isAdmin,
                    onSelect: _select,
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(child: body),
                ],
              )
            : body,
        floatingActionButton: FloatingActionButton.small(
          heroTag: 'support-fab',
          tooltip: context.l('Help & support', 'الدعم والمساعدة'),
          onPressed: () => openSupportChat(context, screen: _active),
          child: const Icon(Icons.chat_bubble_outline),
        ),
        bottomNavigationBar: wide
            ? null
            : NavigationBar(
                selectedIndex: _primaryIds.contains(_active) ? _primaryIds.indexOf(_active) : _primaryIds.length,
                onDestinationSelected: (i) {
                  if (i < _primaryIds.length) {
                    _select(_primaryIds[i]);
                  } else {
                    _openMore(isAdmin);
                  }
                },
                destinations: [
                  for (final id in _primaryIds)
                    NavigationDestination(
                      icon: Icon(_tabs.firstWhere((t) => t.id == id).icon),
                      label: _shortLabel(context, id),
                    ),
                  NavigationDestination(icon: const Icon(Icons.grid_view_rounded), label: context.l('More', 'المزيد')),
                ],
              ),
      ),
    );
  }

  void _openMore(bool isAdmin) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) => MultiBlocProvider(
        providers: [BlocProvider.value(value: _farmContextCubit)],
        child: _MoreSheet(
          isAdmin: isAdmin,
          onSelect: (id) {
            Navigator.pop(sheet);
            _select(id);
          },
          onExport: () {
            Navigator.pop(sheet);
            showExportReportSheet(context);
          },
          onSupport: () {
            Navigator.pop(sheet);
            openSupportChat(context, screen: _active);
          },
        ),
      ),
    );
  }
}

/// Header: avatar → profile, page title, farm selector, help, notifications,
/// team credits chip, AI credits (→ billing; rose when empty).
class _Header extends StatelessWidget implements PreferredSizeWidget {
  const _Header({required this.title, required this.onProfile, required this.onBilling, required this.onHelp});

  final String title;
  final VoidCallback onProfile;
  final VoidCallback onBilling;
  final VoidCallback onHelp;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight + 44);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AppBar(
      titleSpacing: 8,
      leading: Padding(
        padding: const EdgeInsetsDirectional.only(start: 8),
        child: _Avatar(onTap: onProfile),
      ),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      actions: [
        IconButton(tooltip: context.wt('header.helpTooltip'), onPressed: onHelp, icon: const Icon(Icons.help_outline)),
        const NotificationBell(),
        BlocBuilder<AuthCubit, AuthState>(
          buildWhen: (a, b) => a.aiCredits != b.aiCredits || a.teamCredits != b.teamCredits,
          builder: (ctx, st) {
            final empty = st.aiCredits <= 0;
            const rose = Color(0xFFE11D48);
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (st.teamCredits > 0)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 4),
                    child: Tooltip(
                      message: context.l('Team credits', 'رصيد الفريق'),
                      child: Chip(
                        visualDensity: VisualDensity.compact,
                        avatar: const Icon(Icons.groups_2_outlined, size: 16, color: Colors.indigo),
                        label: Text('${st.teamCredits}'),
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: ActionChip(
                    tooltip: context.wt('header.aiCredits'),
                    visualDensity: VisualDensity.compact,
                    backgroundColor: empty ? rose.withValues(alpha: 0.12) : null,
                    side: empty ? const BorderSide(color: rose) : null,
                    avatar: Icon(Icons.bolt, size: 18, color: empty ? rose : p.accent),
                    label: Text('${st.aiCredits}', style: TextStyle(color: empty ? rose : null)),
                    onPressed: onBilling,
                  ),
                ),
              ],
            );
          },
        ),
      ],
      bottom: const PreferredSize(
        preferredSize: Size.fromHeight(44),
        child: _FarmSelectorBar(),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.onTap});
  final VoidCallback onTap;

  static String initials(String? name) {
    final parts = (name ?? '').trim().split(RegExp(r'\s+')).where((s) => s.isNotEmpty).take(2);
    final s = parts.map((w) => w.characters.first.toUpperCase()).join();
    return s.isEmpty ? '?' : s;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return BlocBuilder<AuthCubit, AuthState>(
      buildWhen: (a, b) => a.picture != b.picture || a.name != b.name,
      builder: (context, st) {
        final pic = st.picture ?? '';
        return InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: CircleAvatar(
            radius: 18,
            backgroundColor: p.accent.withValues(alpha: 0.18),
            foregroundImage: pic.isNotEmpty ? NetworkImage(Env.resolveMedia(pic)) : null,
            onForegroundImageError: pic.isNotEmpty ? (_, _) {} : null,
            child: Text(initials(st.name),
                style: TextStyle(color: p.accent, fontWeight: FontWeight.w800, fontSize: 13)),
          ),
        );
      },
    );
  }
}

/// Header `FarmPlantSelector`: only the farm choice is used by the app (it
/// sets the active farm); crop and tree narrow the selection like the web.
class _FarmSelectorBar extends StatelessWidget {
  const _FarmSelectorBar();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<FarmHierarchyCubit, FarmHierarchyState>(
      builder: (context, h) {
        return BlocBuilder<FarmContextCubit, FarmContextState>(
          buildWhen: (a, b) => a.activeFarmId != b.activeFarmId,
          builder: (context, ctx) {
            final farmId = ctx.activeFarmId;
            if (h.selectedFarmId != farmId && farmId != null && h.farms.any((f) => f.id == farmId)) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                context.read<FarmHierarchyCubit>().selectFarm(farmId);
              });
            }
            final crops = h.filteredCrops;
            final trees = h.filteredTrees;
            return SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                children: [
                  _Picker<int>(
                    icon: Icons.agriculture_outlined,
                    hint: context.wt('common.selectFarm'),
                    value: h.farms.any((f) => f.id == farmId) ? farmId : null,
                    items: {for (final f in h.farms) f.id: f.name},
                    onChanged: (id) {
                      context.read<FarmHierarchyCubit>().selectFarm(id);
                      context.read<FarmContextCubit>().setActiveFarm(id);
                    },
                  ),
                  const SizedBox(width: 8),
                  _Picker<int>(
                    icon: Icons.grass,
                    hint: context.wt('common.selectCrop'),
                    value: h.selectedCropId,
                    enabled: farmId != null,
                    items: {for (final c in crops) c.id: c.name},
                    onChanged: (id) => context.read<FarmHierarchyCubit>().selectCrop(id),
                  ),
                  if (h.isTreeCrop) ...[
                    const SizedBox(width: 8),
                    _Picker<int>(
                      icon: Icons.park_outlined,
                      hint: context.wt('common.selectTree'),
                      value: h.selectedTreeId,
                      items: {for (final t in trees) t.id: '${t.treeName} (${t.treeCode})'},
                      onChanged: (id) => context.read<FarmHierarchyCubit>().selectTree(id),
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _Picker<T> extends StatelessWidget {
  const _Picker({
    required this.icon,
    required this.hint,
    required this.value,
    required this.items,
    required this.onChanged,
    this.enabled = true,
  });

  final IconData icon;
  final String hint;
  final T? value;
  final Map<T, String> items;
  final ValueChanged<T?> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final label = value != null ? (items[value] ?? hint) : hint;
    return PopupMenuButton<T>(
      enabled: enabled && items.isNotEmpty,
      onSelected: onChanged,
      itemBuilder: (_) => [
        for (final e in items.entries) PopupMenuItem<T>(value: e.key, child: Text(e.value)),
      ],
      child: Chip(
        visualDensity: VisualDensity.compact,
        avatar: Icon(icon, size: 16),
        label: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 180),
          child: Text(label, overflow: TextOverflow.ellipsis),
        ),
      ),
    );
  }
}

/// Desktop/tablet sidebar (≥ 1024 px), web App.js order + footer actions.
class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.active, required this.isAdmin, required this.onSelect});
  final String active;
  final bool isAdmin;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final ids = [for (final id in _sidebarIds) if (id != 'admin' || isAdmin) id];
    return SizedBox(
      width: 240,
      child: Column(
        children: [
          const Padding(padding: EdgeInsets.all(16), child: AppLogo(size: 48)),
          Expanded(
            child: ListView(
              children: [
                for (final id in ids)
                  ListTile(
                    selected: id == active,
                    leading: Icon(_tabs.firstWhere((t) => t.id == id).icon),
                    title: Text(_title(context, id), maxLines: 1, overflow: TextOverflow.ellipsis),
                    onTap: () => onSelect(id),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.picture_as_pdf_outlined),
            title: Text(context.wt('common.export')),
            onTap: () => showExportReportSheet(context),
          ),
          ListTile(
            leading: const Icon(Icons.palette_outlined),
            title: Text(context.l('Theme', 'المظهر')),
            onTap: () => showThemePicker(context),
          ),
          ListTile(
            leading: const Icon(Icons.translate),
            title: Text(context.l('العربية', 'English')),
            onTap: () => context.read<SettingsCubit>().toggleLocale(),
          ),
          ListTile(
            leading: const Icon(Icons.logout),
            title: Text(context.wt('common.logout')),
            onTap: () => context.read<AuthCubit>().logout(),
          ),
        ],
      ),
    );
  }
}

/// Web MobileNav "More" sheet.
class _MoreSheet extends StatefulWidget {
  const _MoreSheet({required this.isAdmin, required this.onSelect, required this.onExport, required this.onSupport});
  final bool isAdmin;
  final ValueChanged<String> onSelect;
  final VoidCallback onExport;
  final VoidCallback onSupport;

  @override
  State<_MoreSheet> createState() => _MoreSheetState();
}

class _MoreSheetState extends State<_MoreSheet> {
  bool _showThemes = false;

  static const _hues = {
    'satellite': Color.fromARGB(255, 75, 116, 230),
    'crops': Color.fromARGB(255, 226, 142, 22),
    'yield': Color.fromARGB(255, 13, 165, 120),
    'pesticide': Color.fromARGB(255, 226, 73, 98),
    'accounting': Color.fromARGB(255, 94, 98, 226),
    'vermicompost': Color.fromARGB(255, 160, 110, 60),
    'my_devices': Color.fromARGB(255, 40, 150, 160),
    'billing': Color.fromARGB(255, 22, 151, 222),
    'profile': Color.fromARGB(255, 100, 116, 139),
    'admin': Color.fromARGB(255, 134, 92, 240),
  };

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final ids = [for (final id in _moreIds) if (id != 'admin' || widget.isAdmin) id];
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.88),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: BlocBuilder<AuthCubit, AuthState>(
            builder: (context, st) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(st.name ?? '', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                          Text(
                            '${context.l('AI credits', 'رصيد الذكاء')}: ${st.aiCredits}'
                            '${st.teamCredits > 0 ? ' + ${st.teamCredits}' : ''}',
                            style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    FilledButton.tonal(
                      style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                      onPressed: () => widget.onSelect('billing'),
                      child: Text(context.l('Top up', 'شحن الرصيد')),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(context.l('All screens', 'كل الشاشات'), style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                GridView.count(
                  crossAxisCount: 3,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 1.05,
                  children: [
                    for (final id in ids)
                      InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => widget.onSelect(id),
                        child: Ink(
                          decoration: BoxDecoration(
                            color: (_hues[id] ?? p.accent).withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(_tabs.firstWhere((t) => t.id == id).icon, color: _hues[id] ?? p.accent),
                              const SizedBox(height: 6),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 4),
                                child: Text(_shortLabel(context, id),
                                    textAlign: TextAlign.center,
                                    maxLines: 2,
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(context.l('Settings', 'الإعدادات'), style: const TextStyle(fontWeight: FontWeight.w700)),
                ListTile(
                  leading: const Icon(Icons.picture_as_pdf_outlined),
                  title: Text(context.l('Export report', 'تصدير تقرير')),
                  onTap: widget.onExport,
                ),
                ListTile(
                  leading: const Icon(Icons.chat_bubble_outline),
                  title: Text(context.l('Help & support', 'الدعم والمساعدة')),
                  onTap: widget.onSupport,
                ),
                ListTile(
                  leading: const Icon(Icons.palette_outlined),
                  title: Text(context.l('Theme', 'المظهر')),
                  trailing: const ThemeModeSwitch(),
                ),
                ListTile(
                  leading: const Icon(Icons.color_lens_outlined),
                  title: Text(context.l('More colours', 'ألوان أخرى')),
                  trailing: Icon(_showThemes ? Icons.expand_less : Icons.expand_more),
                  onTap: () => setState(() => _showThemes = !_showThemes),
                ),
                if (_showThemes) const ThemeGrid(),
                ListTile(
                  leading: const Icon(Icons.translate),
                  title: Text(context.l('العربية', 'English')),
                  onTap: () => context.read<SettingsCubit>().toggleLocale(),
                ),
                ListTile(
                  leading: const Icon(Icons.logout, color: Color(0xFFE11D48)),
                  title: Text(context.l('Log out', 'تسجيل الخروج'),
                      style: const TextStyle(color: Color(0xFFE11D48))),
                  onTap: () {
                    Navigator.pop(context);
                    context.read<AuthCubit>().logout();
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
