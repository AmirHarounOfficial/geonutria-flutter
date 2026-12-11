import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/context/farm_context.dart';
import '../../../core/localization/web_t.dart';
import '../../../core/network/api_client.dart';

/// Optional per-farm context (web `components/FarmContextFields.js`): crop,
/// variety, region, irrigation, soil and water. Every field may stay empty, so
/// sign-up is never blocked. Option lists come from `/context/options`
/// ([ContextOptions], cached, with the bundled copy as offline fallback).
class FarmContextFields extends StatefulWidget {
  const FarmContextFields({
    super.key,
    required this.value,
    required this.onChanged,
    this.showHint = true,
  });

  final Map<String, String> value;
  final ValueChanged<Map<String, String>> onChanged;
  final bool showHint;

  @override
  State<FarmContextFields> createState() => _FarmContextFieldsState();
}

class _FarmContextFieldsState extends State<FarmContextFields> {
  ContextOptions? _options;
  late final TextEditingController _water =
      TextEditingController(text: widget.value['waterQuantity'] ?? '');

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

  void _set(String key, String v) {
    final next = {...widget.value, key: v};
    if (key == 'cropType') next['cropVariety'] = '';
    widget.onChanged(next);
  }

  String _label(String key) {
    switch (key) {
      case 'cropType':
        return context.l('Crop', 'المحصول');
      case 'cropVariety':
        return context.l('Variety', 'الصنف');
      case 'location':
        return context.l('Region', 'المنطقة');
      case 'irrigationType':
        return context.l('Irrigation', 'طريقة الري');
      case 'waterQuantity':
        return context.l('Water (m³/feddan/week)', 'كمية المياه (م³/فدان/أسبوع)');
      case 'soilType':
        return context.l('Soil type', 'نوع التربة');
    }
    return key;
  }

  Widget _select(String key, Map<String, String> table) {
    final current = widget.value[key] ?? '';
    final items = <DropdownMenuItem<String>>[
      DropdownMenuItem(value: '', child: Text(context.l('— optional —', '— اختياري —'))),
      for (final e in table.entries)
        DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis)),
      // Keep a stored value that is not (or no longer) in the list.
      if (current.isNotEmpty && !table.containsKey(current))
        DropdownMenuItem(value: current, child: Text(current, overflow: TextOverflow.ellipsis)),
    ];
    return DropdownButtonFormField<String>(
      key: ValueKey('$key-$current'),
      initialValue: current,
      isExpanded: true,
      isDense: true,
      decoration: InputDecoration(labelText: _label(key), isDense: true),
      items: items,
      onChanged: (v) => _set(key, v ?? ''),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.isArabic ? 'ar' : 'en';
    final o = _options;
    final crops = o?.group('crops', lang) ?? const <String, String>{};
    final varieties = o?.varieties(widget.value['cropType'], lang) ?? const <String, String>{};
    final fields = <Widget>[
      _select('cropType', crops),
      if (varieties.isNotEmpty) _select('cropVariety', varieties),
      _select('location', o?.group('locations', lang) ?? const {}),
      _select('irrigationType', o?.group('irrigationTypes', lang) ?? const {}),
      _select('soilType', o?.group('soilTypes', lang) ?? const {}),
      TextField(
        controller: _water,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textDirection: TextDirection.ltr,
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.٠-٩]'))],
        decoration: InputDecoration(labelText: _label('waterQuantity'), isDense: true),
        onChanged: (v) => _set('waterQuantity', v),
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showHint)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              context.l('Optional: helps the AI tailor advice to this farm.',
                  'اختياري: يساعد الذكاء الاصطناعي يدّيك نصايح مناسبة لمزرعتك.'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        LayoutBuilder(builder: (ctx, c) {
          // `compact` = two columns, as in the wizard.
          final w = (c.maxWidth - 8) / 2;
          return Wrap(
            spacing: 8,
            runSpacing: 10,
            children: [for (final f in fields) SizedBox(width: w, child: f)],
          );
        }),
      ],
    );
  }
}
