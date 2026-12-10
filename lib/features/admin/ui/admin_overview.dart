import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/localization/web_t.dart';
import '../data/admin_repository.dart';
import 'admin_common.dart';

/// Web `AdminOverview`: GET /admin/analytics → three stat cards + Refresh.
class AdminOverview extends StatefulWidget {
  const AdminOverview({super.key});

  @override
  State<AdminOverview> createState() => _AdminOverviewState();
}

class _AdminOverviewState extends State<AdminOverview> {
  Json _stats = const {'total_users': 0, 'revenue': 0, 'total_ai_runs': 0};
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    setState(() => _refreshing = true);
    try {
      final data = await context.read<AdminRepository>().analytics();
      if (mounted) setState(() => _stats = data);
    } catch (e) {
      debugPrint('admin analytics: $e');
    }
    if (mounted) setState(() => _refreshing = false);
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _fetch,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: AdminRefreshButton(
              onPressed: _fetch,
              busy: _refreshing,
              label: context.wt('admin.common.refresh'),
            ),
          ),
          const SizedBox(height: 12),
          _Stat(
            icon: Icons.people_outline,
            color: Colors.blue,
            label: context.wt('admin.overview.totalUsers'),
            value: '${_stats['total_users'] ?? ''}',
          ),
          const SizedBox(height: 12),
          _Stat(
            icon: Icons.description_outlined,
            color: Colors.green,
            label: context.wt('admin.overview.revenue'),
            value: '\$${_stats['revenue'] ?? ''}',
          ),
          const SizedBox(height: 12),
          _Stat(
            icon: Icons.show_chart,
            color: Colors.purple,
            label: context.wt('admin.overview.totalAiRuns'),
            value: '${_stats['total_ai_runs'] ?? ''}',
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
  });
  final IconData icon;
  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return AdminCard(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Icon(icon, size: 32, color: color),
          const SizedBox(height: 8),
          Text(label, style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
          Text(
            value,
            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }
}
