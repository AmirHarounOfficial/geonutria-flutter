import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/config/app_themes.dart';
import '../../bloc/vermicompost_cubit.dart';
import '../../data/vermicompost_models.dart';
import '../vermicompost_texts.dart';

/// Bed form modal (new / edit). Status is shown only when editing.
Future<void> showBedForm(BuildContext context, BedForm initial) {
  final cubit = context.read<VermicompostCubit>();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => BlocProvider.value(value: cubit, child: _BedFormSheet(initial: initial)),
  );
}

class _BedFormSheet extends StatefulWidget {
  const _BedFormSheet({required this.initial});
  final BedForm initial;

  @override
  State<_BedFormSheet> createState() => _BedFormSheetState();
}

class _BedFormSheetState extends State<_BedFormSheet> {
  late final _name = TextEditingController(text: widget.initial.name);
  late final _area = TextEditingController(text: widget.initial.bedArea);
  late final _worms = TextEditingController(text: widget.initial.wormKg);
  late final _feed = TextEditingController(text: widget.initial.feed);
  late final _notes = TextEditingController(text: widget.initial.notes);
  late String _start = widget.initial.startDate;
  late String _status = widget.initial.status;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_name, _area, _worms, _feed, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final initial = DateTime.tryParse(_start) ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 10),
    );
    if (picked != null) {
      setState(() => _start =
          '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}');
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    final ok = await context.read<VermicompostCubit>().saveBed(BedForm(
          id: widget.initial.id,
          name: _name.text,
          bedArea: _area.text,
          wormKg: _worms.text,
          feed: _feed.text,
          startDate: _start,
          notes: _notes.text,
          status: _status,
        ));
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final t = VcText.of(context);
    final p = context.palette;
    final editing = widget.initial.id != null;

    InputDecoration deco(String label) => InputDecoration(
          labelText: label,
          isDense: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        );
    Widget numField(TextEditingController c, String label) => TextField(
          controller: c,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: deco(label),
        );

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            Expanded(
              child: Text(editing ? widget.initial.name : t['newBed'],
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ),
            IconButton(tooltip: t['cancel'], onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close)),
          ]),
          const SizedBox(height: 12),
          TextField(controller: _name, decoration: deco(t['name'])),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: numField(_area, t['area'])),
            const SizedBox(width: 12),
            Expanded(child: numField(_worms, t['worms'])),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: numField(_feed, t['feed'])),
            const SizedBox(width: 12),
            Expanded(
              child: InkWell(
                onTap: _pickDate,
                borderRadius: BorderRadius.circular(12),
                child: InputDecorator(
                  decoration: deco(t['start']).copyWith(
                    suffixIcon: _start.isEmpty
                        ? const Icon(Icons.calendar_today_outlined, size: 18)
                        : IconButton(
                            icon: const Icon(Icons.clear, size: 18),
                            onPressed: () => setState(() => _start = ''),
                          ),
                  ),
                  isEmpty: _start.isEmpty,
                  child: Text(_start, textDirection: TextDirection.ltr),
                ),
              ),
            ),
          ]),
          if (editing) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: t.status.containsKey(_status) ? _status : null,
              decoration: deco(t['statusLabel']),
              items: [for (final e in t.status.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
              onChanged: (v) => setState(() => _status = v ?? 'active'),
            ),
          ],
          const SizedBox(height: 12),
          TextField(controller: _notes, decoration: deco(t['notes'])),
          const SizedBox(height: 20),
          Row(children: [
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                onPressed: () => Navigator.of(context).pop(),
                child: Text(t['cancel']),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46), backgroundColor: p.leaf),
                onPressed: _saving ? null : _save,
                child: Text(t['save'], style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}
