import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/config/app_themes.dart';
import '../../../core/context/farm_context.dart';
import '../../../core/localization/web_t.dart';
import '../../../core/network/api_client.dart';
import '../../../core/validation/validation_rules.dart';
import '../../../core/widgets/map_location_picker.dart';
import '../bloc/profile_cubit.dart';
import '../data/profile_models.dart';
import '../data/profile_repository.dart';
import 'profile_strings.dart';
import 'profile_widgets.dart';

const _defaultLat = 30.0444;
const _defaultLng = 31.2357;
const _healthValues = ['Healthy', 'Stress Detected', 'Diseased'];

/// "Farms & assets" sub-tab: Farms → Crops → Trees (stacked below 1280 px).
class AssetsView extends StatefulWidget {
  const AssetsView({super.key});

  @override
  State<AssetsView> createState() => _AssetsViewState();
}

class _AssetsViewState extends State<AssetsView> {
  final _cropsHead = GlobalKey();
  final _treesHead = GlobalKey();
  bool _stacked = true;

  int? _contextFarmId;
  Map<String, dynamic> _draft = {};
  ProfileNotice? _contextNotice;

  /// Stacked lists: bring the next list into view.
  void _reveal(GlobalKey key) {
    if (!_stacked) return;
    Future.delayed(const Duration(milliseconds: 80), () {
      final ctx = key.currentContext;
      if (ctx != null && ctx.mounted) {
        Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 300));
      }
    });
  }

  void _openFarmContext(Farm farm) {
    setState(() {
      _contextNotice = null;
      if (_contextFarmId == farm.id) {
        _contextFarmId = null;
        return;
      }
      _contextFarmId = farm.id;
      _draft = Map<String, dynamic>.from(farm.context);
    });
  }

  Future<void> _saveFarmContext(int farmId) async {
    final pt = context.pt;
    try {
      await context.read<ProfileCubit>().saveFarmContext(farmId, _draft);
      if (mounted) setState(() => _contextNotice = ProfileNotice.ok(pt.saved));
    } catch (e) {
      if (mounted) setState(() => _contextNotice = ProfileNotice.err(errorMessage(e, pt.error)));
    }
  }

  /// Runs an asset action; errors become an alert (web `alert(e.message || L.error)`).
  Future<bool> _run(Future<void> Function() action) async {
    try {
      await action();
      return true;
    } catch (e) {
      if (mounted) await showAlert(context, e);
      return false;
    }
  }

  Future<void> _delete(String type, int id) async {
    final pt = context.pt;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text('${pt.confirmDelete} (${pt.entity(type)})'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(pt.cancel)),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: Text(pt.remove),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    if (type == 'Farm' && _contextFarmId == id) setState(() => _contextFarmId = null);
    await _run(() => context.read<ProfileCubit>().deleteEntity(type, id));
  }

  void _openMedia(String type, int id) {
    final cubit = context.read<ProfileCubit>();
    cubit.openMedia(type, id);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => BlocProvider.value(value: cubit, child: const _MediaSheet()),
    ).whenComplete(cubit.closeMedia);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<ProfileCubit>().state;
    return LayoutBuilder(
      builder: (context, c) {
        _stacked = c.maxWidth < 1280;
        final columns = [
          _column(
            context,
            header: _header(context, Icons.place_outlined, context.pt.myFarms),
            enabled: true,
            children: _farmChildren(context, s),
          ),
          _column(
            context,
            header: _header(
              context,
              Icons.grass_outlined,
              s.selectedFarm != null
                  ? '${context.pt.cropsIn} ${s.selectedFarm!.farmName.isNotEmpty ? s.selectedFarm!.farmName : context.pt.unnamed}'
                  : context.pt.crops,
              key: _cropsHead,
            ),
            enabled: s.selectedFarm != null,
            children: _cropChildren(context, s),
          ),
          _column(
            context,
            header: _header(
              context,
              Icons.eco_outlined,
              s.selectedCrop != null ? '${context.pt.treesIn} ${s.selectedCrop!.cropName}' : context.pt.trees,
              key: _treesHead,
            ),
            enabled: s.selectedCrop != null,
            children: _treeChildren(context, s),
          ),
        ];
        if (_stacked) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
            children: [
              for (final col in columns) ...[col, const SizedBox(height: 16)],
            ],
          );
        }
        return SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: SizedBox(
            height: 800,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < columns.length; i++) ...[
                  if (i > 0) const SizedBox(width: 24),
                  Expanded(child: columns[i]),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _header(BuildContext context, IconData icon, String title, {Key? key}) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      key: key,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.onSurface.withValues(alpha: 0.05),
        border: Border(bottom: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5))),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: context.palette.accent),
          const SizedBox(width: 8),
          Expanded(
            child: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
          ),
        ],
      ),
    );
  }

  Widget _column(
    BuildContext context, {
    required Widget header,
    required bool enabled,
    required List<Widget> children,
  }) {
    final body = <Widget>[
      for (var i = 0; i < children.length; i++) ...[
        if (i > 0) const SizedBox(height: 12),
        children[i],
      ],
    ];
    final card = Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          header,
          if (_stacked)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: body),
            )
          else
            Expanded(
              child: ListView(padding: const EdgeInsets.all(16), children: body),
            ),
        ],
      ),
    );
    return IgnorePointer(
      ignoring: !enabled,
      child: AnimatedOpacity(
        opacity: enabled ? 1 : 0.5,
        duration: const Duration(milliseconds: 200),
        child: card,
      ),
    );
  }

  // ── Farms ────────────────────────────────────────────────────────────────

  List<Widget> _farmChildren(BuildContext context, ProfileState s) {
    final pt = context.pt;
    final cubit = context.read<ProfileCubit>();
    return [
      for (final farm in s.farms)
        _EntityTile(
          selected: s.selectedFarm?.id == farm.id,
          onTap: () {
            cubit.selectFarm(farm);
            _reveal(_cropsHead);
          },
          wrapActions: true,
          title: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  farm.farmName.isNotEmpty ? farm.farmName : pt.unnamed,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              if (s.defaultFarmId == farm.id) ...[
                const SizedBox(width: 6),
                Icon(Icons.star, size: 14, color: context.palette.accent, semanticLabel: pt.defaultFarm),
              ],
            ],
          ),
          lines: [farm.address, '${fmtValue(farm.totalArea)} ${pt.feddan}'],
          actions: [
            _ActionIcon(
              icon: Icons.tune,
              tooltip: pt.farmContext,
              color: _contextFarmId == farm.id ? context.palette.accent : context.palette.leaf,
              onPressed: () => _openFarmContext(farm),
            ),
            if (s.defaultFarmId != farm.id)
              _ActionIcon(
                icon: Icons.star_border,
                tooltip: pt.makeDefault,
                color: Colors.grey,
                onPressed: () => _run(() => cubit.makeDefaultFarm(farm.id)),
              ),
            _ActionIcon(
              icon: Icons.image_outlined,
              tooltip: pt.gallery,
              color: Colors.blue,
              onPressed: () => _openMedia('Farm', farm.id),
            ),
            _ActionIcon(
              icon: Icons.delete_outline,
              tooltip: pt.remove,
              color: Colors.red,
              onPressed: () => _delete('Farm', farm.id),
            ),
          ],
          footer: _contextFarmId == farm.id
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Divider(height: 24),
                    Text(pt.farmContext, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    FarmContextFields(
                      key: ValueKey('ctx-${farm.id}'),
                      value: _draft,
                      onChanged: (v) => setState(() => _draft = v),
                    ),
                    if (_contextNotice != null) ...[
                      const SizedBox(height: 12),
                      NoticeBox(_contextNotice),
                    ],
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () => _saveFarmContext(farm.id),
                      style: FilledButton.styleFrom(
                        backgroundColor: context.palette.leaf,
                        foregroundColor: Colors.white,
                      ),
                      child: Text(pt.saveContext),
                    ),
                  ],
                )
              : null,
        ),
      const SizedBox(height: 12),
      _AddFarmForm(onSubmit: (body) => _run(() => cubit.createFarm(body))),
    ];
  }

  // ── Crops ────────────────────────────────────────────────────────────────

  List<Widget> _cropChildren(BuildContext context, ProfileState s) {
    final pt = context.pt;
    final cubit = context.read<ProfileCubit>();
    return [
      if (s.selectedFarm == null)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Text(pt.pickFarm, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14)),
        ),
      for (final crop in s.crops)
        _EntityTile(
          selected: s.selectedCrop?.id == crop.id,
          onTap: () {
            cubit.selectCrop(crop);
            _reveal(_treesHead);
          },
          title: Text(crop.cropName, style: const TextStyle(fontWeight: FontWeight.bold)),
          lines: [
            '${pt.plantedArea}: ${fmtValue(crop.plantedArea)} | ${pt.category}: ${crop.cropCategory}',
            '${pt.yieldCap}: ${fmtValue(crop.yieldCapacity)} | ${pt.age}: ${fmtValue(crop.age)} | '
                '${pt.health}: ${pt.healthLabel(crop.healthStatus)}',
          ],
          actions: [
            _ActionIcon(
              icon: Icons.image_outlined,
              tooltip: pt.gallery,
              color: Colors.blue,
              onPressed: () => _openMedia('Crop', crop.id),
            ),
            _ActionIcon(
              icon: Icons.delete_outline,
              tooltip: pt.remove,
              color: Colors.red,
              onPressed: () => _delete('Crop', crop.id),
            ),
          ],
        ),
      if (s.selectedFarm != null) ...[
        const SizedBox(height: 12),
        _AddCropForm(
          key: ValueKey('crop-form-${s.selectedFarm!.id}'),
          onSubmit: (body) => _run(() => cubit.createCrop(body)),
        ),
      ],
    ];
  }

  // ── Trees ────────────────────────────────────────────────────────────────

  List<Widget> _treeChildren(BuildContext context, ProfileState s) {
    final pt = context.pt;
    final cubit = context.read<ProfileCubit>();
    return [
      if (s.selectedCrop == null)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Text(pt.pickCrop, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14)),
        ),
      for (final tree in s.trees)
        _EntityTile(
          selected: false,
          title: Text(
            '${tree.treeName} (${tree.treeCode})',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          lines: [
            '\u2066${fmtValue(tree.latitude)}, ${fmtValue(tree.longitude)}\u2069',
            '${pt.yieldCap}: ${fmtValue(tree.yieldCapacity)} | ${pt.age}: ${fmtValue(tree.age)} | '
                '${pt.health}: ${pt.healthLabel(tree.healthStatus)}',
          ],
          actions: [
            _ActionIcon(
              icon: Icons.image_outlined,
              tooltip: pt.gallery,
              color: Colors.blue,
              onPressed: () => _openMedia('Tree', tree.id),
            ),
            _ActionIcon(
              icon: Icons.delete_outline,
              tooltip: pt.remove,
              color: Colors.red,
              onPressed: () => _delete('Tree', tree.id),
            ),
          ],
        ),
      if (s.selectedCrop != null) ...[
        const SizedBox(height: 12),
        _AddTreeForm(
          key: ValueKey('tree-form-${s.selectedCrop!.id}'),
          onSubmit: (body) => _run(() => cubit.createTree(body)),
        ),
      ],
    ];
  }
}

