import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/config/app_themes.dart';
import '../../core/localization/web_t.dart';
import '../../core/network/api_client.dart';
import '../../core/network/app_events.dart';

/// Port of web `components/NotificationBell.js`.
///
/// `GET /notifications?limit=25` every 45 s and when the app returns to the
/// foreground; preferences, mark read / read all; tapping an item follows its
/// `data.url` (`support=1` / `panel=support` opens support, `tab=` switches tab).
/// Browser web-push (VAPID) has no equivalent in the native app, so the push
/// toggle shows the web's "unsupported" message.
class NotificationsCubit extends Cubit<NotificationsState> {
  NotificationsCubit(this._api) : super(const NotificationsState());

  final ApiClient _api;
  Timer? _timer;

  void start() {
    load();
    _timer ??= Timer.periodic(const Duration(seconds: 45), (_) => load());
  }

  Future<void> load() async {
    try {
      final res = await _api.get('/notifications', query: {'limit': 25});
      if (res is! Map) return;
      final items = (res['items'] is List)
          ? (res['items'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
          : <Map<String, dynamic>>[];
      emit(state.copyWith(items: items, unread: (res['unread'] as num?)?.toInt() ?? 0));
    } catch (_) {
      // Offline — keep the last list.
    }
  }

  Future<void> loadPrefs() async {
    try {
      final res = await _api.get('/notifications/prefs');
      if (res is Map) {
        emit(state.copyWith(
          sensorAlerts: res['sensor_alerts'] != false,
          automationEvents: res['automation_events'] != false,
        ));
      }
    } catch (_) {}
  }

  /// Optimistic; reverts on error.
  Future<void> setPref({bool? sensorAlerts, bool? automationEvents}) async {
    final before = state;
    final next = state.copyWith(sensorAlerts: sensorAlerts, automationEvents: automationEvents);
    emit(next);
    try {
      await _api.put('/notifications/prefs', body: {
        'sensor_alerts': next.sensorAlerts,
        'automation_events': next.automationEvents,
      });
    } catch (_) {
      emit(before);
    }
  }

  void markRead(Map<String, dynamic> item) {
    if (item['is_read'] == true) return;
    final id = item['id'];
    final items = [
      for (final i in state.items) i['id'] == id ? {...i, 'is_read': true} : i,
    ];
    emit(state.copyWith(items: items, unread: (state.unread - 1).clamp(0, 1 << 30)));
    _api.post('/notifications/$id/read').catchError((_) => null);
  }

  Future<void> readAll() async {
    try {
      await _api.post('/notifications/read-all');
      emit(state.copyWith(
        items: [for (final i in state.items) {...i, 'is_read': true}],
        unread: 0,
      ));
    } catch (_) {}
  }

  @override
  Future<void> close() {
    _timer?.cancel();
    return super.close();
  }
}

class NotificationsState {
  const NotificationsState({
    this.items = const [],
    this.unread = 0,
    this.sensorAlerts = true,
    this.automationEvents = true,
  });

  final List<Map<String, dynamic>> items;
  final int unread;
  final bool sensorAlerts;
  final bool automationEvents;

  NotificationsState copyWith({
    List<Map<String, dynamic>>? items,
    int? unread,
    bool? sensorAlerts,
    bool? automationEvents,
  }) => NotificationsState(
    items: items ?? this.items,
    unread: unread ?? this.unread,
    sensorAlerts: sensorAlerts ?? this.sensorAlerts,
    automationEvents: automationEvents ?? this.automationEvents,
  );
}

class NotificationBell extends StatelessWidget {
  const NotificationBell({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<NotificationsCubit, NotificationsState>(
      buildWhen: (a, b) => a.unread != b.unread,
      builder: (context, st) {
        return IconButton(
          tooltip: context.l('Notifications', 'الإشعارات'),
          onPressed: () => _openPanel(context),
          icon: Badge(
            isLabelVisible: st.unread > 0,
            label: Text(st.unread > 99 ? '99+' : '${st.unread}'),
            child: Icon(st.unread > 0 ? Icons.notifications_active_outlined : Icons.notifications_none),
          ),
        );
      },
    );
  }

  void _openPanel(BuildContext context) {
    final cubit = context.read<NotificationsCubit>()..loadPrefs();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => BlocProvider.value(value: cubit, child: const _NotificationsPanel()),
    );
  }
}

class _NotificationsPanel extends StatelessWidget {
  const _NotificationsPanel();

  static String timeAgo(String? iso, bool ar) {
    if (iso == null || iso.isEmpty) return '';
    final t = DateTime.tryParse(iso);
    if (t == null) return '';
    final s = DateTime.now().difference(t.toLocal()).inSeconds.clamp(0, 1 << 31);
    if (s < 60) return ar ? 'الآن' : 'now';
    if (s < 3600) return ar ? 'منذ ${s ~/ 60} د' : '${s ~/ 60}m ago';
    if (s < 86400) return ar ? 'منذ ${s ~/ 3600} س' : '${s ~/ 3600}h ago';
    final d = t.toLocal();
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
  }

  void _open(BuildContext context, Map<String, dynamic> item) {
    context.read<NotificationsCubit>().markRead(item);
    final data = item['data'] is Map ? Map<String, dynamic>.from(item['data']) : const <String, dynamic>{};
    final url = '${data['url'] ?? ''}';
    if (url.isEmpty) return;
    final uri = Uri.tryParse(url.startsWith('http') ? url : 'https://x.local${url.startsWith('/') ? '' : '/'}$url');
    final q = uri?.queryParameters ?? const {};
    Navigator.of(context).pop();
    if (q['support'] == '1' || q['panel'] == 'support') {
      final uid = int.tryParse('${data['user_id'] ?? ''}');
      AppEvents.emit(OpenSupport(userId: uid));
    } else if ((q['tab'] ?? '').isNotEmpty) {
      AppEvents.emit(NavigateTab(q['tab']!));
    }
  }

  @override
  Widget build(BuildContext context) {
    final ar = context.isArabic;
    final p = context.palette;
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.8,
      child: BlocBuilder<NotificationsCubit, NotificationsState>(
        builder: (context, st) {
          final cubit = context.read<NotificationsCubit>();
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(context.l('Notifications', 'الإشعارات'),
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                    ),
                    if (st.unread > 0)
                      TextButton.icon(
                        onPressed: cubit.readAll,
                        icon: const Icon(Icons.done_all, size: 18),
                        label: Text(context.l('Mark all read', 'تعليم الكل كمقروء')),
                      ),
                  ],
                ),
              ),
              SwitchListTile(
                dense: true,
                value: st.sensorAlerts,
                onChanged: (v) => cubit.setPref(sensorAlerts: v),
                title: Text(context.l('Sensor alerts', 'تنبيهات الحساسات')),
              ),
              SwitchListTile(
                dense: true,
                value: st.automationEvents,
                onChanged: (v) => cubit.setPref(automationEvents: v),
                title: Text(context.l('Automation on/off', 'تشغيل/إيقاف الأتمتة')),
              ),
              ListTile(
                dense: true,
                leading: const Icon(Icons.smartphone),
                title: Text(
                  context.l('This browser does not support push alerts.', 'هذا المتصفح لا يدعم التنبيهات.'),
                  style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: st.items.isEmpty
                    ? Center(child: Text(context.l('No notifications yet.', 'لا توجد إشعارات بعد.')))
                    : RefreshIndicator(
                        onRefresh: cubit.load,
                        child: ListView.separated(
                          itemCount: st.items.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (context, i) {
                            final n = st.items[i];
                            final sev = '${n['severity'] ?? 'info'}';
                            final (IconData icon, Color color) = n['category'] == 'automation'
                                ? (Icons.bolt, p.accent)
                                : switch (sev) {
                                    'warning' => (Icons.warning_amber_rounded, const Color(0xFFF59E0B)),
                                    'critical' => (Icons.warning_amber_rounded, const Color(0xFFE11D48)),
                                    'success' => (Icons.check_circle_outline, const Color(0xFF10B981)),
                                    _ => (Icons.info_outline, const Color(0xFF3B82F6)),
                                  };
                            final unread = n['is_read'] != true;
                            final title = '${(ar ? n['title_ar'] : n['title_en']) ?? n['title_en'] ?? n['title_ar'] ?? ''}';
                            final body = '${(ar ? n['body_ar'] : n['body_en']) ?? n['body_en'] ?? n['body_ar'] ?? ''}';
                            return ListTile(
                              onTap: () => _open(context, n),
                              leading: CircleAvatar(
                                backgroundColor: color.withValues(alpha: 0.15),
                                child: Icon(icon, color: color, size: 20),
                              ),
                              title: Text(title,
                                  style: TextStyle(fontWeight: unread ? FontWeight.w800 : FontWeight.w500)),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (body.isNotEmpty) Text(body),
                                  Text(timeAgo('${n['created_at'] ?? ''}', ar),
                                      style: const TextStyle(fontSize: 11)),
                                ],
                              ),
                              trailing: unread
                                  ? Container(
                                      width: 8,
                                      height: 8,
                                      decoration: BoxDecoration(color: p.accent, shape: BoxShape.circle),
                                    )
                                  : null,
                            );
                          },
                        ),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}
