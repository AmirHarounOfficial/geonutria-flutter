import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/config/app_themes.dart';
import '../../../core/localization/web_t.dart';
import '../data/admin_repository.dart';
import 'admin_common.dart';
import 'admin_fleet.dart' show AdminDot, adminMarkerColor;

const _esriUrl =
    'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}';

const _types = ['Pump', 'Valve', 'LED', 'RGB', 'Fan', 'Other'];

/// The inline `A` dictionary of the web `AdminActuatorsView`.
class _A {
  _A(this.ar);
  final bool ar;
  String get title => ar ? 'وحدات التحكم في النظام' : 'System Actuators';
  String get register => ar ? 'تسجيل وحدة تحكم جديدة' : 'Register New Actuator';
  String get cancel => ar ? 'إلغاء' : 'Cancel';
  String get refresh => ar ? 'تحديث' : 'Refresh';
  String get confirmDelete =>
      ar ? 'متأكد إنك عايز تحذف وحدة التحكم دي؟' : 'Are you sure you want to delete this actuator?';
  String get pickUser =>
      ar ? 'اختر المستخدم المسؤول عن الجهاز.' : 'Please select an assigned user.';
  String get createFailed => ar ? 'تعذر إنشاء وحدة التحكم.' : 'Failed to create actuator';
  String get name => ar ? 'اسم وحدة التحكم' : 'Actuator Name';
  String get namePh => ar ? 'مثال: طلمبة الحقل الرئيسية' : 'e.g. Main Field Pump A';
  String get category => ar ? 'النوع' : 'Control Category';
  Map<String, String> get types => ar
      ? const {'Pump': 'طلمبة مياه', 'Valve': 'محبس', 'LED': 'إضاءة LED', 'RGB': 'إضاءة RGB', 'Fan': 'مروحة', 'Other': 'أخرى'}
      : const {'Pump': 'Water Pump', 'Valve': 'Valve', 'LED': 'LED Light', 'RGB': 'RGB Light', 'Fan': 'Fan', 'Other': 'Other'};
  String get pub => ar ? 'توبيك الأوامر (Publish)' : 'MQTT Publish Topic (Commands)';
  String get sub => ar ? 'توبيك الحالة (Subscribe)' : 'MQTT Subscribe Topic (Feedback)';
  String get assign => ar ? 'تخصيص لمستخدم' : 'Assign to User';
  String get selectUser => ar ? '-- اختر المستخدم --' : '-- Select User --';
  String get mapPicker => ar ? 'اختيار من الخريطة' : 'Map Picker';
  String get manual => ar ? 'إدخال يدوي' : 'Manual Entry';
  String get mapHint => ar ? 'اضغط على الخريطة لتحديد مكان الجهاز.' : "Click on the map to set the actuator's location.";
  String get lat => ar ? 'خط العرض' : 'Lat';
  String get lng => ar ? 'خط الطول' : 'Lng';
  String get notSet => ar ? 'غير محدد' : 'Not set';
  String get latFull => ar ? 'خط العرض' : 'Latitude';
  String get lngFull => ar ? 'خط الطول' : 'Longitude';
  String get locName => ar ? 'اسم المكان' : 'Location Name';
  String get locPh => ar ? 'مثال: القطاع أ' : 'e.g. Zone A';
  String get loading => ar ? 'جاري تحميل وحدات التحكم...' : 'Loading actuators...';
  String get empty => ar ? 'لا توجد وحدات تحكم بعد.' : 'No actuators found.';
  String get del => ar ? 'حذف' : 'Delete';
}

/// Web `AdminActuatorsView` (register + list + delete). Editing an existing
/// actuator (PUT /admin/actuators/{id}) is a mobile extra kept from the
/// previous app; it reuses the register form.
class AdminActuatorsView extends StatefulWidget {
  const AdminActuatorsView({super.key});

  @override
  State<AdminActuatorsView> createState() => _AdminActuatorsViewState();
}