class _ActionIcon extends StatelessWidget {
  const _ActionIcon({
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final bg = color == Colors.red
        ? Colors.red.withValues(alpha: 0.1)
        : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.05);
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 4),
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        child: IconButton(
          tooltip: tooltip,
          onPressed: onPressed,
          icon: Icon(icon, size: 18, color: color),
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
        ),
      ),
    );
  }
}

class _EntityTile extends StatelessWidget {
  const _EntityTile({
    required this.selected,
    required this.title,
    required this.lines,
    required this.actions,
    this.onTap,
    this.footer,
    this.wrapActions = false,
  });

  final bool selected;
  final Widget title;
  final List<String> lines;
  final List<Widget> actions;
  final VoidCallback? onTap;
  final Widget? footer;

  /// Farms: actions drop below the text on phones (`max-sm:flex-col`).
  final bool wrapActions;

  @override
  Widget build(BuildContext context) {
    final accent = context.palette.accent;
    final scheme = Theme.of(context).colorScheme;
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        title,
        for (final l in lines)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Opacity(opacity: 0.6, child: Text(l, style: const TextStyle(fontSize: 12))),
          ),
      ],
    );
    final actionRow = Row(mainAxisSize: MainAxisSize.min, children: actions);
    final narrow = MediaQuery.sizeOf(context).width < 640;
    return Material(
      color: selected ? accent.withValues(alpha: 0.05) : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: selected ? accent : scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (wrapActions && narrow) ...[
                info,
                const SizedBox(height: 4),
                Align(alignment: AlignmentDirectional.centerEnd, child: actionRow),
              ] else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [Expanded(child: info), const SizedBox(width: 8), actionRow],
                ),
              ?footer,
            ],
          ),
        ),
      ),
    );
  }
}

