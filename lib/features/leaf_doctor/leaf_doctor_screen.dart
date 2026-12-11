import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/config/app_themes.dart';
import '../../core/config/env.dart';
import '../../core/localization/web_t.dart';
import '../../core/network/api_client.dart';
import '../../core/widgets/data_uri_image.dart';
import '../ai_models/ai_helpers.dart';
import 'leaf_doctor_cubit.dart';

/// Web `views/LeafDoctorView.js`.
class LeafDoctorScreen extends StatelessWidget {
  const LeafDoctorScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (ctx) => LeafDoctorCubit(ctx.read<ApiClient>()),
      child: const _LeafView(),
    );
  }
}

class _LeafView extends StatelessWidget {
  const _LeafView();

  String _t(BuildContext c, String key, String fallback) => wtOr(c, 'leaf.$key', fallback);

  Future<void> _pick(BuildContext context) async {
    final cubit = context.read<LeafDoctorCubit>();
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: Text(context.l('Camera', 'الكاميرا')),
            onTap: () => Navigator.pop(ctx, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: Text(context.l('Gallery', 'المعرض')),
            onTap: () => Navigator.pop(ctx, ImageSource.gallery),
          ),
        ]),
      ),
    );
    if (source == null) return;
    final picker = ImagePicker();
    final files = source == ImageSource.camera
        ? [?await picker.pickImage(source: ImageSource.camera)]
        : await picker.pickMultiImage();
    if (files.isEmpty) return;
    final out = [for (final f in files) (await f.readAsBytes(), f.name)];
    cubit.addImages(out);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    return BlocBuilder<LeafDoctorCubit, LeafDoctorState>(
      builder: (context, st) {
        final cubit = context.read<LeafDoctorCubit>();
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
          children: [
            Row(children: [
              Icon(Icons.eco, color: p.leaf, size: 30),
              const SizedBox(width: 10),
              Expanded(
                child: Text(_t(context, 'uploadTitle', 'AI Leaf Doctor'),
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
              ),
            ]),
            const SizedBox(height: 4),
            Text('Upload leaf images for deep segmentation and disease diagnosis.',
                style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
            const SizedBox(height: 16),
            Center(
              child: SegmentedButton<String>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(value: 'general', label: Text(_t(context, 'typeGeneral', 'General'))),
                  ButtonSegment(value: 'palm', label: Text(_t(context, 'typePalm', 'Palm'))),
                ],
                selected: {st.plantType},
                onSelectionChanged: (s) => cubit.setPlantType(s.first),
              ),
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('Input Imagery', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    InkWell(
                      onTap: () => _pick(context),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 220),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: p.leaf.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: p.leaf.withValues(alpha: 0.5), width: 2),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            CircleAvatar(
                              radius: 32,
                              backgroundColor: Colors.white,
                              child: Icon(Icons.upload, size: 32, color: p.leaf),
                            ),
                            const SizedBox(height: 12),
                            Text(_t(context, 'dropText', 'Drag & drop images here'),
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
                            const SizedBox(height: 6),
                            Text('Supports JPG, PNG up to 10MB',
                                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
                          ],
                        ),
                      ),
                    ),
                    if (st.items.isNotEmpty) ...[
                      const Divider(height: 32),
                      Row(children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: cubit.reset,
                            style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                            child: Text(_t(context, 'cancel', 'Clear')),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: FilledButton(
                            onPressed: st.isProcessing
                                ? null
                                : () => cubit.process(
                                      noLeaves: context.wt('leaf.noLeaves'),
                                      lang: context.isArabic ? 'ar' : 'en',
                                    ),
                            style: FilledButton.styleFrom(
                              backgroundColor: p.accent,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                            child: Text(
                              st.isProcessing
                                  ? _t(context, 'processing', 'Processing...')
                                  : _t(context, 'btnAnalyze', 'Analyze Images'),
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                      ]),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (st.items.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(children: [
                    CircleAvatar(radius: 48, backgroundColor: scheme.surfaceContainerHighest),
                    const SizedBox(height: 20),
                    Container(
                      width: 220,
                      height: 20,
                      decoration: BoxDecoration(color: scheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(999)),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      width: 160,
                      height: 14,
                      decoration: BoxDecoration(color: scheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(999)),
                    ),
                    const SizedBox(height: 24),
                    Text('Upload an image to see the diagnosis results here.',
                        textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
                  ]),
                ),
              )
            else
              for (final item in st.items) _ItemCard(item: item),
          ],
        );
      },
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({required this.item});
  final LeafItem item;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    final processing = item.status == 'processing';
    Widget header;
    switch (item.status) {
      case 'success':
        header = Row(children: [
          Expanded(
            child: Text(item.diagnosis ?? '', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          ),
          Text('${wtOr(context, 'leaf.confidence', 'Confidence')}: ',
              style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
          Text('${item.confidence ?? ''}%',
              style: TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.bold, color: p.leaf)),
        ]);
      case 'error':
        header = Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.close, size: 18, color: Colors.red),
          const SizedBox(width: 8),
          Expanded(
            child: Text(item.errorMsg ?? '', style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
          ),
        ]);
      case 'processing':
        header = Row(children: [
          Icon(Icons.monitor_heart_outlined, size: 18, color: p.accent),
          const SizedBox(width: 8),
          Text(wtOr(context, 'leaf.processing', 'Deep Scanning...').toUpperCase(),
              style: TextStyle(color: p.accent, fontFamily: 'monospace', letterSpacing: 2)),
        ]);
      default:
        header = Text(wtOr(context, 'leaf.pending', 'Awaiting submission...'),
            style: const TextStyle(color: Colors.grey, fontStyle: FontStyle.italic, fontSize: 13));
    }

    final Widget middle = switch (item.status) {
      'processing' => SizedBox(width: 32, height: 32, child: CircularProgressIndicator(strokeWidth: 4, color: p.accent)),
      'success' => Icon(Icons.arrow_downward, size: 32, color: p.leaf),
      'error' => const Icon(Icons.close, size: 32, color: Colors.red),
      _ => const Text('—', style: TextStyle(color: Colors.grey)),
    };

    final glow = item.glowImage;
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: processing ? BorderSide(color: p.accent.withValues(alpha: 0.4)) : BorderSide.none,
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (processing) LinearProgressIndicator(minHeight: 2, color: p.accent),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(12),
              ),
              child: header,
            ),
            const SizedBox(height: 16),
            GestureDetector(
              onTap: () => _open(context, Image.memory(item.bytes, fit: BoxFit.contain)),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.memory(item.bytes, fit: BoxFit.fitWidth),
              ),
            ),
            Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Center(child: middle)),
            Container(
              constraints: const BoxConstraints(minHeight: 160),
              decoration: BoxDecoration(
                color: const Color(0xFF1B263B).withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: scheme.outlineVariant),
              ),
              clipBehavior: Clip.antiAlias,
              alignment: Alignment.center,
              child: glow != null
                  ? GestureDetector(
                      onTap: () => _open(context, _maskImage(glow)),
                      child: Stack(alignment: Alignment.center, children: [
                        Positioned.fill(
                          child: Opacity(
                            opacity: 0.2,
                            child: ColorFiltered(
                              colorFilter: const ColorFilter.matrix([
                                0.2126, 0.7152, 0.0722, 0, 0,
                                0.2126, 0.7152, 0.0722, 0, 0,
                                0.2126, 0.7152, 0.0722, 0, 0,
                                0, 0, 0, 1, 0,
                              ]),
                              child: Image.memory(item.bytes, fit: BoxFit.contain),
                            ),
                          ),
                        ),
                        _maskImage(glow),
                      ]),
                    )
                  : Text(
                      item.status == 'error' ? 'No Output' : 'Awaiting Output',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: item.status == 'error' ? Colors.red.withValues(alpha: 0.5) : Colors.grey.withValues(alpha: 0.6),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  static Widget _maskImage(String src) => src.startsWith('data:')
      ? DataUriImage(dataUri: src, fit: BoxFit.contain)
      : Image.network(Env.resolveMedia(src), fit: BoxFit.contain, errorBuilder: (_, _, _) => const Icon(Icons.broken_image));

  static void _open(BuildContext context, Widget image) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(12),
        child: Stack(children: [
          InteractiveViewer(maxScale: 6, child: Center(child: image)),
          PositionedDirectional(
            top: 4,
            end: 4,
            child: IconButton.filledTonal(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close)),
          ),
        ]),
      ),
    );
  }
}
