import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/config/app_themes.dart';
import '../../../core/localization/web_t.dart';
import '../../../core/network/api_client.dart';
import '../data/admin_repository.dart';
import 'admin_actuators.dart';
import 'admin_approvals.dart';
import 'admin_content.dart';
import 'admin_fleet.dart';
import 'admin_overview.dart';
import 'admin_users.dart';

/// Web `AdminDashboardView`: the admin command center with its 8 sub-tabs.
class AdminScreen extends StatelessWidget {
  const AdminScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return RepositoryProvider(
      create: (ctx) => AdminRepository(ctx.read<ApiClient>()),
      child: const _AdminView(),
    );
  }
}

class _AdminTab {
  const _AdminTab(this.key, this.icon, this.fallback);
  final String key;
  final IconData icon;
  final String fallback;
}

/// `ADMIN_TABS` (same order).
const _tabs = [
  _AdminTab('overview', Icons.show_chart, 'Overview'),
  _AdminTab('users', Icons.people_outline, 'User Management'),
  _AdminTab('iot', Icons.map_outlined, 'Device Fleet'),
  _AdminTab('actuators', Icons.bolt, 'Actuators'),
  _AdminTab('approvals', Icons.description_outlined, 'Billing Approvals'),
  _AdminTab('tutorials', Icons.play_circle_outline, 'Tutorials'),
  _AdminTab('sponsored', Icons.campaign_outlined, 'Sponsored products'),
  _AdminTab('aiSettings', Icons.auto_awesome, 'AI & payments'),
];

class _AdminView extends StatefulWidget {
  const _AdminView();

  @override
  State<_AdminView> createState() => _AdminViewState();
}

class _AdminViewState extends State<_AdminView> {
  String _subTab = 'overview';

  Widget _body() {
    // Each sub-view mounts fresh when selected, as on the web.
    switch (_subTab) {
      case 'users':
        return const AdminUsersDirectory(key: ValueKey('users'));
      case 'approvals':
        return const AdminApprovalsView(key: ValueKey('approvals'));
      case 'iot':
        return const AdminFleetView(key: ValueKey('iot'));
      case 'actuators':
        return const AdminActuatorsView(key: ValueKey('actuators'));
      case 'tutorials':
        return const TutorialsManager(key: ValueKey('tutorials'));
      case 'sponsored':
        return const SponsoredManager(key: ValueKey('sponsored'));
      case 'aiSettings':
        return const AISettingsPanel(key: ValueKey('aiSettings'));
      case 'overview':
      default:
        return const AdminOverview(key: ValueKey('overview'));
    }
  }

  String _tabLabel(BuildContext context, _AdminTab t) {
    final path = 'admin.tabs.${t.key}';
    return WebT.has(path) ? context.wt(path) : t.fallback;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final p = context.palette;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.wt('admin.commandCenter'),
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: p.leaf,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  context.wt('admin.commandCenterDesc'),
                  style: TextStyle(
                    fontSize: 13,
                    color: cs.onSurface.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              children: [
                for (final t in _tabs)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: ChoiceChip(
                      avatar: Icon(
                        t.icon,
                        size: 18,
                        color: _subTab == t.key ? p.accent : cs.onSurfaceVariant,
                      ),
                      label: Text(_tabLabel(context, t)),
                      selected: _subTab == t.key,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _subTab = t.key),
                      labelStyle: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: _subTab == t.key ? cs.onSurface : cs.onSurfaceVariant,
                      ),
                      selectedColor: p.accentSoft,
                    ),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(child: _body()),
        ],
      ),
    );
  }
}
