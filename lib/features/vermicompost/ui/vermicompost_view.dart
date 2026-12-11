import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/config/app_themes.dart';
import '../../../core/localization/web_t.dart';
import '../bloc/vermicompost_cubit.dart';
import '../data/vermicompost_models.dart';
import 'vermicompost_texts.dart';
import 'widgets/bed_card.dart';
import 'widgets/bed_form_sheet.dart';

/// Port of the web `views/VermicompostView.js`: guide tab + "My beds".
class VermicompostView extends StatelessWidget {
  const VermicompostView({super.key});

  Future<void> _confirmDelete(BuildContext context, VermiBed bed) async {
    final t = VcText.of(context);
    final cubit = context.read<VermicompostCubit>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(t['confirmDelete']),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(t['cancel'])),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: Theme.of(ctx).colorScheme.error),
            child: Text(t['delete']),
          ),
        ],
      ),
    );
    if (ok == true) await cubit.deleteBed(bed.id);
  }

  @override
  Widget build(BuildContext context) {
    final t = VcText.of(context);
    return BlocBuilder<VermicompostCubit, VermicompostState>(
      builder: (context, s) => ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
        children: [
          _header(context, t, s),
          const SizedBox(height: 20),
          if (s.tab == 'guide') ..._guide(context) else ..._beds(context, t, s),
        ],
      ),
    );
  }

  Widget _header(BuildContext context, VcText t, VermicompostState s) {
    final p = context.palette;
    final cubit = context.read<VermicompostCubit>();
    Widget tab(String id, String label, IconData icon) {
      final sel = s.tab == id;
      return Expanded(
        child: Material(
          color: sel ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(30),
          child: InkWell(
            borderRadius: BorderRadius.circular(30),
            onTap: () => cubit.setTab(id),
            child: Container(
              height: 44,
              alignment: Alignment.center,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, size: 16, color: sel ? Colors.brown.shade900 : Colors.white70),
                const SizedBox(width: 8),
                Text(label,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: sel ? Colors.brown.shade900 : Colors.white70)),
              ]),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.brown.shade900, Colors.brown.shade700, p.leaf],
        ),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(16)),
            child: const Icon(Icons.pest_control_outlined, size: 30, color: Colors.white),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t['title'], style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white)),
              const SizedBox(height: 4),
              Text(t['subtitle'], style: TextStyle(fontSize: 14, color: Colors.white.withValues(alpha: 0.8))),
            ]),
          ),
        ]),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(30)),
          child: Row(children: [
            tab('guide', t['tabGuide'], Icons.menu_book_outlined),
            tab('beds', t['tabBeds'], Icons.pest_control_outlined),
          ]),
        ),
      ]),
    );
  }

  List<Widget> _guide(BuildContext context) {
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    return [
      for (final sec in vcGuide(context.isArabic)) ...[
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.4)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: p.leaf.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(12)),
                child: Icon(sec.icon, size: 20, color: p.leafStrong),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(sec.title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold))),
            ]),
            const SizedBox(height: 12),
            for (final line in sec.body)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('•', style: TextStyle(color: p.accent, fontSize: 14)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(line, style: TextStyle(fontSize: 14, height: 1.55, color: scheme.onSurface.withValues(alpha: 0.8))),
                  ),
                ]),
              ),
          ]),
        ),
        const SizedBox(height: 14),
      ],
    ];
  }

  List<Widget> _beds(BuildContext context, VcText t, VermicompostState s) {
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    return [
      FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: p.accent,
          minimumSize: const Size.fromHeight(48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        onPressed: () => showBedForm(context, const BedForm()),
        icon: const Icon(Icons.add, size: 18),
        label: Text(t['newBed'], style: const TextStyle(fontWeight: FontWeight.w600)),
      ),
      const SizedBox(height: 14),
      if (s.error != null) ...[
        Text(s.error!.isEmpty ? t['error'] : s.error!, style: TextStyle(fontSize: 14, color: scheme.error)),
        const SizedBox(height: 12),
      ],
      if (s.loading) ...[
        Row(children: [
          const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
          const SizedBox(width: 8),
          Text(t['loading'], style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
        ]),
        const SizedBox(height: 12),
      ],
      if (!s.loading && s.beds.isEmpty)
        Container(
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Column(children: [
            Icon(Icons.pest_control_outlined, size: 36, color: p.accent),
            const SizedBox(height: 12),
            Text(t['noBeds'], textAlign: TextAlign.center, style: TextStyle(color: scheme.onSurfaceVariant)),
          ]),
        ),
      for (final b in s.beds) ...[
        BedCard(
          key: ValueKey('bed-${b.id}'),
          bed: b,
          onEdit: () => showBedForm(context, BedForm.fromBed(b)),
          onDelete: () => _confirmDelete(context, b),
        ),
        const SizedBox(height: 14),
      ],
    ];
  }
}
