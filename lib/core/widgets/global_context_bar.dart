import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../config/app_themes.dart';
import '../context/farm_context.dart';
import '../localization/web_t.dart';
import '../network/api_client.dart';

/// Port of web `components/GlobalContextBar.js`: a collapsible panel with a
/// `filled/8` badge and the 8 farm-context fields, backed by the shared
/// [FarmContextCubit] (server load + 700 ms debounced save).
class GlobalContextBar extends StatefulWidget {
  const GlobalContextBar({super.key, this.hideCropFields = false, this.initiallyExpanded = false});

  /// CropRecommend hides crop type and variety.
  final bool hideCropFields;
  final bool initiallyExpanded;

  @override
  State<GlobalContextBar> createState() => _GlobalContextBarState();
}

class _GlobalContextBarState extends State<GlobalContextBar> {
  late bool _open = widget.initiallyExpanded;
  ContextOptions? _options;
  final _water = TextEditingController();

  @override
  void initState() {
    super.initState();
    ContextOptions.load(context.read<ApiClient>()).then((o) {
      if (mounted) setState(() => _options = o);
    });
  }

  @override
  void dispose() {
    _water.dispose();
    super.dispose();
  }

  Map<String, String> _group(String name) {
    final fromServer = _options?.group(name, context.isArabic ? 'ar' : 'en') ?? const {};
    return fromServer.isNotEmpty ? fromServer : context.wtMap('globalContext.$name');
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return BlocBuilder<FarmContextCubit, FarmContextState>(
      builder: (context, st) {
        final cubit = context.read<FarmContextCubit>();
        final wq = st.v('waterQuantity');
        if (_water.text != wq && !FocusScope.of(context).hasFocus) _water.text = wq;
        final varieties = _options?.varieties(st.v('cropType'), context.isArabic ? 'ar' : 'en') ??
            context.wtMap('globalContext.varieties.${st.v('cropType')}');
        final fields = <Widget>[
          if (!widget.hideCropFields) ...[
            _ComboField(
              label: context.wt('globalContext.cropType'),
              value: st.v('cropType'),
              options: _group('crops'),
              allowCustom: true,
              onChanged: (v) => cubit.setValue('cropType', v),
            ),
            _ComboField(
              label: context.wt('globalContext.cropVariety'),
              value: st.v('cropVariety'),
              options: varieties,
              allowCustom: true,
              enabled: st.v('cropType').isNotEmpty,
              onChanged: (v) => cubit.setValue('cropVariety', v),
            ),
          ],
          _ComboField(
            label: context.wt('globalContext.location'),
            value: st.v('location'),
            options: _group('locations'),
            allowCustom: true,
            onChanged: (v) => cubit.setValue('location', v),
          ),
          _ComboField(
            label: context.wt('globalContext.season'),
            value: st.v('season'),
            options: _group('seasons'),
            onChanged: (v) => cubit.setValue('season', v),
          ),
          _ComboField(
            label: context.wt('globalContext.irrigationType'),
            value: st.v('irrigationType'),
            options: _group('irrigationTypes'),
            onChanged: (v) {
              cubit.setValue('irrigationType', v);
              final base = waterBaselines[v];
              if (base != null) _water.text = '$base';
            },
          ),
          TextField(
            controller: _water,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
            decoration: InputDecoration(
              labelText: context.wt('globalContext.waterQuantity'),
              suffixText: context.wt('globalContext.waterUnit'),
              isDense: true,
            ),
            onChanged: (v) => cubit.setValue('waterQuantity', v),
          ),
          _ComboField(
            label: context.wt('globalContext.soilType'),
            value: st.v('soilType'),
            options: _group('soilTypes'),
            onChanged: (v) => cubit.setValue('soilType', v),
          ),
          _ComboField(
            label: context.wt('globalContext.analysisDepth'),
            value: st.v('analysisDepth'),
            options: _group('analysisDepthOptions').isNotEmpty
                ? _group('analysisDepthOptions')
                : context.wtMap('globalContext.analysisDepthOptions'),
            onChanged: (v) => cubit.setValue('analysisDepth', v),
          ),
        ];
        return Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                onTap: () => setState(() => _open = !_open),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    children: [
                      Icon(Icons.tune_rounded, color: p.accent),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _open ? context.wt('globalContext.collapse') : context.wt('globalContext.expand'),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: p.accent.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text('${st.filledCount}/8',
                            style: TextStyle(color: p.accent, fontWeight: FontWeight.w700, fontSize: 12)),
                      ),
                      Icon(_open ? Icons.expand_less : Icons.expand_more),
                    ],
                  ),
                ),
              ),
              if (_open)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: LayoutBuilder(builder: (context, c) {
                    final cols = c.maxWidth > 700 ? 3 : (c.maxWidth > 420 ? 2 : 1);
                    final w = (c.maxWidth - (cols - 1) * 12) / cols;
                    return Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [for (final f in fields) SizedBox(width: w, child: f)],
                    );
                  }),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Web combobox: searchable, optional free-text "Create: …", clear button.
class _ComboField extends StatelessWidget {
  const _ComboField({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.allowCustom = false,
    this.enabled = true,
  });

  final String label;
  final String value;
  final Map<String, String> options;
  final ValueChanged<String> onChanged;
  final bool allowCustom;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final display = value.isEmpty ? '' : (options[value] ?? value);
    return InkWell(
      onTap: enabled ? () => _open(context) : null,
      borderRadius: BorderRadius.circular(14),
      child: InputDecorator(
        isEmpty: display.isEmpty,
        decoration: InputDecoration(
          labelText: label,
          hintText: context.wt('globalContext.selectPlaceholder'),
          enabled: enabled,
          isDense: true,
          suffixIcon: value.isNotEmpty && enabled
              ? IconButton(
                  tooltip: context.wt('globalContext.clearSelection'),
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => onChanged(''),
                )
              : const Icon(Icons.arrow_drop_down),
        ),
        child: Text(display, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    );
  }

  Future<void> _open(BuildContext context) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ComboSheet(label: label, options: options, allowCustom: allowCustom),
    );
    if (picked != null) onChanged(picked);
  }
}

class _ComboSheet extends StatefulWidget {
  const _ComboSheet({required this.label, required this.options, required this.allowCustom});
  final String label;
  final Map<String, String> options;
  final bool allowCustom;

  @override
  State<_ComboSheet> createState() => _ComboSheetState();
}

class _ComboSheetState extends State<_ComboSheet> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final items = widget.options.entries
        .where((e) => q.isEmpty || e.value.toLowerCase().contains(q))
        .toList();
    final exact = widget.options.values.any((v) => v.toLowerCase() == q);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(widget.label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                autofocus: true,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: widget.allowCustom
                      ? context.wt('globalContext.searchPlaceholder')
                      : context.wt('globalContext.selectPlaceholder'),
                  isDense: true,
                ),
                onChanged: (v) => setState(() => _q = v),
                onSubmitted: (v) {
                  if (widget.allowCustom && v.trim().isNotEmpty) Navigator.pop(context, v.trim());
                },
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView(
                children: [
                  if (widget.allowCustom && q.isNotEmpty && !exact)
                    ListTile(
                      leading: const Icon(Icons.add),
                      title: Text('${context.l('Create', 'إضافة')}: ${_q.trim()}'),
                      onTap: () => Navigator.pop(context, _q.trim()),
                    ),
                  for (final e in items)
                    ListTile(title: Text(e.value), onTap: () => Navigator.pop(context, e.key)),
                  if (items.isEmpty && !(widget.allowCustom && q.isNotEmpty))
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(context.wt('globalContext.noResults'), textAlign: TextAlign.center),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