// ── Create forms ───────────────────────────────────────────────────────────

class _FormBox extends StatelessWidget {
  const _FormBox({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.onSurface.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.add, size: 14),
              const SizedBox(width: 8),
              Expanded(
                child: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            children[i],
          ],
        ],
      ),
    );
  }
}

Widget _half(Widget a, Widget b) => Row(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [Expanded(child: a), const SizedBox(width: 8), Expanded(child: b)],
);

TextInputType get _numberKeyboard =>
    const TextInputType.numberWithOptions(decimal: true, signed: true);

Widget _submitButton(BuildContext context, String label, VoidCallback? onPressed) => FilledButton(
  onPressed: onPressed,
  style: FilledButton.styleFrom(
    backgroundColor: context.palette.accent,
    foregroundColor: Colors.white,
  ),
  child: Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
);

Widget _healthSelect(BuildContext context, String value, ValueChanged<String> onChanged) {
  final pt = context.pt;
  return DropdownButtonFormField<String>(
    initialValue: value,
    isExpanded: true,
    decoration: profileInput(context),
    items: [
      for (final h in _healthValues)
        DropdownMenuItem(value: h, child: Text(pt.healthLabel(h), overflow: TextOverflow.ellipsis)),
    ],
    onChanged: (v) {
      if (v != null) onChanged(v);
    },
  );
}

