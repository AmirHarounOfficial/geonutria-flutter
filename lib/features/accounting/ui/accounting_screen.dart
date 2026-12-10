import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:intl/intl.dart' show DateFormat, NumberFormat;

import '../../../core/config/app_themes.dart';
import '../../../core/localization/app_lang.dart';
import '../../../core/localization/web_t.dart';
import '../../../core/network/api_client.dart';
import '../../../core/validation/validation_rules.dart';
import '../../auth/bloc/auth_cubit.dart';

/// Port of the web `views/AccountingView.js` (Farm Accounting).
///
/// The tree is the flat `nodes[]` list from `GET /accounting/tree/{uid}?year=`
/// rebuilt client-side from `parent_id`, exactly as the web does. Nodes stay
/// plain JSON maps so `tree_data` for the AI advisor is the same shape the web
/// sends.
class AccountingScreen extends StatefulWidget {
  const AccountingScreen({super.key});

  @override
  State<AccountingScreen> createState() => _AccountingScreenState();
}

typedef _Node = Map<String, dynamic>;

double _d(dynamic v) => v is num ? v.toDouble() : (double.tryParse('${v ?? ''}') ?? 0);
int? _id(dynamic v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');

/// Web `formatAmount`.
String formatAmount(num? value, String symbol) {
  if (value == null) return '0 $symbol';
  final abs = value.abs();
  final String formatted;
  if (abs >= 1000000) {
    formatted = '${(abs / 1000000).toStringAsFixed(1)}M';
  } else if (abs >= 1000) {
    formatted = '${(abs / 1000).toStringAsFixed(1)}K';
  } else {
    formatted = NumberFormat('#,##0.##', 'en_US').format(abs);
  }
  return '${value < 0 ? '-' : ''}$formatted $symbol';
}

/// The streamed advisor state, shared between the screen and the sheet.
class _Advisor extends ChangeNotifier {
  String length = 'medium';
  String response = '';
  String thinking = '';
  bool isThinking = false;
  bool streaming = false;
  StreamSubscription<dynamic>? sub;
  Completer<void>? done;

  void update(void Function() fn) {
    fn();
    notifyListeners();
  }

  void abort() {
    sub?.cancel();
    sub = null;
    if (done != null && !done!.isCompleted) done!.complete();
    if (streaming) update(() => streaming = false);
  }
}

class _AccountingScreenState extends State<AccountingScreen> with AutomaticKeepAliveClientMixin {
  List<_Node> _nodes = [];
  int _year = DateTime.now().year;
  bool _loading = true;
  final _advisor = _Advisor();
  bool _advisorOpen = false;
  final Map<int, Timer> _saveTimers = {};
  final Map<int, Map<String, dynamic>> _pendingUpdates = {};
  final Map<int, List<void Function(bool)>> _pendingCallbacks = {};
  String _lastReportSig = '';
  String _reportLang = '';

  ApiClient get _api => context.read<ApiClient>();
  int? get _uid => context.read<AuthCubit>().state.userId ?? _api.userId;
  String get _lang => context.isArabic ? 'ar' : 'en';

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _loadTree();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Breakdown names follow the UI language, as on the web.
    final lang = context.isArabic ? 'ar' : 'en';
    if (_reportLang.isNotEmpty && _reportLang != lang) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _commitStaticReport());
    }
    _reportLang = lang;
  }

  @override
  void dispose() {
    for (final t in _saveTimers.values) {
      t.cancel();
    }
    _advisor.abort();
    _advisor.dispose();
    super.dispose();
  }

  // ── Load ─────────────────────────────────────────────────────────────
  Future<void> _loadTree() async {
    setState(() => _loading = true);
    try {
      final data = await _api.get('/accounting/tree/$_uid', query: {'year': _year});
      final list = data is Map ? data['nodes'] : null;
      if (!mounted) return;
      setState(() {
        _nodes = list is List ? list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : [];
      });
    } catch (_) {
      // web: console.error only
    } finally {
      if (mounted) {
        setState(() => _loading = false);
        _commitStaticReport();
      }
    }
  }

  // ── Derived ──────────────────────────────────────────────────────────
  List<_Node> _childrenOf(dynamic id) => _nodes.where((n) => n['parent_id'] != null && n['parent_id'] == id).toList();
  List<_Node> _roots(String type) => _nodes.where((n) => n['node_type'] == type && n['parent_id'] == null).toList();

  double _nodeTotal(dynamic id) {
    final children = _childrenOf(id);
    if (children.isEmpty) {
      final node = _nodes.where((n) => n['id'] == id).firstOrNull;
      return _d(node?['total_amount']);
    }
    return children.fold(0.0, (s, c) => s + _nodeTotal(c['id']));
  }

  double _branchTotal(List<_Node> roots) => roots.fold(0.0, (s, n) => s + _nodeTotal(n['id']));

  String _name(_Node n, String lang) {
    final cat = lang == 'ar' ? n['category_name_ar'] : n['category_name_en'];
    final s = '${(cat == null || '$cat'.isEmpty) ? (n['custom_name'] ?? '') : cat}';
    return s;
  }

  // ── Static report block (works without the AI) ───────────────────────
  void _commitStaticReport() {
    if (!mounted || _loading || _nodes.isEmpty) return;
    final lang = _lang;
    final revRoots = _roots('revenue');
    final expRoots = _roots('expense');
    final totalRevenue = _branchTotal(revRoots);
    final totalExpenses = _branchTotal(expRoots);
    final net = totalRevenue - totalExpenses;
    double pct(double a, double b) => b > 0 ? (a / b * 1000).round() / 10 : 0;

    List<Map<String, dynamic>> breakdown(List<_Node> roots, double denom, String pctKey) {
      final rows = roots
          .map((n) => {'name': _name(n, lang), 'amount': _nodeTotal(n['id'])})
          .toList()
        ..sort((a, b) => (b['amount'] as double).compareTo(a['amount'] as double));
      final head = rows.take(8).toList();
      final tail = rows.skip(8).toList();
      if (tail.isNotEmpty) {
        head.add({
          'name': lang == 'ar' ? 'أخرى' : 'Other',
          'amount': tail.fold<double>(0, (s, r) => s + (r['amount'] as double)),
        });
      }
      return [
        for (final r in head)
          {
            'name': r['name'],
            'amount': r['amount'],
            pctKey: pct(r['amount'] as double, denom),
            'pct_of_revenue': pct(r['amount'] as double, totalRevenue),
          },
      ];
    }

    final revenueBreakdown = breakdown(revRoots, totalRevenue, 'pct_of_revenue');
    final expenseBreakdown = breakdown(expRoots, totalExpenses, 'pct_of_expenses');
    final summary = {
      'fiscal_year': _year,
      'currency': lang == 'ar' ? 'ج.م' : 'EGP',
      'total_revenue': totalRevenue,
      'total_expenses': totalExpenses,
      'net_profit': net,
      'profit_margin': pct(net, totalRevenue),
      'expense_ratio': pct(totalExpenses, totalRevenue),
      'revenue_item_count': _nodes.where((n) => n['node_type'] == 'revenue').length,
      'expense_item_count': _nodes.where((n) => n['node_type'] == 'expense').length,
      'verdict': net > 0 ? 'profit' : (net < 0 ? 'loss' : 'breakeven'),
    };
    final sig = jsonEncode([summary, revenueBreakdown, expenseBreakdown]);
    if (sig == _lastReportSig) return;
    _lastReportSig = sig;
    _api.reports.commitModule('accounting', {
      'accounting_summary': summary,
      'accounting_revenue_breakdown': revenueBreakdown,
      'accounting_expense_breakdown': expenseBreakdown,
    });
  }

  void _nodesChanged() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _commitStaticReport());
  }

  // ── CRUD ─────────────────────────────────────────────────────────────
  void _updateNode(int id, Map<String, dynamic> updates, [void Function(bool ok)? callback]) {
    setState(() {
      _nodes = [for (final n in _nodes) n['id'] == id ? {...n, ...updates} : n];
    });
    _nodesChanged();
    // Debounced 500 ms per node. Pending fields are merged so a quick edit of
    // two fields saves both.
    (_pendingUpdates[id] ??= {}).addAll(updates);
    if (callback != null) (_pendingCallbacks[id] ??= []).add(callback);
    _saveTimers[id]?.cancel();
    _saveTimers[id] = Timer(const Duration(milliseconds: 500), () async {
      _saveTimers.remove(id);
      final body = _pendingUpdates.remove(id) ?? {};
      final cbs = _pendingCallbacks.remove(id) ?? const [];
      var ok = true;
      try {
        await _api.put('/accounting/node/$id', body: {'user_id': _uid, ...body});
      } catch (_) {
        ok = false;
      }
      for (final cb in cbs) {
        cb(ok);
      }
    });
  }

  Future<void> _addNode(int? parentId, String type) async {
    try {
      final created = await _api.post('/accounting/node', body: {
        'user_id': _uid,
        'parent_id': parentId,
        'node_type': type,
        'fiscal_year': _year,
        'total_amount': 0,
      });
      if (!mounted || created is! Map) return;
      setState(() => _nodes = [..._nodes, Map<String, dynamic>.from(created)]);
      _nodesChanged();
    } catch (_) {}
  }

  Future<void> _deleteNode(int id) async {
    Set<dynamic> collect(dynamic nid) => {nid, for (final c in _childrenOf(nid)) ...collect(c['id'])};
    final ids = collect(id);
    setState(() => _nodes = _nodes.where((n) => !ids.contains(n['id'])).toList());
    _nodesChanged();
    try {
      await _api.delete('/accounting/node/$id', query: {'user_id': _uid});
    } catch (_) {
      _loadTree();
    }
  }

  Future<void> _selectCategory(int nodeId, Map<String, dynamic> cat) async {
    setState(() {
      _nodes = [
        for (final n in _nodes)
          n['id'] == nodeId
              ? {
                  ...n,
                  'category_id': cat['id'],
                  'custom_name': null,
                  'category_name_en': cat['name_en'],
                  'category_name_ar': cat['name_ar'],
                }
              : n,
      ];
    });
    _nodesChanged();
    try {
      await _api.put('/accounting/node/$nodeId', body: {'user_id': _uid, 'category_id': cat['id'], 'custom_name': null});
    } catch (_) {}
  }

  // ── AI advisor ───────────────────────────────────────────────────────
  Future<void> _analyze() async {
    if (_nodes.isEmpty || _advisor.streaming) return;
    final a = _advisor;
    final aiError = WebT.has('accounting.aiError') ? context.wt('accounting.aiError') : 'AI analysis failed.';
    final totalRevenue = _branchTotal(_roots('revenue'));
    final totalExpenses = _branchTotal(_roots('expense'));
    final year = _year;
    final length = a.length;
    final body = {
      'user_id': _uid,
      'fiscal_year': year,
      'tree_data': [for (final n in _nodes) {...n, 'computed_total': _nodeTotal(n['id'])}],
      'calculated_total_revenue': totalRevenue,
      'calculated_total_expenses': totalExpenses,
      'calculated_net_profit': totalRevenue - totalExpenses,
      'lang': AppLang.current == 'en' ? 'en' : 'ar',
      'length': length,
    };
    a.update(() {
      a.streaming = true;
      a.response = '';
      a.thinking = '';
      a.isThinking = false;
    });
    if (!_advisorOpen) _openAdvisor();

    final text = StringBuffer();
    final done = a.done = Completer<void>();
    a.sub = _api.streamSse('/accounting/ai-advisor', body: body).listen(
      (ev) {
        if (ev.error != null) {
          a.update(() => a.response += '\n\n**Error**: ${ev.error}');
          return;
        }
        if (ev.reasoning != null && ev.reasoning!.isNotEmpty) {
          a.update(() {
            a.isThinking = true;
            a.thinking += ev.reasoning!;
          });
        }
        if (ev.content != null && ev.content!.isNotEmpty) {
          text.write(ev.content);
          a.update(() {
            a.isThinking = false;
            a.response = text.toString();
          });
        }
      },
      onError: (Object _) {
        a.update(() => a.response = aiError);
        if (!done.isCompleted) done.complete();
      },
      onDone: () async {
        final out = text.toString();
        if (out.isNotEmpty) {
          _api.reports.commitModule('accounting', {'accounting_ai_text': out});
          try {
            await _api.post('/accounting/reports', body: {
              'user_id': _uid,
              'fiscal_year': year,
              'report_content': out,
              'word_count_preference': length,
            });
          } catch (_) {}
        }
        if (!done.isCompleted) done.complete();
      },
      cancelOnError: true,
    );
    await done.future;
    if (!mounted) return;
    a.sub = null;
    a.update(() {
      a.streaming = false;
      a.isThinking = false;
    });
  }

  void _closeAdvisor() {
    _advisor.abort();
  }

  Future<void> _openAdvisor() async {
    if (_advisorOpen) return;
    _advisorOpen = true;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      builder: (_) => _AdvisorSheet(
        advisor: _advisor,
        hasNodes: () => _nodes.isNotEmpty,
        onAnalyze: _analyze,
      ),
    );
    _advisorOpen = false;
    _closeAdvisor();
  }

  // ── History ──────────────────────────────────────────────────────────
  Future<void> _openHistory() async {
    final future = _api.get('/accounting/reports/$_uid');
    await showDialog<void>(
      context: context,
      builder: (ctx) => _HistoryDialog(future: future),
    );
  }

  // ── Build ────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    super.build(context);
    final p = context.palette;
    final symbol = context.wt('accounting.currencySymbol');
    final revRoots = _roots('revenue');
    final expRoots = _roots('expense');
    final totalRevenue = _branchTotal(revRoots);
    final totalExpenses = _branchTotal(expRoots);
    final net = totalRevenue - totalExpenses;
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final wide = MediaQuery.sizeOf(context).width >= 1024;
    final yearLabel = context.l('Year', 'السنة');
    final yearText = WebT.has('accounting.yearLabel') ? context.wt('accounting.yearLabel') : yearLabel;
    final historyLabel = context.l('Reports History', 'سجل التقارير');
    final currentYear = DateTime.now().year;

    final topBar = Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            Text(yearText.toUpperCase(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
            const SizedBox(width: 8),
            DropdownButton<int>(
              value: _year,
              underline: const SizedBox.shrink(),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.bold),
              items: [
                for (var y = currentYear - 3; y <= currentYear + 3; y++) DropdownMenuItem(value: y, child: Text('$y')),
              ],
              onChanged: (y) {
                if (y == null || y == _year) return;
                setState(() => _year = y);
                _loadTree();
              },
            ),
          ]),
          Row(mainAxisSize: MainAxisSize.min, children: [
            Tooltip(
              message: historyLabel,
              child: TextButton.icon(
                onPressed: _openHistory,
                icon: const Icon(Icons.history, size: 18),
                label: Text(historyLabel, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: p.accent,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () => _advisorOpen ? null : _openAdvisor(),
              icon: const Icon(Icons.auto_awesome, size: 16),
              label: Text(context.wt('accounting.aiAdvisor'), style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
          ]),
        ],
      ),
    );

    Widget body;
    if (_loading) {
      body = Center(child: CircularProgressIndicator(color: p.accent));
    } else if (_nodes.isEmpty) {
      body = _emptyState(symbol);
    } else {
      final netCard = _netCard(net, totalRevenue, totalExpenses, symbol);
      final revenueBranch = _branch('revenue', revRoots, totalRevenue, symbol);
      final expenseBranch = _branch('expense', expRoots, totalExpenses, symbol);
      if (wide) {
        body = SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: isRtl ? revenueBranch : expenseBranch),
              const SizedBox(width: 24),
              Padding(padding: const EdgeInsets.only(top: 32), child: netCard),
              const SizedBox(width: 24),
              Expanded(child: isRtl ? expenseBranch : revenueBranch),
            ],
          ),
        );
      } else {
        body = ListView(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 32),
          children: [
            Center(child: netCard),
            const SizedBox(height: 20),
            revenueBranch,
            const SizedBox(height: 20),
            expenseBranch,
          ],
        );
      }
    }

    return Column(children: [
      topBar,
      Expanded(child: body),
    ]);
  }

  Widget _emptyState(String symbol) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 448),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _netShell(
              color: Colors.amber,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.calculate_outlined, size: 40, color: Colors.amber.withValues(alpha: 0.6)),
                Text('0 $symbol', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text(context.wt('accounting.netProfit'),
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: scheme.onSurface.withValues(alpha: 0.5))),
              ]),
            ),
            const SizedBox(height: 24),
            Text(context.wt('accounting.emptyTree'),
                textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(context.wt('accounting.emptyTreeDesc'),
                textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: scheme.onSurface.withValues(alpha: 0.6))),
            const SizedBox(height: 16),
            Wrap(spacing: 12, runSpacing: 12, alignment: WrapAlignment.center, children: [
              _tintButton(Colors.green, context.wt('accounting.revenues'), () => _addNode(null, 'revenue')),
              _tintButton(Colors.red, context.wt('accounting.expenses'), () => _addNode(null, 'expense')),
            ]),
          ]),
        ),
      ),
    );
  }

  Widget _tintButton(MaterialColor c, String label, VoidCallback onTap) => OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          foregroundColor: c.shade600,
          backgroundColor: c.withValues(alpha: 0.1),
          side: BorderSide(color: c.withValues(alpha: 0.2)),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        onPressed: onTap,
        icon: const Icon(Icons.add, size: 16),
        label: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
      );

  Widget _netShell({required Color color, required Widget child}) => Container(
        constraints: const BoxConstraints(minWidth: 180),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: color.withValues(alpha: 0.35), width: 2),
        ),
        child: child,
      );

  Widget _netCard(double net, double revenue, double expenses, String symbol) {
    final color = net > 0 ? Colors.green : (net < 0 ? Colors.red : Colors.amber);
    final label = net > 0
        ? context.wt('accounting.positive')
        : (net < 0 ? context.wt('accounting.negative') : context.wt('accounting.breakeven'));
    final muted = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6);
    return Column(mainAxisSize: MainAxisSize.min, children: [
      _netShell(
        color: color,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(context.wt('accounting.netProfit').toUpperCase(),
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 1.5, color: muted)),
          const SizedBox(height: 4),
          Text(formatAmount(net, symbol),
              textDirection: TextDirection.ltr,
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: color.shade700)),
          const SizedBox(height: 4),
          Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: muted)),
        ]),
      ),
      const SizedBox(height: 16),
      IntrinsicHeight(
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Column(children: [
            Text(context.wt('accounting.revenues').toUpperCase(),
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: muted)),
            Text(formatAmount(revenue, symbol),
                textDirection: TextDirection.ltr,
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.green.shade600)),
          ]),
          const VerticalDivider(width: 24),
          Column(children: [
            Text(context.wt('accounting.expenses').toUpperCase(),
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: muted)),
            Text(formatAmount(expenses, symbol),
                textDirection: TextDirection.ltr,
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.red.shade500)),
          ]),
        ]),
      ),
    ]);
  }

  Widget _branch(String type, List<_Node> roots, double total, String symbol) {
    final p = context.palette;
    final isRevenue = type == 'revenue';
    final addLabel = context.wt('accounting.addNode');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: Theme.of(context).dividerColor.withValues(alpha: 0.3))),
        ),
        child: Row(children: [
          Text(
            (isRevenue ? context.wt('accounting.revenues') : context.wt('accounting.expenses')).toUpperCase(),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, letterSpacing: 1),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              formatAmount(total, symbol),
              textDirection: TextDirection.ltr,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: isRevenue ? Colors.green.shade600 : Colors.red.shade500,
              ),
            ),
          ),
          const Spacer(),
          TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: p.accent,
              backgroundColor: p.accent.withValues(alpha: 0.1),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () => _addNode(null, type),
            icon: const Icon(Icons.add, size: 16),
            label: Text(addLabel, style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
        ]),
      ),
      for (final n in roots) _treeNode(n),
    ]);
  }

  Widget _treeNode(_Node n) {
    final id = _id(n['id'])!;
    final children = _childrenOf(n['id']);
    return _TreeNode(
      key: ValueKey('acc-node-$id'),
      node: n,
      childNodes: children,
      lang: _lang,
      api: _api,
      onUpdate: (u, [cb]) => _updateNode(id, u, cb),
      onDelete: () => _deleteNode(id),
      onAddChild: () => _addNode(id, '${n['node_type']}'),
      onCategorySelect: (cat) => _selectCategory(id, cat),
      childBuilder: _treeNode,
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════
// TREE NODE
// ═════════════════════════════════════════════════════════════════════════
class _TreeNode extends StatefulWidget {
  const _TreeNode({
    super.key,
    required this.node,
    required this.childNodes,
    required this.lang,
    required this.api,
    required this.onUpdate,
    required this.onDelete,
    required this.onAddChild,
    required this.onCategorySelect,
    required this.childBuilder,
  });

  final _Node node;
  final List<_Node> childNodes;
  final String lang;
  final ApiClient api;
  final void Function(Map<String, dynamic> updates, [void Function(bool ok)? cb]) onUpdate;
  final VoidCallback onDelete;
  final VoidCallback onAddChild;
  final void Function(Map<String, dynamic> cat) onCategorySelect;
  final Widget Function(_Node) childBuilder;

  @override
  State<_TreeNode> createState() => _TreeNodeState();
}

class _TreeNodeState extends State<_TreeNode> {
  late bool _expanded = widget.node['is_expanded'] == true;
  bool _dropdown = false;
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  List<Map<String, dynamic>> _results = [];
  bool _searchLoading = false;
  String? _saveStatus; // saving | saved | error
  Timer? _statusTimer;

  late final _unit = TextEditingController(text: _fmt(widget.node['unit_price']));
  late final _qty = TextEditingController(text: _fmt(widget.node['quantity']));
  late final _total = TextEditingController(text: _fmt(widget.node['total_amount']));
  final _unitFocus = FocusNode();
  final _qtyFocus = FocusNode();
  final _totalFocus = FocusNode();

  static String _fmt(dynamic v) {
    final d = _d(v);
    if (d == 0) return '';
    return d == d.roundToDouble() ? d.toInt().toString() : d.toString();
  }

  bool get _isRevenue => widget.node['node_type'] == 'revenue';

  String get _displayName {
    final cat = widget.lang == 'ar' ? widget.node['category_name_ar'] : widget.node['category_name_en'];
    if (cat != null && '$cat'.isNotEmpty) return '$cat';
    return '${widget.node['custom_name'] ?? ''}';
  }

  @override
  void didUpdateWidget(covariant _TreeNode old) {
    super.didUpdateWidget(old);
    void sync(TextEditingController c, FocusNode f, String key) {
      if (f.hasFocus) return;
      final want = _fmt(widget.node[key]);
      if (_fmt(parseNum(c.text) ?? 0) != want) c.text = want;
    }

    sync(_unit, _unitFocus, 'unit_price');
    sync(_qty, _qtyFocus, 'quantity');
    sync(_total, _totalFocus, 'total_amount');
  }

  @override
  void dispose() {
    _statusTimer?.cancel();
    _search.dispose();
    _searchFocus.dispose();
    _unit.dispose();
    _qty.dispose();
    _total.dispose();
    _unitFocus.dispose();
    _qtyFocus.dispose();
    _totalFocus.dispose();
    super.dispose();
  }

  Future<void> _searchCategories(String q) async {
    if (q.isEmpty) {
      setState(() => _results = []);
      return;
    }
    setState(() => _searchLoading = true);
    try {
      final res = await widget.api.get('/accounting/categories', query: {
        'q': q,
        'node_type': widget.node['node_type'],
        'lang': widget.lang,
      });
      if (!mounted || q != _search.text) return;
      setState(() => _results = res is List ? res.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : []);
    } catch (_) {
      if (mounted) setState(() => _results = []);
    } finally {
      if (mounted) setState(() => _searchLoading = false);
    }
  }

  void _onSearchInput(String v) {
    setState(() => _dropdown = true);
    Timer(const Duration(milliseconds: 300), () {
      if (mounted) _searchCategories(v);
    });
  }

  void _select(Map<String, dynamic> cat) {
    setState(() => _dropdown = false);
    _search.clear();
    widget.onCategorySelect(cat);
  }

  Future<void> _createCategory() async {
    final name = _search.text;
    try {
      final res = await widget.api.post('/accounting/categories', body: {
        'name_en': name,
        'name_ar': name,
        'node_type': widget.node['node_type'],
      });
      final id = res is Map ? res['id'] : null;
      if (id != null) {
        widget.onCategorySelect({'id': id, 'name_en': name, 'name_ar': name, 'node_type': widget.node['node_type']});
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() => _dropdown = false);
    _search.clear();
  }

  void _fieldChange(String field, String raw) {
    setState(() => _saveStatus = 'saving');
    final dynamic value = const {'total_amount', 'unit_price', 'quantity'}.contains(field)
        ? (parseNum(raw) ?? 0.0)
        : (raw.isEmpty ? null : raw);
    final updates = <String, dynamic>{field: value};
    if (field == 'unit_price') {
      updates['total_amount'] = (value as double) * _d(widget.node['quantity']);
    } else if (field == 'quantity') {
      updates['total_amount'] = _d(widget.node['unit_price']) * (value as double);
    }
    widget.onUpdate(updates, (ok) {
      if (!mounted) return;
      setState(() => _saveStatus = ok ? 'saved' : 'error');
      _statusTimer?.cancel();
      _statusTimer = Timer(const Duration(milliseconds: 1500), () {
        if (mounted) setState(() => _saveStatus = null);
      });
    });
  }

  Future<void> _confirmDelete() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(ctx.wt('accounting.deleteConfirm')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.wt('accounting.confirmNo'))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.wt('accounting.confirmYes')),
          ),
        ],
      ),
    );
    if (yes == true) widget.onDelete();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    final symbol = context.wt('accounting.currencySymbol');
    final hasChildren = widget.childNodes.isNotEmpty;
    final childSum = hasChildren ? widget.childNodes.fold<double>(0, (s, c) => s + _d(c['total_amount'])) : null;
    final lineColor = _isRevenue ? Colors.green : Colors.red;
    final name = _displayName;
    final showInput = name.isEmpty || _dropdown;

    Widget nameArea;
    if (!showInput) {
      nameArea = InkWell(
        onTap: () {
          setState(() => _dropdown = true);
          _search.text = name;
          Future.delayed(const Duration(milliseconds: 50), () {
            if (mounted) _searchFocus.requestFocus();
          });
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        ),
      );
    } else {
      nameArea = TextField(
        controller: _search,
        focusNode: _searchFocus,
        autofocus: name.isEmpty,
        onChanged: _onSearchInput,
        onTap: () {
          if (_search.text.isNotEmpty) setState(() => _dropdown = true);
        },
        decoration: InputDecoration(
          hintText: context.wt('accounting.categoryPlaceholder'),
          isDense: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
    }

    final dropdown = (!_dropdown)
        ? const SizedBox.shrink()
        : Container(
            margin: const EdgeInsets.only(top: 4),
            constraints: const BoxConstraints(maxHeight: 220),
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: scheme.outlineVariant),
              boxShadow: const [BoxShadow(blurRadius: 12, color: Colors.black26)],
            ),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.symmetric(vertical: 4),
              children: [
                if (_searchLoading)
                  const Padding(
                    padding: EdgeInsets.all(8),
                    child: Center(child: SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))),
                  ),
                for (final cat in _results)
                  InkWell(
                    onTap: () => _select(cat),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      child: Text('${widget.lang == 'ar' ? cat['name_ar'] : cat['name_en']}'),
                    ),
                  ),
                if (_search.text.isNotEmpty && _results.isEmpty && !_searchLoading)
                  InkWell(
                    onTap: _createCategory,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      child: Text(
                        '+ ${context.wt('accounting.addNewCategory').replaceAll('{name}', _search.text)}',
                        style: TextStyle(color: p.accent, fontWeight: FontWeight.w500),
                      ),
                    ),
                  ),
              ],
            ),
          );

    Widget? statusIcon;
    if (_saveStatus == 'saving') {
      statusIcon = const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.amber));
    } else if (_saveStatus == 'saved') {
      statusIcon = const Icon(Icons.check, size: 14, color: Colors.green);
    } else if (_saveStatus == 'error') {
      statusIcon = const Icon(Icons.error_outline, size: 14, color: Colors.red);
    }

    InputDecoration numDeco() => InputDecoration(
          hintText: '0',
          isDense: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        );
    Widget label(String text) => Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(text.toUpperCase(),
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: scheme.onSurface.withValues(alpha: 0.7))),
        );
    Widget numField(String key, TextEditingController c, FocusNode f) => TextField(
          controller: c,
          focusNode: f,
          textDirection: TextDirection.ltr,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: numDeco(),
          onChanged: (v) => _fieldChange(key, v),
        );

    final freq = widget.node['frequency'];
    final details = Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Divider(height: 1),
        const SizedBox(height: 12),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            label(context.wt('accounting.unitPrice')),
            numField('unit_price', _unit, _unitFocus),
          ])),
          const SizedBox(width: 8),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            label(context.wt('accounting.quantity')),
            numField('quantity', _qty, _qtyFocus),
          ])),
        ]),
        const SizedBox(height: 8),
        label(context.wt('accounting.frequency')),
        DropdownButtonFormField<String>(
          initialValue: (freq == null || '$freq'.isEmpty) ? '' : '$freq',
          isDense: true,
          decoration: InputDecoration(isDense: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(10))),
          items: [
            const DropdownMenuItem(value: '', child: Text('—')),
            for (final f in const ['daily', 'weekly', 'monthly', 'seasonally', 'yearly'])
              DropdownMenuItem(value: f, child: Text(context.wt('accounting.freq_$f'))),
          ],
          onChanged: (v) {
            // web sends `value || null`; the server skips nulls.
            _fieldChange('frequency', v ?? '');
          },
        ),
        if (!hasChildren) ...[
          const SizedBox(height: 8),
          label(context.wt('accounting.totalAmount')),
          numField('total_amount', _total, _totalFocus),
        ],
      ]),
    );

    final actionStyle = TextButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      minimumSize: const Size(0, 40),
      textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
    );

    final card = Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: BorderDirectional(
          start: BorderSide(color: lineColor, width: 3),
          top: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5)),
          end: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5)),
          bottom: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5)),
        ),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TapRegion(
          onTapOutside: (_) {
            if (_dropdown) setState(() => _dropdown = false);
          },
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: nameArea),
              const SizedBox(width: 8),
              Text(
                formatAmount(childSum ?? _d(widget.node['total_amount']), symbol),
                textDirection: TextDirection.ltr,
                style: TextStyle(fontWeight: FontWeight.bold, color: _isRevenue ? Colors.green.shade600 : Colors.red.shade500),
              ),
              if (statusIcon != null) ...[const SizedBox(width: 6), statusIcon],
            ]),
            dropdown,
          ]),
        ),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Wrap(spacing: 4, children: [
            TextButton.icon(
              style: actionStyle,
              onPressed: () {
                setState(() => _expanded = !_expanded);
                widget.onUpdate({'is_expanded': _expanded});
              },
              icon: Icon(_expanded ? Icons.expand_less : Icons.expand_more, size: 16),
              label: Text(context.l('Details', 'التفاصيل')),
            ),
            TextButton.icon(
              style: actionStyle.copyWith(foregroundColor: WidgetStatePropertyAll(p.accent)),
              onPressed: widget.onAddChild,
              icon: const Icon(Icons.add, size: 16),
              label: Text(context.l('Sub-item', 'بند فرعي')),
            ),
            IconButton(
              tooltip: context.wt('accounting.deleteNode'),
              onPressed: _confirmDelete,
              icon: const Icon(Icons.delete_outline, size: 18, color: Colors.red),
            ),
          ]),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          child: _expanded ? details : const SizedBox(width: double.infinity),
        ),
      ]),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        card,
        if (hasChildren)
          Container(
            margin: const EdgeInsetsDirectional.only(start: 10, top: 6),
            padding: const EdgeInsetsDirectional.only(start: 10),
            decoration: BoxDecoration(
              border: BorderDirectional(start: BorderSide(color: lineColor.withValues(alpha: 0.3), width: 2)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [for (final c in widget.childNodes) widget.childBuilder(c)],
            ),
          ),
      ]),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════
