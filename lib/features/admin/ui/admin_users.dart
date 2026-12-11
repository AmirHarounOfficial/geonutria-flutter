import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/app_themes.dart';
import '../../../core/config/env.dart';
import '../../../core/localization/web_t.dart';
import '../../../core/widgets/data_uri_image.dart';
import '../../support/support_chat.dart';
import '../data/admin_repository.dart';
import 'admin_common.dart';

String _fmtDate(BuildContext context, Object? v) {
  final d = DateTime.tryParse('${v ?? ''}');
  if (d == null) return 'Invalid Date';
  final f = DateFormat.yMd(context.isArabic ? 'ar' : 'en')..useNativeDigits = false;
  return f.format(d.toLocal());
}

String _fmtDateTime(BuildContext context, Object? v) {
  final d = DateTime.tryParse('${v ?? ''}');
  if (d == null) return 'Invalid Date';
  final f = DateFormat.yMd(context.isArabic ? 'ar' : 'en').add_jms()
    ..useNativeDigits = false;
  return f.format(d.toLocal());
}

/// Web `AdminUsersDirectory` (directory + drill-down).
class AdminUsersDirectory extends StatefulWidget {
  const AdminUsersDirectory({super.key});

  @override
  State<AdminUsersDirectory> createState() => _AdminUsersDirectoryState();
}

class _AdminUsersDirectoryState extends State<AdminUsersDirectory> {
  List<Json> _users = const [];
  String _search = '';
  Json? _selected;
  bool _refreshing = false;

  AdminRepository get _repo => context.read<AdminRepository>();

  @override
  void initState() {
    super.initState();
    _fetchUsers();
  }

  Future<void> _fetchUsers() async {
    setState(() => _refreshing = true);
    try {
      final data = await _repo.users();
      if (mounted) setState(() => _users = data);
    } catch (e) {
      debugPrint('admin users: $e');
    }
    if (mounted) setState(() => _refreshing = false);
  }