/// Lat/lng number inputs + map picker (default 30.0444 / 31.2357).
class _LocationInputs extends StatelessWidget {
  const _LocationInputs({required this.lat, required this.lng, required this.onPicked});
  final TextEditingController lat;
  final TextEditingController lng;
  final VoidCallback onPicked;

  @override
  Widget build(BuildContext context) {
    final pt = context.pt;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _half(
          TextField(
            controller: lat,
            keyboardType: _numberKeyboard,
            textDirection: TextDirection.ltr,
            decoration: profileInput(context, hint: pt.lat),
          ),
          TextField(
            controller: lng,
            keyboardType: _numberKeyboard,
            textDirection: TextDirection.ltr,
            decoration: profileInput(context, hint: pt.lng),
          ),
        ),
        const SizedBox(height: 8),
        MapLocationPicker(
          latitude: parseNum(lat.text) ?? _defaultLat,
          longitude: parseNum(lng.text) ?? _defaultLng,
          label: context.l('Location', 'الموقع'),
          onChanged: (la, lo) {
            lat.text = '$la';
            lng.text = '$lo';
            onPicked();
          },
        ),
      ],
    );
  }
}

String? _requiredValidator(BuildContext context, String? v) =>
    (v ?? '').isEmpty ? context.pt.required : null;

