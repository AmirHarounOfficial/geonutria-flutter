import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

import '../../core/config/app_themes.dart';
import '../../core/localization/web_t.dart';
import '../../core/network/api_client.dart';
import '../ai_models/ai_helpers.dart';
import 'consultant_cubit.dart';
import 'data/consultant_models.dart';

/// Web `views/AIConsultantView.js` ("AI Command Center").
class ConsultantScreen extends StatelessWidget {
  const ConsultantScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (ctx) => ConsultantCubit(ctx.read<ApiClient>())..loadOptions(),
      child: const _ConsultantView(),
    );
  }
}

class _ConsultantView extends StatefulWidget {
  const _ConsultantView();
  @override
  State<_ConsultantView> createState() => _ConsultantViewState();
}

class _ConsultantViewState extends State<_ConsultantView> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  String? _lang;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final lang = context.isArabic ? 'ar' : 'en';
    if (_lang != lang) context.read<ConsultantCubit>().switchLang(lang);
    _lang = lang;
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  String get _langCode => context.isArabic ? 'ar' : 'en';

  String _t(String key, String fallback) => wtOr(context, 'consultant.$key', fallback);

  Future<void> _send() async {
    final text = _input.text;
    if (text.trim().isEmpty) return;
    _input.clear();
    setState(() {});
    final restore = await context.read<ConsultantCubit>().send(text, _langCode);
    if (restore != null && mounted) setState(() => _input.text = restore);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return BlocConsumer<ConsultantCubit, ConsultantState>(
      listenWhen: (a, b) => a.toastSeq != b.toastSeq || a.history != b.history || a.loading != b.loading,
      listener: (ctx, st) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
        });
      },
      builder: (context, st) {
        final cubit = context.read<ConsultantCubit>();
        return BlocListener<ConsultantCubit, ConsultantState>(
          listenWhen: (a, b) => a.toastSeq != b.toastSeq && b.toast != null,
          listener: (ctx, s) => ScaffoldMessenger.of(ctx)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(s.toast!), duration: const Duration(seconds: 4))),
          child: Stack(
            children: [
              Column(
                children: [
                  _header(context, st, cubit),
                  Expanded(
                    child: ListView(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
                      children: [
                        if (st.history.isEmpty && !st.loading) _setup(context, st, cubit),
                        for (var i = 0; i < st.history.length; i++) _message(context, st.history[i], i),
                        if (st.loading && st.history.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Row(children: [
                              for (var i = 0; i < 3; i++)
                                Container(
                                  margin: const EdgeInsetsDirectional.only(end: 6),
                                  width: 10,
                                  height: 10,
                                  decoration: BoxDecoration(
                                    color: p.accent.withValues(alpha: 0.5 + i * 0.25),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                            ]),
                          ),
                      ],
                    ),
                  ),
                  if (st.history.isNotEmpty)
                    SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _input,
                                onChanged: (_) => setState(() {}),
                                onSubmitted: (_) => _send(),
                                textInputAction: TextInputAction.send,
                                decoration: InputDecoration(
                                  hintText: _t('placeholder', 'Ask for further insight...'),
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(999)),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton.filled(
                              style: IconButton.styleFrom(backgroundColor: p.accent, padding: const EdgeInsets.all(14)),
                              onPressed: st.loading || _input.text.trim().isEmpty ? null : _send,
                              icon: Icon(Icons.send, color: Colors.white, textDirection: Directionality.of(context)),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
              if (st.loading && st.history.isEmpty) _loadingOverlay(context, st),
            ],
          ),
        );
      },
    );
  }

  Widget _loadingOverlay(BuildContext context, ConsultantState st) {
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    return Positioned.fill(
      child: Container(
        color: scheme.surface.withValues(alpha: 0.95),
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircleAvatar(
              radius: 52,
              backgroundColor: scheme.surfaceContainerHighest,
              child: Icon(Icons.smart_toy_outlined, size: 56, color: p.accent),
            ),
            const SizedBox(height: 20),
            if (st.customLoadingText.isNotEmpty) ...[
              const Text('High Traffic Alert',
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
              const SizedBox(height: 12),
              Text(st.customLoadingText,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: p.accent, fontWeight: FontWeight.bold, fontSize: 16)),
            ] else ...[
              Text(_t('loadingTitle', 'Synthesizing Farm Data'),
                  textAlign: TextAlign.center, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              Text(_t('analyzing', 'Analyzing Telemetry...'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: p.leaf, fontWeight: FontWeight.bold, letterSpacing: 1.5, fontSize: 13)),
              const SizedBox(height: 10),
              Text(_t('connecting', 'Connecting...'),
                  textAlign: TextAlign.center, style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context, ConsultantState st, ConsultantCubit cubit) {
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.3)))),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: p.accent.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
            child: Icon(Icons.smart_toy_outlined, color: p.accent, size: 26),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_t('title', 'AI Command Center'),
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                Row(children: [
                  Container(width: 8, height: 8, decoration: BoxDecoration(color: p.leaf, shape: BoxShape.circle)),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(_t('subtitle', 'Always active, always learning.'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: p.leaf, fontWeight: FontWeight.bold)),
                  ),
                ]),
              ],
            ),
          ),
          if (st.loading)
            Container(
              margin: const EdgeInsetsDirectional.only(end: 8),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: p.leaf.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(_t('processing', 'Working'),
                  style: TextStyle(fontSize: 11, color: p.leaf, fontWeight: FontWeight.bold)),
            ),
          IconButton.outlined(
            tooltip: context.l('Retry Analysis', 'إعادة تحليل البيانات'),
            onPressed: st.loading ? null : () => cubit.startAnalysis(_langCode),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
    );
  }

  Widget _setup(BuildContext context, ConsultantState st, ConsultantCubit cubit) {
    final p = context.palette;
    final o = st.options;
    Widget select(ConsultGroup g, IconData icon, Color color, String key, String fallback, List<OptionItem> items) {
      final value = st.selected[g];
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: DropdownButtonFormField<int?>(
          initialValue: items.any((i) => i.id == value) ? value : null,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: _t(key, fallback),
            prefixIcon: Icon(icon, size: 18, color: color),
            isDense: true,
          ),
          items: [
            DropdownMenuItem<int?>(value: null, child: Text(_t('none', 'None'))),
            for (final i in items)
              DropdownMenuItem<int?>(value: i.id, child: Text(i.name, overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (v) => cubit.select(g, v),
        ),
      );
    }

    Widget section(String title, List<Widget> children) => Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (title.isNotEmpty) ...[
                  Text(title.toUpperCase(),
                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 1.5, color: Colors.grey)),
                  const SizedBox(height: 12),
                ],
                ...children,
              ],
            ),
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFF1B263B), Color(0xCC1B263B)]),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: p.accent.withValues(alpha: 0.2)),
          ),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(Icons.smart_toy_outlined, color: p.accent, size: 28),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      children: [
                        Text(_t('commandCenter', 'GeoNutria AI Engine'),
                            style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900)),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: p.leaf.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text('ONLINE', style: TextStyle(color: p.leaf, fontSize: 9, fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(_t('commandDesc', 'Configure your data streams below for a comprehensive agricultural synthesis.'),
                        style: const TextStyle(color: Color(0xFFD1D5DB), fontSize: 12)),
                  ],
                ),
              ),
            ],
          ),
        ),
        section('', [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: Icon(Icons.person_outline, color: p.accent),
            title: Text(_t('includeUserInfo', 'User Profile'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
            value: st.includeUserInfo,
            activeThumbColor: p.leaf,
            onChanged: cubit.setIncludeUserInfo,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: Icon(Icons.cloud_outlined, color: p.leaf),
            title: Text(_t('macroWeatherData', 'Macro Weather'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
            value: st.includeMacroWeather,
            activeThumbColor: p.leaf,
            onChanged: cubit.setIncludeMacroWeather,
          ),
        ]),
        section('Field Diagnostics', [
          select(ConsultGroup.devices, Icons.memory, p.accent, 'deviceData', 'IoT Sensors', o.devices),
          select(ConsultGroup.soilScans, Icons.science_outlined, const Color(0xFFF59E0B), 'soilAnalysis', 'Soil Scans', o.soilScans),
        ]),
        section('Crops & Predictions', [
          select(ConsultGroup.leafScans, Icons.eco_outlined, p.leaf, 'leafDoctor', 'Leaf Doctor', o.leafScans),
          select(ConsultGroup.cropRecs, Icons.spa_outlined, const Color(0xFF10B981), 'cropRec', 'Crop Rec', o.cropRecs),
          select(ConsultGroup.yieldPreds, Icons.bar_chart, const Color(0xFF3B82F6), 'cropYield', 'Yield Pred', o.yieldPreds),
        ]),
        section('Macro Level', [
          select(ConsultGroup.satellites, Icons.satellite_alt_outlined, const Color(0xFF6366F1), 'satelliteAnalysis', 'Satellite', o.satellites),
          select(ConsultGroup.aerialPalms, Icons.photo_camera_outlined, const Color(0xFF14B8A6), 'aerialPalms', 'Aerial', o.aerialPalms),
        ]),
        const SizedBox(height: 12),
        Center(
          child: FilledButton.icon(
            onPressed: st.loading ? null : () => cubit.startAnalysis(_langCode),
            style: FilledButton.styleFrom(
              backgroundColor: p.accent,
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
              shape: const StadiumBorder(),
            ),
            icon: const Icon(Icons.monitor_heart_outlined, size: 18),
            label: Text(_t('startBtn', 'Analyze Life & Sensors'), style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
        ),
      ],
    );
  }

  Widget _message(BuildContext context, ChatMessage m, int index) {
    final p = context.palette;
    if (m.isUser) {
      return Align(
        alignment: AlignmentDirectional.centerEnd,
        child: Container(
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.8),
          margin: const EdgeInsets.only(bottom: 24),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: p.leaf, borderRadius: BorderRadius.circular(20)),
          child: Text(
            index == 0
                ? context.l('Data parameters selected. Requesting comprehensive synthesis...', 'تم سحب الـبيانات وتجهيزها للتحليل..')
                : m.content,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500, height: 1.5),
          ),
        ),
      );
    }
    if (m.content == ConsultantCubit.highTraffic) {
      return Container(
        margin: const EdgeInsets.symmetric(vertical: 16),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF1F2),
          border: Border.all(color: const Color(0xFFFECDD3)),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(m.content,
            textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFE11D48), fontWeight: FontWeight.w500)),
      );
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      padding: const EdgeInsetsDirectional.only(start: 14),
      decoration: BoxDecoration(
        border: BorderDirectional(start: BorderSide(color: p.accent, width: 3)),
      ),
      child: MarkdownBody(data: m.content, selectable: true),
    );
  }
}
