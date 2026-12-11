import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/config/app_colors.dart';
import '../../../../core/config/app_themes.dart';
import '../../../../core/localization/web_t.dart';
import '../../bloc/vermicompost_cubit.dart';
import '../../data/vermicompost_models.dart';
import '../vermicompost_texts.dart';

const _monthsEn = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _monthsAr = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];

/// `toLocaleDateString(ar-EG-u-nu-latn | en-GB, {day:'numeric', month:'short'})`.
String _dayMonth(DateTime d, bool ar) => '${d.day} ${(ar ? _monthsAr : _monthsEn)[d.month - 1]}';

/// `toLocaleDateString(ar-EG-u-nu-latn | en-GB)`: d/M/yyyy or dd/MM/yyyy.
String _shortDate(DateTime d, bool ar) => ar
    ? '${d.day}/${d.month}/${d.year}'
    : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

DateTime? _date(String? s) {
  if (s == null || s.isEmpty) return null;
  final d = DateTime.tryParse(s);
  if (d == null) return null;
  return s.length <= 10 ? d : d.toLocal();
}

/// Web `BedCard`: status, health strip, stats and the history accordion
/// with the log entry form.
class BedCard extends StatefulWidget {
  const BedCard({super.key, required this.bed, required this.onEdit, required this.onDelete});

  final VermiBed bed;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  State<BedCard> createState() => _BedCardState();
}

class _BedCardState extends State<BedCard> {
  String _logType = 'check';
  final _amount = TextEditingController();
  final _moisture = TextEditingController();
  final _temp = TextEditingController();
  final _note = TextEditingController();