// AI ADVISOR SHEET
// ═════════════════════════════════════════════════════════════════════════
class _AdvisorSheet extends StatelessWidget {
  const _AdvisorSheet({required this.advisor, required this.hasNodes, required this.onAnalyze});

  final _Advisor advisor;
  final bool Function() hasNodes;
  final Future<void> Function() onAnalyze;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    final phone = MediaQuery.sizeOf(context).width < 1024;
    String opt(String key, String fallback) {
      final s = WebT.has('accounting.$key') ? context.wt('accounting.$key') : fallback;
      return phone ? s.replaceAll(RegExp(r'\s*\(.*\)\s*$'), '') : s;
    }

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
      child: ListenableBuilder(
        listenable: advisor,
        builder: (context, _) {
          final a = advisor;
          final nodesExist = hasNodes();
          return Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Icon(Icons.auto_awesome, size: 18, color: p.accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(context.wt('accounting.aiAdvisor'),
                        overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  ),
                  IconButton(
                    tooltip: context.l('Close', 'إغلاق'),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ]),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(value: 'short', label: Text(opt('aiShort', 'Short'), maxLines: 1)),
                      ButtonSegment(value: 'medium', label: Text(opt('aiMedium', 'Medium'), maxLines: 1)),
                      ButtonSegment(value: 'full', label: Text(opt('aiFull', 'Full'), maxLines: 1)),
                    ],
                    selected: {a.length},
                    onSelectionChanged: (s) => a.update(() => a.length = s.first),
                  ),
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: p.accent,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(44),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: (a.streaming || !nodesExist) ? null : onAnalyze,
                    icon: a.streaming
                        ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.auto_awesome, size: 14),
                    label: Text(a.streaming
                        ? (WebT.has('accounting.aiAnalyzing') ? context.wt('accounting.aiAnalyzing') : 'Analyzing...')
                        : (WebT.has('accounting.aiAnalyze') ? context.wt('accounting.aiAnalyze') : 'Analyze')),
                  ),
                ),
              ]),
            ),
            const Divider(height: 1),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: (a.response.isNotEmpty || a.thinking.isNotEmpty)
                    ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        if (a.isThinking || a.thinking.isNotEmpty)
                          Container(
                            margin: const EdgeInsets.only(bottom: 16),
                            decoration: BoxDecoration(
                              color: scheme.onSurface.withValues(alpha: 0.05),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: scheme.onSurface.withValues(alpha: 0.1)),
                            ),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                child: Row(children: [
                                  a.isThinking
                                      ? SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: p.accent))
                                      : Icon(Icons.check, size: 14, color: p.accent),
                                  const SizedBox(width: 8),
                                  Text(
                                    a.isThinking
                                        ? context.l('Thinking...', 'جاري التفكير...')
                                        : context.l('Thought process', 'خطوات التفكير'),
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                  ),
                                ]),
                              ),
                              const Divider(height: 1),
                              Padding(
                                padding: const EdgeInsets.all(16),
                                child: Text(
                                  a.thinking,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: scheme.onSurface.withValues(alpha: 0.8),
                                    fontFamily: context.isArabic ? null : 'monospace',
                                  ),
                                ),
                              ),
                            ]),
                          ),
                        if (a.response.isNotEmpty) MarkdownBody(data: a.response, selectable: true),
                        if (a.streaming && !a.isThinking)
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: Container(
                              width: 8,
                              height: 16,
                              margin: const EdgeInsets.only(top: 8),
                              decoration: BoxDecoration(color: p.accent, borderRadius: BorderRadius.circular(2)),
                            ),
                          ),
                      ])
                    : Padding(
                        padding: const EdgeInsets.symmetric(vertical: 32),
                        child: Opacity(
                          opacity: 0.4,
                          child: Column(children: [
                            Icon(Icons.auto_awesome, size: 32, color: p.accent),
                            const SizedBox(height: 12),
                            Text(
                              nodesExist ? context.wt('accounting.aiAdvisorDesc') : context.wt('accounting.aiEmpty'),
                              textAlign: TextAlign.center,
                            ),
                          ]),
                        ),
                      ),
              ),
            ),
          ]);
        },
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════
// REPORTS HISTORY
// ═════════════════════════════════════════════════════════════════════════
class _HistoryDialog extends StatelessWidget {
  const _HistoryDialog({required this.future});