class _AddFarmForm extends StatefulWidget {
  const _AddFarmForm({required this.onSubmit});
  final Future<bool> Function(Map<String, dynamic> body) onSubmit;

  @override
  State<_AddFarmForm> createState() => _AddFarmFormState();
}

class _AddFarmFormState extends State<_AddFarmForm> {
  final _key = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _address = TextEditingController();
  final _area = TextEditingController();
  final _lat = TextEditingController(text: '$_defaultLat');
  final _lng = TextEditingController(text: '$_defaultLng');
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _address, _area, _lat, _lng]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_key.currentState!.validate()) return;
    setState(() => _busy = true);
    var ok = false;
    try {
      ok = await widget.onSubmit({
        'farm_name': _name.text,
        'address': _address.text,
        'total_area': parseNum(_area.text) ?? 0,
        'latitude': parseNum(_lat.text),
        'longitude': parseNum(_lng.text),
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    // web: keep the coordinates, clear the rest.
    if (ok && mounted) {
      _name.clear();
      _address.clear();
      _area.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final pt = context.pt;
    return Form(
      key: _key,
      child: _FormBox(
        title: pt.addFarm,
        children: [
          TextFormField(
            controller: _name,
            decoration: profileInput(context, hint: pt.farmName),
            validator: (v) => _requiredValidator(context, v),
          ),
          TextFormField(
            controller: _address,
            decoration: profileInput(context, hint: pt.farmAddress),
            validator: (v) => _requiredValidator(context, v),
          ),
          TextField(
            controller: _area,
            keyboardType: _numberKeyboard,
            decoration: profileInput(context, hint: pt.area),
          ),
          _LocationInputs(lat: _lat, lng: _lng, onPicked: () => setState(() {})),
          _submitButton(context, pt.addFarmBtn, _busy ? null : _submit),
        ],
      ),
    );
  }
}

class _AddCropForm extends StatefulWidget {
  const _AddCropForm({super.key, required this.onSubmit});
  final Future<bool> Function(Map<String, dynamic> body) onSubmit;

  @override
  State<_AddCropForm> createState() => _AddCropFormState();
}

class _AddCropFormState extends State<_AddCropForm> {
  final _key = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _area = TextEditingController();
  final _yield = TextEditingController();
  final _age = TextEditingController();
  String _health = 'Healthy';
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _area, _yield, _age]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_key.currentState!.validate()) return;
    setState(() => _busy = true);
    var ok = false;
    try {
      ok = await widget.onSubmit({
        'crop_name': _name.text,
        'crop_category': 'Cereal',
        'planted_area': parseNum(_area.text) ?? 0,
        'age': parseNum(_age.text)?.truncate() ?? 0,
        'water_consumption': 0,
        'health_status': _health,
        'yield_capacity': parseNum(_yield.text) ?? 0,
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (ok && mounted) {
      for (final c in [_name, _area, _yield, _age]) {
        c.clear();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final pt = context.pt;
    return Form(
      key: _key,
      child: _FormBox(
        title: pt.addCrop,
        children: [
          TextFormField(
            controller: _name,
            decoration: profileInput(context, hint: pt.cropName),
            validator: (v) => _requiredValidator(context, v),
          ),
          _half(
            TextField(
              controller: _area,
              keyboardType: _numberKeyboard,
              decoration: profileInput(context, hint: pt.plantedArea),
            ),
            TextField(
              controller: _yield,
              keyboardType: _numberKeyboard,
              decoration: profileInput(context, hint: pt.yieldCap),
            ),
          ),
          _half(
            TextField(
              controller: _age,
              keyboardType: _numberKeyboard,
              decoration: profileInput(context, hint: pt.age),
            ),
            _healthSelect(context, _health, (v) => setState(() => _health = v)),
          ),
          _submitButton(context, pt.addCropBtn, _busy ? null : _submit),
        ],
      ),
    );
  }
}

class _AddTreeForm extends StatefulWidget {
  const _AddTreeForm({super.key, required this.onSubmit});
  final Future<bool> Function(Map<String, dynamic> body) onSubmit;

  @override
  State<_AddTreeForm> createState() => _AddTreeFormState();
}

class _AddTreeFormState extends State<_AddTreeForm> {
  final _key = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _code = TextEditingController();
  final _lat = TextEditingController(text: '$_defaultLat');
  final _lng = TextEditingController(text: '$_defaultLng');
  final _yield = TextEditingController();
  String _health = 'Healthy';
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _code, _lat, _lng, _yield]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_key.currentState!.validate()) return;
    setState(() => _busy = true);
    var ok = false;
    try {
      ok = await widget.onSubmit({
        'tree_name': _name.text,
        'tree_code': _code.text,
        'area': 0,
        'latitude': parseNum(_lat.text),
        'longitude': parseNum(_lng.text),
        'age': 0,
        'water_consumption': 0,
        'health_status': _health,
        'yield_capacity': parseNum(_yield.text) ?? 0,
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (ok && mounted) {
      for (final c in [_name, _code, _yield]) {
        c.clear();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final pt = context.pt;
    return Form(
      key: _key,
      child: _FormBox(
        title: pt.addTree,
        children: [
          _half(
            TextFormField(
              controller: _name,
              decoration: profileInput(context, hint: pt.treeName),
              validator: (v) => _requiredValidator(context, v),
            ),
            TextFormField(
              controller: _code,
              decoration: profileInput(context, hint: pt.treeCode),
              validator: (v) => _requiredValidator(context, v),
            ),
          ),
          _LocationInputs(lat: _lat, lng: _lng, onPicked: () => setState(() {})),
          _half(
            TextField(
              controller: _yield,
              keyboardType: _numberKeyboard,
              decoration: profileInput(context, hint: pt.yieldCap),
            ),
            _healthSelect(context, _health, (v) => setState(() => _health = v)),
          ),
          _submitButton(context, pt.addTreeBtn, _busy ? null : _submit),
        ],
      ),
    );
  }
}

// ── Farm context editor (web `FarmContextFields`, compact) ─────────────────

class FarmContextFields extends StatefulWidget {
  const FarmContextFields({super.key, required this.value, required this.onChanged});
  final Map<String, dynamic> value;
  final ValueChanged<Map<String, dynamic>> onChanged;

  @override
  State<FarmContextFields> createState() => _FarmContextFieldsState();
}

class _FarmContextFieldsState extends State<FarmContextFields> {
  late final Future<ContextOptions> _options = ContextOptions.load(context.read<ApiClient>());
  late final TextEditingController _water = TextEditingController(
    text: '${widget.value['waterQuantity'] ?? ''}',
  );

  @override
  void dispose() {
    _water.dispose();
    super.dispose();
  }

  void _set(String key, dynamic v) {
    final next = Map<String, dynamic>.from(widget.value)..[key] = v;
    if (key == 'cropType') next['cropVariety'] = '';
    widget.onChanged(next);
  }

  String _label(String key) => switch (key) {
    'cropType' => context.l('Crop', 'المحصول'),
    'cropVariety' => context.l('Variety', 'الصنف'),
    'location' => context.l('Region', 'المنطقة'),
    'irrigationType' => context.l('Irrigation', 'طريقة الري'),
    'waterQuantity' => context.l('Water (m³/feddan/week)', 'كمية المياه (م³/فدان/أسبوع)'),
    'soilType' => context.l('Soil type', 'نوع التربة'),
    _ => key,
  };

  Widget _select(String key, Map<String, String> table) {
    final current = '${widget.value[key] ?? ''}';
    final items = <String, String>{'': context.l('— optional —', '— اختياري —'), ...table};
    // Keep a stored value that is not in the option list (custom entry).
    if (!items.containsKey(current)) items[current] = current;
    return _labelled(
      key,
      DropdownButtonFormField<String>(
        key: ValueKey('$key-$current'),
        initialValue: current,
        isExpanded: true,
        decoration: profileInput(context),
        style: Theme.of(context).textTheme.bodySmall,
        items: [
          for (final e in items.entries)
            DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis)),
        ],
        onChanged: (v) => _set(key, v ?? ''),
      ),
    );
  }

  Widget _labelled(String key, Widget field) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        _label(key),
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
        ),
      ),
      const SizedBox(height: 4),
      field,
    ],
  );

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ContextOptions>(
      future: _options,
      builder: (context, snap) {
        final o = snap.data;
        if (o == null) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(8),
              child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
            ),
          );
        }
        final lang = context.isArabic ? 'ar' : 'en';
        final crop = '${widget.value['cropType'] ?? ''}';
        final varieties = o.varieties(crop, lang);
        final fields = <Widget>[
          _select('cropType', o.group('crops', lang)),
          if (varieties.isNotEmpty) _select('cropVariety', varieties),
          _select('location', o.group('locations', lang)),
          _select('irrigationType', o.group('irrigationTypes', lang)),
          _select('soilType', o.group('soilTypes', lang)),
          _labelled(
            'waterQuantity',
            TextField(
              controller: _water,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              textDirection: TextDirection.ltr,
              decoration: profileInput(context),
              onChanged: (v) => _set('waterQuantity', v),
            ),
          ),
        ];
        // Compact: two per row.
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < fields.length; i += 2) ...[
              if (i > 0) const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: fields[i]),
                  const SizedBox(width: 8),
                  Expanded(child: i + 1 < fields.length ? fields[i + 1] : const SizedBox.shrink()),
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}