  Future<void> _openUser(int userId) async {
    try {
      final data = await _repo.userProfile(userId);
      if (mounted) setState(() => _selected = data);
    } catch (e) {
      debugPrint('admin profile: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final sel = _selected;
    if (sel != null) {
      final profile = sel['profile'] is Map
          ? Map<String, dynamic>.from(sel['profile'] as Map)
          : <String, dynamic>{};
      return UserDrillDown(
        key: ValueKey('drill-${profile['id']}-${identityHashCode(sel)}'),
        user: sel,
        onBack: () {
          setState(() => _selected = null);
          _fetchUsers(); // web refetches when the drill-down closes
        },
        onRefresh: () {
          final id = (profile['id'] as num?)?.toInt();
          if (id != null) _openUser(id);
        },
      );
    }

    final q = _search.toLowerCase();
    final filtered = _users
        .where((u) => '${u['name']} ${u['email']}'.toLowerCase().contains(q))
        .toList();
    final ar = context.isArabic;
    final cs = Theme.of(context).colorScheme;

    return RefreshIndicator(
      onRefresh: _fetchUsers,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(child: AdminHeading(context.wt('admin.tabs.users'))),
              AdminRefreshButton(
                onPressed: _fetchUsers,
                busy: _refreshing,
                label: context.wt('admin.common.refresh'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            onChanged: (v) => setState(() => _search = v),
            decoration: InputDecoration(
              isDense: true,
              prefixIcon: const Icon(Icons.search),
              hintText: ar ? 'ابحث بالاسم أو البريد...' : 'Search users...',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            ),
          ),
          const SizedBox(height: 12),
          for (final u in filtered)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () {
                  final id = (u['id'] as num?)?.toInt();
                  if (id != null) _openUser(id);
                },
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${u['name'] ?? ''}',
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                          Icon(
                            u['is_verified'] == true || u['is_verified'] == 1
                                ? Icons.check_circle_outline
                                : Icons.cancel_outlined,
                            size: 16,
                            color: u['is_verified'] == true || u['is_verified'] == 1
                                ? context.palette.leaf
                                : cs.outline,
                            semanticLabel: context.wt('admin.users.verified'),
                          ),
                        ],
                      ),
                      Text(
                        '${u['email'] ?? ''}',
                        textDirection: TextDirection.ltr,
                        style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 12,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            '${context.wt('admin.users.role')}: ${ar ? ({'Admin': 'مدير', 'Normal User': 'مستخدم'}[u['role']] ?? '${u['role']}') : '${u['role']}'}',
                            style: const TextStyle(fontSize: 12),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: context.palette.leaf.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              '${context.wt('admin.users.aiCredits')}: ${u['ai_credits'] ?? ''}',
                              style: TextStyle(fontSize: 12, color: context.palette.leaf),
                            ),
                          ),
                          Text(
                            '${context.wt('admin.users.joined')}: ${_fmtDate(context, u['created_at'])}',
                            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The 12 features of the web `UserDrillDown` (L616-621).
const kAdminFeatures = [
  'IoT Device Readings', 'AI General Diagnosis', 'Global Active Context',
  'Leaf Doctor', 'Soil Analysis', 'Crop Recommendation Engine',
  'Crop Yield Estimator', 'Satellite Farm Analysis', 'Aerial Palm Counting',
  'AI Consultant Smart Assistant', 'Export Report', 'Technical Support',
];

/// Web `UserDrillDown`. Its strings are hard-coded English on the web too.
class UserDrillDown extends StatefulWidget {
  const UserDrillDown({
    super.key,
    required this.user,
    required this.onBack,
    required this.onRefresh,
  });

  final Json user;
  final VoidCallback onBack;
  final VoidCallback onRefresh;

  @override
  State<UserDrillDown> createState() => _UserDrillDownState();
}

class _UserDrillDownState extends State<UserDrillDown> {
  late Json _profile;
  late Map<String, dynamic> _permissions;
  late final TextEditingController _credits;
  bool _saving = false;
  bool _savingPerms = false;

  @override
  void initState() {
    super.initState();
    _profile = widget.user['profile'] is Map
        ? Map<String, dynamic>.from(widget.user['profile'] as Map)
        : <String, dynamic>{};
    _permissions = _profile['permissions'] is Map
        ? Map<String, dynamic>.from(_profile['permissions'] as Map)
        : <String, dynamic>{};
    _credits = TextEditingController(text: '${_profile['ai_credits'] ?? 0}');
  }

  @override
  void dispose() {
    _credits.dispose();
    super.dispose();
  }

  int? get _id => (_profile['id'] as num?)?.toInt();

  Future<void> _saveCredits() async {
    final id = _id;
    if (id == null) return;
    setState(() => _saving = true);
    try {
      await context.read<AdminRepository>().saveCredits(id, jsParseInt(_credits.text));
    } catch (e) {
      debugPrint('Credits error $e');
    }
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _savePermissions() async {
    final id = _id;
    if (id == null) return;
    setState(() => _savingPerms = true);
    try {
      await context.read<AdminRepository>().saveFeatures(id, _permissions);
      if (mounted) await adminAlert(context, 'Permissions saved successfully!');
    } catch (e) {
      debugPrint('Toggle error $e');
      if (mounted) await adminAlert(context, 'Failed to save permissions');
    }
    if (mounted) setState(() => _savingPerms = false);
  }

  ({String state, num cost}) _perm(String feat) {
    final p = _permissions[feat];
    if (p is Map) {
      return (
        state: '${p['state'] ?? 'credit_based'}',
        cost: p.containsKey('cost') && p['cost'] is num ? p['cost'] as num : 5,
      );
    }
    return (state: (p is String && p.isNotEmpty) ? p : 'credit_based', cost: 5);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final cs = Theme.of(context).colorScheme;
    final logs = (widget.user['logs'] is List)
        ? (widget.user['logs'] as List).whereType<Map>().toList()
        : const <Map>[];
    final name = '${_profile['name'] ?? ''}';

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        AdminCard(
          padding: const EdgeInsets.all(8),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 8,
            runSpacing: 8,
            children: [
              TextButton.icon(
                onPressed: widget.onBack,
                icon: const Icon(Icons.arrow_back),
                label: const Text('Back to Directory'),
              ),
              OutlinedButton.icon(
                onPressed: widget.onRefresh,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Refresh Credits & Data'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        // Section A - profile
        AdminCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 28,
                    backgroundColor: p.leaf.withValues(alpha: 0.12),
                    child: Text(
                      name.isNotEmpty ? name[0].toUpperCase() : 'U',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: p.leaf,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name.isNotEmpty ? name : 'Unknown User',
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          '${_nz(_profile['email']) ?? 'No email provided'} • ${_nz(_profile['mobile']) ?? 'No phone provided'}',
                          style: TextStyle(color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  Chip(label: Text('Role: ${_nz(_profile['role']) ?? 'User'}')),
                  Chip(
                    label: Text(
                      'Joined: ${_profile['created_at'] != null ? _fmtDate(context, _profile['created_at']) : 'N/A'}',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _Box(
                      title: 'Subscription Plan',
                      child: Text(
                        _nz(_profile['subscription_plan']) ?? 'Free Tier',
                        style: TextStyle(
                          color: p.leaf,
                          fontWeight: FontWeight.bold,
                          fontSize: 18,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _Box(
                      title: 'AI Credits',
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 80,
                            child: TextField(
                              controller: _credits,
                              textAlign: TextAlign.center,
                              keyboardType: const TextInputType.numberWithOptions(signed: true),
                              style: TextStyle(
                                color: Colors.amber.shade700,
                                fontWeight: FontWeight.bold,
                              ),
                              decoration: const InputDecoration(
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          FilledButton(
                            onPressed: _saving ? null : _saveCredits,
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.amber.shade700,
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                            ),
                            child: Text(_saving ? '...' : 'Save'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              if (_id != null) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => openSupportChat(context, userId: _id),
                  icon: const Icon(Icons.support_agent),
                  label: Text(context.l('Open support chat', 'فتح محادثة الدعم')),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        // Feature toggles
        AdminCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.check_circle_outline, color: p.leaf),
                  const SizedBox(width: 8),
                  const Expanded(child: AdminHeading('Granular Access Control')),
                ],
              ),
              const Divider(height: 24),
              for (final feat in kAdminFeatures) _featureTile(feat),
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: FilledButton.icon(
                  onPressed: _savingPerms ? null : _savePermissions,
                  icon: _savingPerms
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save_outlined),
                  label: const Text('Save Permissions'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        // Section B - activity timeline
        AdminCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.show_chart, color: p.leaf),
                  const SizedBox(width: 8),
                  const Expanded(child: AdminHeading('Activity Timeline')),
                ],
              ),
              const Divider(height: 24),
              if (logs.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 40),
                  child: Center(
                    child: Column(
                      children: [
                        Icon(Icons.show_chart, size: 48, color: cs.outlineVariant),
                        const SizedBox(height: 12),
                        const Text('No activity recorded yet.'),
                      ],
                    ),
                  ),
                )
              else
                for (final log in logs) _logTile(log),
            ],
          ),
        ),
      ],
    );
  }

  static String? _nz(Object? v) {
    if (v == null) return null;
    final s = '$v';
    return s.isEmpty ? null : s;
  }

  Widget _featureTile(String feat) {
    final perm = _perm(feat);
    final color = perm.state == 'unlimited'
        ? context.palette.leaf
        : perm.state == 'blocked'
            ? Colors.red
            : Colors.amber.shade700;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(feat, style: const TextStyle(fontWeight: FontWeight.w500)),
          const SizedBox(height: 6),
          DropdownButtonFormField<String>(
            key: ValueKey('$feat-${perm.state}'),
            initialValue: const ['credit_based', 'unlimited', 'blocked'].contains(perm.state)
                ? perm.state
                : null,
            isExpanded: true,
            style: TextStyle(color: color, fontSize: 14),
            decoration: InputDecoration(
              isDense: true,
              enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: color)),
              border: OutlineInputBorder(borderSide: BorderSide(color: color)),
            ),
            items: const [
              DropdownMenuItem(value: 'credit_based', child: Text('Credit Based')),
              DropdownMenuItem(value: 'unlimited', child: Text('Unlimited (Free)')),
              DropdownMenuItem(value: 'blocked', child: Text('Blocked')),
            ],
            onChanged: (v) => setState(
              () => _permissions[feat] = {'state': v, 'cost': perm.cost},
            ),
          ),
          if (perm.state == 'credit_based')
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                children: [
                  const Text('Cost:', style: TextStyle(fontSize: 12)),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 72,
                    child: TextFormField(
                      key: ValueKey('$feat-cost'),
                      initialValue: '${perm.cost}',
                      textAlign: TextAlign.center,
                      keyboardType: TextInputType.number,
                      // min="0": negative input is not accepted.
                      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9٠-٩]'))],
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: Colors.amber.shade700,
                      ),
                      decoration: const InputDecoration(
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (v) => _permissions[feat] = {
                        'state': perm.state,
                        'cost': jsParseInt(v),
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'credits',
                    style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _logTile(Map log) {
    final cs = Theme.of(context).colorScheme;
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 16,
            height: 16,
            margin: const EdgeInsets.only(top: 4),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: p.leaf, width: 2),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: cs.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 8,
                    children: [
                      Text(
                        '${log['action_type'] ?? ''}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        _fmtDateTime(context, log['created_at']),
                        style: TextStyle(
                          fontSize: 11,
                          fontFamily: 'monospace',
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  if (_truthy(log['feature_used']))
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        '${log['feature_used']}',
                        style: TextStyle(color: p.leaf, fontWeight: FontWeight.w500),
                      ),
                    ),
                  if (_truthy(log['inputs_json']))
                    JsonWithImages(data: log['inputs_json'], prefix: 'Input:'),
                  if (_truthy(log['outputs_json']))
                    JsonWithImages(
                      data: log['outputs_json'],
                      prefix: 'Output:',
                      output: true,
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static bool _truthy(Object? v) =>
      v != null && v != false && v != 0 && !(v is String && v.isEmpty);
}

class _Box extends StatelessWidget {
  const _Box({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Column(
        children: [
          Text(
            title.toUpperCase(),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 6),
          FittedBox(child: child),
        ],
      ),
    );
  }
}

// ── renderJsonWithImages (L502-602) ─────────────────────────────────────────

/// Web `isImageUrl`.
bool isAdminImageUrl(Object? val) {
  if (val is! String) return false;
  if (val.startsWith('data:image')) return true;
  if (RegExp(r'^https?://.*\.(png|jpe?g|webp|gif|svg)$', caseSensitive: false)
      .hasMatch(val)) {
    return true;
  }
  return val.contains('/static/uploads/') ||
      val.contains('/static/outputs/') ||
      val.contains('/static/satellite_plots/');
}

/// Web `getFullImageUrl`, resolved against the configured API host instead of
/// the hard-coded production domain (spec §12.11).
String adminFullImageUrl(String url) {
  if (url.isEmpty) return '';
  if (url.contains('127.0.0.1:8009') || url.contains('localhost:8009')) {
    var clean = url
        .replaceAll('http://127.0.0.1:8009', '')
        .replaceAll('http://localhost:8009', '');
    if (!clean.startsWith('/')) clean = '/$clean';
    return Env.resolveMedia(clean);
  }
  if (url.startsWith('http') || url.startsWith('data:')) return url;
  if (url.startsWith('/static/') || url.startsWith('static/')) {
    return Env.resolveMedia(url.startsWith('/') ? url : '/$url');
  }
  return url;
}

class JsonWithImages extends StatelessWidget {
  const JsonWithImages({
    super.key,
    required this.data,
    required this.prefix,
    this.output = false,
  });

  final Object? data;
  final String prefix;
  final bool output;

  static const _placeholder = '[Image Previewed Below]';

  @override
  Widget build(BuildContext context) {
    Object? parsed = data;
    if (data is String) {
      try {
        parsed = jsonDecode(data as String);
      } catch (_) {}
    }
    final cs = Theme.of(context).colorScheme;
    final color = output ? context.palette.leaf : cs.onSurfaceVariant;
    final textStyle = TextStyle(fontSize: 12, color: color, fontFamily: 'monospace');
    final prefixStyle = TextStyle(fontWeight: FontWeight.bold, color: color, fontSize: 12);

    Widget box(List<Widget> children) => Container(
          width: double.infinity,
          margin: const EdgeInsets.only(top: 8),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: output
                ? context.palette.leaf.withValues(alpha: 0.08)
                : cs.surface,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: output
                  ? context.palette.leaf.withValues(alpha: 0.3)
                  : cs.outlineVariant,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: children,
          ),
        );

    if (isAdminImageUrl(parsed)) {
      return box([
        Text(prefix, style: prefixStyle),
        const SizedBox(height: 8),
        Center(child: _AdminImage(url: parsed as String, maxWidth: 400)),
      ]);
    }

    if (parsed is Map || parsed is List) {
      final images = <String>[];
      Object? walk(Object? node) {
        if (node is List) {
          return [
            for (final v in node)
              if (isAdminImageUrl(v))
                (() {
                  images.add(v as String);
                  return _placeholder;
                })()
              else
                (v is Map || v is List) ? walk(v) : v,
          ];
        }
        if (node is Map) {
          return {
            for (final e in node.entries)
              '${e.key}': isAdminImageUrl(e.value)
                  ? (() {
                      images.add(e.value as String);
                      return _placeholder;
                    })()
                  : (e.value is Map || e.value is List)
                      ? walk(e.value)
                      : e.value,
          };
        }
        return node;
      }

      final clean = walk(parsed);
      return box([
        Text.rich(
          TextSpan(children: [
            TextSpan(text: '$prefix ', style: prefixStyle),
            TextSpan(
              text: const JsonEncoder.withIndent('  ').convert(clean),
              style: textStyle,
            ),
          ]),
        ),
        if (images.isNotEmpty) ...[
          const SizedBox(height: 12),
          for (final img in images)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Center(child: _AdminImage(url: img, maxWidth: 600)),
            ),
        ],
      ]);
    }

    String stringify(Object? v) {
      try {
        return const JsonEncoder.withIndent('  ').convert(v);
      } catch (_) {
        return '$v';
      }
    }

    return box([
      Text.rich(
        TextSpan(children: [
          TextSpan(text: '$prefix ', style: prefixStyle),
          TextSpan(text: stringify(parsed), style: textStyle),
        ]),
      ),
    ]);
  }
}

class _AdminImage extends StatelessWidget {
  const _AdminImage({required this.url, required this.maxWidth});
  final String url;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final full = adminFullImageUrl(url);
    final Widget img = full.startsWith('data:')
        ? DataUriImage(dataUri: full, fit: BoxFit.contain)
        : Image.network(
            full,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined, size: 48),
          );
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: InkWell(
        onTap: full.startsWith('http')
            ? () => launchUrl(Uri.parse(full), mode: LaunchMode.externalApplication)
            : null,
        child: ClipRRect(borderRadius: BorderRadius.circular(8), child: img),
      ),
    );
  }
}