  final Future<dynamic> future;

  String _when(BuildContext context, dynamic raw) {
    final d = DateTime.tryParse('${raw ?? ''}');
    if (d == null) return '${raw ?? ''}';
    final local = d.toLocal();
    if (context.isArabic) {
      final s = DateFormat('d/M/yyyy، h:mm:ss a', 'en').format(local);
      return s.replaceAll('AM', 'ص').replaceAll('PM', 'م');
    }
    return DateFormat('M/d/yyyy, h:mm:ss a', 'en').format(local);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    final title = context.l('Reports History', 'سجل التقارير');
    final yearLabel = WebT.has('accounting.yearLabel') ? context.wt('accounting.yearLabel') : context.l('Year', 'السنة');
    return Dialog(
      insetPadding: const EdgeInsets.all(8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 896, maxHeight: MediaQuery.sizeOf(context).height * 0.9),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            color: scheme.onSurface.withValues(alpha: 0.05),
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
            child: Row(children: [
              Icon(Icons.history, color: p.accent),
              const SizedBox(width: 8),
              Expanded(child: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
              IconButton(
                tooltip: context.l('Close', 'إغلاق'),
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close),
              ),
            ]),
          ),
          Flexible(
            child: FutureBuilder<dynamic>(
              future: future,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return SizedBox(height: 160, child: Center(child: CircularProgressIndicator(color: p.accent)));
                }
                final list = (snap.data is List) ? (snap.data as List).whereType<Map>().toList() : const <Map>[];
                if (list.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 16),
                    child: Text(
                      context.l('No previous reports found.', 'لم يتم العثور على تقارير سابقة.'),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: scheme.onSurface.withValues(alpha: 0.5)),
                    ),
                  );
                }
                return ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.all(12),
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 16),
                  itemBuilder: (context, i) {
                    final r = list[i];
                    return Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: scheme.surface.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Row(children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                            decoration: BoxDecoration(
                              color: scheme.onSurface.withValues(alpha: 0.06),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text('$yearLabel: ${r['fiscal_year']}',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                          ),
                          const Spacer(),
                          Text(_when(context, r['created_at']),
                              style: TextStyle(fontSize: 12, color: scheme.onSurface.withValues(alpha: 0.6))),
                        ]),
                        const Divider(height: 24),
                        MarkdownBody(data: '${r['report_content'] ?? ''}', selectable: true),
                      ]),
                    );
                  },
                );
              },
            ),
          ),
        ]),
      ),
    );
  }
}