// ── Media gallery (bottom sheet) ───────────────────────────────────────────

class _MediaSheet extends StatefulWidget {
  const _MediaSheet();

  @override
  State<_MediaSheet> createState() => _MediaSheetState();
}

class _MediaSheetState extends State<_MediaSheet> {
  bool _uploading = false;

  Future<void> _upload() async {
    final cubit = context.read<ProfileCubit>();
    final picked = await ImagePicker().pickMultiImage();
    if (picked.isEmpty || !mounted) return;
    setState(() => _uploading = true);
    try {
      final files = <UploadImage>[];
      for (final f in picked) {
        final img = UploadImage.of(await f.readAsBytes(), f.name);
        if (img != null) files.add(img);
      }
      await cubit.uploadMedia(files);
    } catch (e) {
      if (mounted) await showAlert(context, e);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pt = context.pt;
    final s = context.watch<ProfileCubit>().state;
    final entity = s.mediaEntity;
    final scheme = Theme.of(context).colorScheme;
    final accent = context.palette.accent;
    final columns = MediaQuery.sizeOf(context).width >= 640 ? 3 : 2;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.9),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
            child: Row(
              children: [
                Icon(Icons.image_outlined, color: accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${pt.gallery} - ${entity == null ? '' : pt.entity(entity.type)}',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  tooltip: pt.close,
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Flexible(
            child: s.media.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 48),
                    child: Opacity(
                      opacity: 0.5,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.image_outlined, size: 48, color: scheme.onSurface.withValues(alpha: 0.4)),
                          const SizedBox(height: 16),
                          Text(pt.noMedia),
                        ],
                      ),
                    ),
                  )
                : GridView.count(
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(16),
                    crossAxisCount: columns,
                    mainAxisSpacing: 16,
                    crossAxisSpacing: 16,
                    children: [
                      for (final m in s.media)
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            color: Colors.black.withValues(alpha: 0.05),
                            child: Image.network(
                              m.url,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined),
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton.icon(
              onPressed: _uploading ? null : _upload,
              style: FilledButton.styleFrom(
                backgroundColor: accent,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(48),
              ),
              icon: _uploading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.upload_outlined, size: 18),
              label: Text(pt.uploadPhotos, style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
    );
  }
}