class _AdminActuatorsViewState extends State<AdminActuatorsView> {
  List<Json> _actuators = const [];
  bool _loading = true;
  List<Json> _users = const [];
  bool _showForm = false;
  int? _editingId;

  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  String _type = 'Pump';
  final _pub = TextEditingController();
  final _sub = TextEditingController();
  String _userId = '';
  final _lat = TextEditingController();
  final _lng = TextEditingController();
  final _loc = TextEditingController();
  String _locationMode = 'map';
  bool _submitting = false;

  AdminRepository get _repo => context.read<AdminRepository>();

  @override
  void initState() {
    super.initState();
    _fetchActuators();
    _fetchUsers();
  }

  @override
  void dispose() {
    for (final c in [_name, _pub, _sub, _lat, _lng, _loc]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _fetchActuators() async {
    setState(() => _loading = true);
    try {
      final data = await _repo.actuators();
      if (mounted) setState(() => _actuators = data);
    } catch (e) {
      debugPrint('Failed to fetch actuators $e');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _fetchUsers() async {
    try {
      final data = await _repo.users();
      if (mounted) setState(() => _users = data);
    } catch (e) {
      debugPrint('Failed to fetch users $e');
    }
  }

  void _resetForm() {
    _name.clear();
    _type = 'Pump';
    _pub.clear();
    _sub.clear();
    _userId = '';
    _lat.clear();
    _lng.clear();
    _loc.clear();
    _editingId = null;
  }

  void _openEdit(Json a) {
    setState(() {
      _resetForm();
      _editingId = (a['id'] as num?)?.toInt();
      _name.text = '${a['device_name'] ?? ''}';
      _type = _types.contains(a['device_type']) ? '${a['device_type']}' : 'Other';
      _pub.text = '${a['mqtt_publish_topic'] ?? ''}';
      _sub.text = '${a['mqtt_subscribe_topic'] ?? ''}';
      final ids = a['assigned_user_ids'];
      _userId = (ids is List && ids.isNotEmpty) ? '${ids.first}' : '${a['user_id'] ?? ''}';
      _lat.text = a['latitude'] == null ? '' : '${a['latitude']}';
      _lng.text = a['longitude'] == null ? '' : '${a['longitude']}';
      _loc.text = '${a['installed_location'] ?? ''}';
      _showForm = true;
    });
  }

  Future<void> _delete(int id) async {
    final a = _A(context.isArabic);
    if (!await adminConfirm(context, a.confirmDelete)) return;
    try {
      await _repo.deleteActuator(id);
      if (mounted) setState(() => _actuators = _actuators.where((x) => x['id'] != id).toList());
    } catch (e) {
      debugPrint('Failed to delete actuator $e');
    }
  }

  Future<void> _submit() async {
    final a = _A(context.isArabic);
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_userId.isEmpty) {
      await adminAlert(context, a.pickUser);
      return;
    }
    setState(() => _submitting = true);
    try {
      final payload = <String, dynamic>{
        'admin_id': _repo.adminId,
        'device_name': _name.text,
        'device_type': _type,
        'mqtt_publish_topic': _pub.text,
        'mqtt_subscribe_topic': _sub.text,
        'user_ids': [jsParseIntOrNull(_userId)],
        'latitude': _lat.text.isNotEmpty ? jsParseFloat(_lat.text) : null,
        'longitude': _lng.text.isNotEmpty ? jsParseFloat(_lng.text) : null,
        'installed_location': _loc.text,
      };
      final editId = _editingId;
      final res = editId != null
          ? await _repo.updateActuator(editId, payload)
          : await _repo.createActuator(payload);
      if (res['status'] == 'success' && mounted) {
        if (editId != null) {
          _fetchActuators();
        } else {
          setState(() => _actuators = [
                {
                  'id': res['actuator_id'],
                  ...payload,
                  'assigned_user_ids': payload['user_ids'],
                },
                ..._actuators,
              ]);
        }
        setState(() {
          _showForm = false;
          _resetForm();
        });
      }
    } catch (e) {
      if (mounted) {
        final m = e.toString();
        await adminAlert(context, m.isNotEmpty ? m : a.createFailed);
      }
    }
    if (mounted) setState(() => _submitting = false);
  }

  @override
  Widget build(BuildContext context) {
    final a = _A(context.isArabic);
    final p = context.palette;
    return RefreshIndicator(
      onRefresh: _fetchActuators,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(a.title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: p.leaf),
                  onPressed: () => setState(() {
                    if (_showForm) _resetForm();
                    _showForm = !_showForm;
                  }),
                  icon: Icon(_showForm ? Icons.close : Icons.add, size: 16),
                  label: Text(_showForm ? a.cancel : a.register),
                ),
              ),
              const SizedBox(width: 8),
              AdminRefreshButton(onPressed: _fetchActuators, busy: _loading, label: a.refresh),
            ],
          ),
          const SizedBox(height: 12),
          if (_showForm) ...[_form(a), const SizedBox(height: 16)],
          if (_loading)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Center(child: Text(a.loading)),
            )
          else if (_actuators.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Center(child: Text(a.empty)),
            )
          else
            for (final act in _actuators) _tile(a, act),
        ],
      ),
    );
  }

  Widget _tile(_A a, Json act) {
    final cs = Theme.of(context).colorScheme;
    final p = context.palette;
    final id = (act['id'] as num?)?.toInt();
    final lat = act['latitude'];
    final lng = act['longitude'];
    final hasLoc = lat != null && lng != null && lat != 0 && lng != 0 && lat != '' && lng != '';
    final users = act['assigned_user_ids'];
    Widget kv(String k, Widget v) => Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 110,
                child: Text(k, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
              ),
              Expanded(child: v),
            ],
          ),
        );
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('#${act['id']}', style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${act['device_name'] ?? ''}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: p.leaf.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    a.types['${act['device_type']}'] ?? '${act['device_type'] ?? ''}',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.leaf),
                  ),
                ),
              ],
            ),
            kv(
              context.wt('admin.actuators.table.pubTopic'),
              Text(
                '${(act['mqtt_publish_topic'] ?? '').toString().isEmpty ? '-' : act['mqtt_publish_topic']}',
                textDirection: TextDirection.ltr,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
              ),
            ),
            kv(
              context.wt('admin.actuators.table.location'),
              hasLoc
                  ? Row(
                      children: [
                        Icon(Icons.place_outlined, size: 12, color: cs.onSurfaceVariant),
                        const SizedBox(width: 4),
                        Text('$lat, $lng', textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 11)),
                      ],
                    )
                  : const Text('-'),
            ),
            kv(
              context.wt('admin.actuators.table.users'),
              Text(users is List ? users.join(', ') : '', style: const TextStyle(fontSize: 12)),
            ),
            if (id != null)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: context.wt('admin.common.edit'),
                      onPressed: () => _openEdit(act),
                      icon: const Icon(Icons.edit_outlined),
                    ),
                    IconButton(
                      tooltip: a.del,
                      onPressed: () => _delete(id),
                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _form(_A a) {
    final cs = Theme.of(context).colorScheme;
    final p = context.palette;
    final latV = jsParseFloat(_lat.text);
    final lngV = jsParseFloat(_lng.text);
    final userIds = {for (final u in _users) '${u['id']}'};
    return AdminCard(
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _editingId != null ? '${context.wt('admin.common.edit')} #$_editingId' : a.register,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            AdminLabel(a.name),
            TextFormField(
              controller: _name,
              decoration: InputDecoration(
                isDense: true,
                hintText: a.namePh,
                border: const OutlineInputBorder(),
              ),
              // HTML `required`.
              validator: (v) => (v == null || v.isEmpty)
                  ? context.l('Please fill out this field.', 'يرجى ملء هذا الحقل.')
                  : null,
            ),
            const SizedBox(height: 12),
            AdminLabel(a.category),
            DropdownButtonFormField<String>(
              key: ValueKey('type-$_type'),
              initialValue: _type,
              isExpanded: true,
              decoration: const InputDecoration(isDense: true, border: OutlineInputBorder()),
              items: [
                for (final t in _types) DropdownMenuItem(value: t, child: Text(a.types[t]!)),
              ],
              onChanged: (v) => setState(() => _type = v ?? 'Pump'),
            ),
            const SizedBox(height: 12),
            AdminField(label: a.pub, controller: _pub, hint: 'farm/pump_a/cmd', monospace: true, textDirection: TextDirection.ltr),
            const SizedBox(height: 12),
            AdminField(label: a.sub, controller: _sub, hint: 'farm/pump_a/state', monospace: true, textDirection: TextDirection.ltr),
            const SizedBox(height: 12),
            AdminLabel(a.assign),
            DropdownButtonFormField<String>(
              key: ValueKey('user-$_userId-${_users.length}'),
              initialValue: userIds.contains(_userId) ? _userId : '',
              isExpanded: true,
              decoration: const InputDecoration(isDense: true, border: OutlineInputBorder()),
              items: [
                DropdownMenuItem(value: '', child: Text(a.selectUser)),
                for (final u in _users)
                  DropdownMenuItem(
                    value: '${u['id']}',
                    child: Text(
                      '${u['name']} (${u['email']}) - ID: ${u['id']}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (v) => setState(() => _userId = v ?? ''),
            ),
            const SizedBox(height: 16),
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: cs.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SegmentedButton<String>(
                    segments: [
                      ButtonSegment(value: 'map', label: Text(a.mapPicker)),
                      ButtonSegment(value: 'manual', label: Text(a.manual)),
                    ],
                    selected: {_locationMode},
                    showSelectedIcon: false,
                    onSelectionChanged: (s) => setState(() => _locationMode = s.first),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: _locationMode == 'map'
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(a.mapHint, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                              const SizedBox(height: 8),
                              SizedBox(
                                height: 250,
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: FlutterMap(
                                    options: MapOptions(
                                      initialCenter: const LatLng(26.8206, 30.8025),
                                      initialZoom: 6,
                                      onTap: (_, ll) => setState(() {
                                        _lat.text = '${ll.latitude}';
                                        _lng.text = '${ll.longitude}';
                                      }),
                                    ),
                                    children: [
                                      TileLayer(
                                        urlTemplate: _esriUrl,
                                        userAgentPackageName: 'ai.geonutria.app',
                                        maxZoom: 19,
                                      ),
                                      if (latV != null && lngV != null)
                                        MarkerLayer(markers: [
                                          Marker(
                                            point: LatLng(latV, lngV),
                                            width: 16,
                                            height: 16,
                                            child: AdminDot(color: adminMarkerColor(1)),
                                          ),
                                        ]),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 16,
                                children: [
                                  Text('${a.lat}: ${_lat.text.isEmpty ? a.notSet : _lat.text}', style: const TextStyle(fontSize: 12)),
                                  Text('${a.lng}: ${_lng.text.isEmpty ? a.notSet : _lng.text}', style: const TextStyle(fontSize: 12)),
                                ],
                              ),
                            ],
                          )
                        : Column(
                            children: [
                              AdminField(
                                label: a.latFull,
                                controller: _lat,
                                hint: 'e.g. 30.0444',
                                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                                textDirection: TextDirection.ltr,
                              ),
                              const SizedBox(height: 12),
                              AdminField(
                                label: a.lngFull,
                                controller: _lng,
                                hint: 'e.g. 31.2357',
                                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                                textDirection: TextDirection.ltr,
                              ),
                              const SizedBox(height: 12),
                              AdminField(label: a.locName, controller: _loc, hint: a.locPh),
                            ],
                          ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: p.leaf),
                onPressed: _submitting ? null : _submit,
                icon: _submitting
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const SizedBox.shrink(),
                label: Text(context.wt('admin.common.save')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