  @override
  void dispose() {
    for (final c in [_amount, _moisture, _temp, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _addLog() async {
    final ok = await context.read<VermicompostCubit>().addLog(
          widget.bed.id,
          logType: _logType,
          amount: _amount.text,
          moisture: _moisture.text,
          temp: _temp.text,
          note: _note.text,
        );
    if (ok && mounted) {
      _amount.clear();
      _moisture.clear();
      _temp.clear();
      _note.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = VcText.of(context);
    final ar = context.isArabic;
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    final s = context.watch<VermicompostCubit>().state;
    final bed = widget.bed;
    final open = s.openBed == bed.id;
    final busy = s.busy.contains(bed.id);
    final logs = s.logs[bed.id] ?? const <VermiLog>[];
    final health = bed.health;

    final start = _date(bed.startDate);
    final readyBy = start == null
        ? null
        : '${_dayMonth(start.add(const Duration(days: 60)), ar)} – ${_dayMonth(start.add(const Duration(days: 90)), ar)}';

    final (Color hBg, Color hFg) = switch (health) {
      'good' => (AppColors.success.withValues(alpha: 0.1), AppColors.success),
      'warn' => (AppColors.warning.withValues(alpha: 0.1), AppColors.warning),
      _ => (scheme.onSurface.withValues(alpha: 0.04), scheme.onSurfaceVariant),
    };

    Widget stat(IconData icon, String label, String value) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: Theme.of(context).brightness == Brightness.dark ? scheme.onSurface.withValues(alpha: 0.05) : p.sand,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(icon, size: 12, color: scheme.onSurfaceVariant),
              const SizedBox(width: 4),
              Expanded(
                child: Text(label, style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant), overflow: TextOverflow.ellipsis),
              ),
            ]),
            const SizedBox(height: 2),
            Text(value, style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: scheme.onSurface)),
          ]),
        );

    InputDecoration deco(String label) => InputDecoration(
          labelText: label,
          isDense: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        );
    Widget numField(TextEditingController c, String label) => TextField(
          controller: c,
          keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
          decoration: deco(label),
        );

    final showAmount = _logType == 'feeding' || _logType == 'harvest' || _logType == 'watering';
    final showMoistTemp = _logType == 'check' || _logType == 'watering';
    final entryFields = <Widget>[
      if (showAmount) numField(_amount, t['amount']),
      if (showMoistTemp) ...[numField(_moisture, t['moisture']), numField(_temp, t['temp'])],
    ];

    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.4)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Icon(Icons.pest_control_outlined, size: 18, color: p.accent),
                    const SizedBox(width: 6),
                    Expanded(child: Text(bed.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold))),
                  ]),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: (bed.status == 'active' ? AppColors.success : scheme.onSurfaceVariant).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      t.status[bed.status] ?? bed.status,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: bed.status == 'active' ? AppColors.success : scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ]),
              ),
              IconButton(
                tooltip: t['edit'],
                onPressed: widget.onEdit,
                style: IconButton.styleFrom(backgroundColor: scheme.onSurface.withValues(alpha: 0.05)),
                icon: const Icon(Icons.edit_outlined, size: 18),
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: t['delete'],
                onPressed: widget.onDelete,
                style: IconButton.styleFrom(backgroundColor: scheme.error.withValues(alpha: 0.1)),
                icon: Icon(Icons.delete_outline, size: 18, color: scheme.error),
              ),
            ]),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: hBg, borderRadius: BorderRadius.circular(12)),
              child: Row(children: [
                Icon(health == 'warn' ? Icons.warning_amber_rounded : Icons.verified_user_outlined, size: 14, color: hFg),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    health == 'good' ? t['healthy'] : (health == 'warn' ? t['checkIt'] : t['noReading']),
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: hFg),
                  ),
                ),
                if (bed.lastMoisturePct != null) ...[
                  Icon(Icons.water_drop_outlined, size: 12, color: hFg),
                  Text('${vcNum(bed.lastMoisturePct)}%', style: TextStyle(fontSize: 12, color: hFg)),
                  const SizedBox(width: 8),
                ],
                if (bed.lastTempC != null) ...[
                  Icon(Icons.thermostat, size: 12, color: hFg),
                  Text('${vcNum(bed.lastTempC)}°', style: TextStyle(fontSize: 12, color: hFg)),
                ],
              ]),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: stat(Icons.scale_outlined, t['suggestedFeed'],
                    bed.suggestedWeekly != null ? '${vcNum(bed.suggestedWeekly)} ${t['perWeek']}' : '—'),
              ),
              const SizedBox(width: 8),
              Expanded(child: stat(Icons.event_outlined, t['readyBy'], readyBy ?? '—')),
            ]),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: stat(Icons.wb_sunny_outlined, t['density'], bed.density != null ? '${vcNum(bed.density)} ${t['perM2']}' : '—'),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: stat(Icons.science_outlined, t['harvested'],
                    (bed.harvestedKg ?? 0) != 0 ? '${vcNum(bed.harvestedKg)} ${t['kg']}' : '—'),
              ),
            ]),
          ]),
        ),
        Divider(height: 1, color: scheme.outlineVariant.withValues(alpha: 0.4)),
        InkWell(
          onTap: () => context.read<VermicompostCubit>().toggleBed(bed.id),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(children: [
              Expanded(child: Text(t['history'], style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
              AnimatedRotation(turns: open ? 0.5 : 0, duration: const Duration(milliseconds: 200), child: const Icon(Icons.expand_more, size: 18)),
            ]),
          ),
        ),
        if (open)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final e in t.log.entries)
                  ChoiceChip(
                    label: Text(e.value),
                    selected: _logType == e.key,
                    showCheckmark: false,
                    selectedColor: p.leaf,
                    labelStyle: TextStyle(color: _logType == e.key ? Colors.white : null, fontSize: 13),
                    onSelected: (_) => setState(() => _logType = e.key),
                  ),
              ]),
              const SizedBox(height: 10),
              if (entryFields.isNotEmpty) ...[
                Row(children: [
                  for (var i = 0; i < entryFields.length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(child: entryFields[i]),
                  ],
                ]),
                const SizedBox(height: 8),
              ],
              TextField(controller: _note, decoration: deco(t['notes'])),
              const SizedBox(height: 10),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: p.accent, minimumSize: const Size.fromHeight(46)),
                onPressed: busy ? null : _addLog,
                child: busy
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Text(t['add'], style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
              const SizedBox(height: 6),
              for (final l in logs) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(children: [
                    SizedBox(
                      width: 70,
                      child: Text(t.log[l.logType] ?? l.logType, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    ),
                    Expanded(
                      child: Text(
                        [
                          if (l.amountKg != null) '${vcNum(l.amountKg)} ${t['kg']}',
                          if (l.moisturePct != null) '${vcNum(l.moisturePct)}%',
                          if (l.tempC != null) '${vcNum(l.tempC)}°',
                          if (l.note != null) l.note!,
                        ].join(' · '),
                        style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _date(l.createdAt) == null ? '' : _shortDate(_date(l.createdAt)!, ar),
                      style: TextStyle(fontSize: 12, color: scheme.outline),
                    ),
                  ]),
                ),
                Divider(height: 1, color: scheme.outlineVariant.withValues(alpha: 0.3)),
              ],
            ]),
          ),
      ]),
    );
  }
}
