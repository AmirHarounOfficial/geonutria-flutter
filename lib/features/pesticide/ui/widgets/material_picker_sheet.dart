import 'package:flutter/material.dart';

import '../../../../core/localization/web_t.dart';

/// Mobile form of the web active-ingredient `<select>`: the same option list
/// (already filtered and sorted), with a search box because it is long.
Future<String?> showMaterialPicker(BuildContext context, List<String> options) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => FractionallySizedBox(heightFactor: 0.85, child: _MaterialPicker(options: options)),
  );
}

class _MaterialPicker extends StatefulWidget {
  const _MaterialPicker({required this.options});
  final List<String> options;

  @override
  State<_MaterialPicker> createState() => _MaterialPickerState();
}

class _MaterialPickerState extends State<_MaterialPicker> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final list = q.isEmpty ? widget.options : widget.options.where((m) => m.toLowerCase().contains(q)).toList();
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: TextField(
          autofocus: true,
          decoration: InputDecoration(
            hintText: context.l('🔍 Select active ingredient...', '🔍 اختر مادة فعالة...'),
            prefixIcon: const Icon(Icons.search),
            isDense: true,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onChanged: (v) => setState(() => _q = v),
        ),
      ),
      Expanded(
        child: ListView.builder(
          itemCount: list.length,
          itemBuilder: (_, i) => ListTile(
            dense: true,
            title: Text(list[i], textDirection: TextDirection.ltr),
            onTap: () => Navigator.of(context).pop(list[i]),
          ),
        ),
      ),
    ]);
  }
}
