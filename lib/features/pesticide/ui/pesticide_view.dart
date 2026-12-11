import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/config/app_themes.dart';
import '../../../core/localization/web_t.dart';
import '../../../core/widgets/global_context_bar.dart';
import '../bloc/pesticide_cubit.dart';
import '../data/pesticide_models.dart';
import 'widgets/material_picker_sheet.dart';
import 'widgets/pesticide_chat_bubble.dart';
import 'widgets/pesticide_type_icon.dart';

/// Port of the web `views/PesticideRecommenderView.js` ("Smart Pesticide Advisor").
class PesticideView extends StatefulWidget {
  const PesticideView({super.key});

  @override
  State<PesticideView> createState() => _PesticideViewState();
}

class _PesticideViewState extends State<PesticideView> {
  final _caseCtrl = TextEditingController();
  final _followCtrl = TextEditingController();
  final _chatScroll = ScrollController();
  final _chatCardKey = GlobalKey();
  bool _autoScroll = true;
  bool? _wasArabic;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ar = context.isArabic;
    if (_wasArabic != null && _wasArabic != ar) {
      // Language switch: translate the conversation already on screen
      context.read<PesticideCubit>().translateAll(ar ? 'ar' : 'en');
    }
    _wasArabic = ar;
  }

  @override
  void dispose() {
    _caseCtrl.dispose();
    _followCtrl.dispose();
    _chatScroll.dispose();
    super.dispose();
  }

  void _followBottom() {
    if (!_autoScroll) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_chatScroll.hasClients) _chatScroll.jumpTo(_chatScroll.position.maxScrollExtent);
    });
  }

  void _startConsultation() {
    final cubit = context.read<PesticideCubit>();
    if (cubit.state.caseBlank) return;
    setState(() => _autoScroll = true);
    cubit.firstAsk();
    // Web `revealOnPhone`: bring the chat card into view.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _chatCardKey.currentContext;
      if (ctx != null) Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 350), alignment: 0.02);
    });
  }

  void _sendFollowUp([String? override]) {
    final cubit = context.read<PesticideCubit>();
    final text = override ?? _followCtrl.text;
    if (text.trim().isEmpty || cubit.state.loading) return;
    setState(() => _autoScroll = true);
    cubit.followUp(text);
    if (override == null) _followCtrl.clear();
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<PesticideCubit, PesticideState>(
      listenWhen: (a, b) =>
          a.chat != b.chat || a.streamingContent != b.streamingContent || a.streamingThinking != b.streamingThinking,
      listener: (_, _) => _followBottom(),
      builder: (context, s) => ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 40),
        children: [
          _header(context, s),
          const SizedBox(height: 16),
          const GlobalContextBar(),
          const SizedBox(height: 16),
          _form(context, s),
          const SizedBox(height: 20),
          _chat(context, s),
        ],
      ),
    );
  }

  // ── Header ───────────────────────────────────────────────────────────────
  Widget _header(BuildContext context, PesticideState s) {
    final scheme = Theme.of(context).colorScheme;
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('🧪 ${context.l('Smart Pesticide Advisor', 'استشاري المبيدات الذكي')}',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(
            context.l('4700+ registered pesticides • Specialized AI consultant', 'قاعدة بيانات +4700 مبيد زراعي مسجل • ذكاء اصطناعي متخصص'),
            style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
          ),
        ]),
      ),
      if (s.hasChatStarted)
        OutlinedButton.icon(
          onPressed: context.read<PesticideCubit>().resetChat,
          style: OutlinedButton.styleFrom(
            foregroundColor: scheme.onSurfaceVariant,
            minimumSize: const Size(0, 40),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
          ),
          icon: const Icon(Icons.restart_alt, size: 14),
          label: Text(context.l('New Chat', 'محادثة جديدة')),
        ),
    ]);
  }

  BoxDecoration _card(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return BoxDecoration(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
    );
  }

  Widget _label(BuildContext context, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
      );

  // ── Left form ───────────────────────────────────────────────────────────
  Widget _form(BuildContext context, PesticideState s) {
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    final cubit = context.read<PesticideCubit>();
    final isAr = context.isArabic;
    if (_caseCtrl.text != s.userCase) _caseCtrl.text = s.userCase;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _card(context),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(Icons.auto_awesome, size: 18, color: p.leaf),
          const SizedBox(width: 8),
          Text(context.l('Search Criteria', 'معايير البحث'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        ]),
        const SizedBox(height: 16),

        // Pesticide type cards
        _label(context, context.l('Pesticide Type (multi-select)', 'نوع المبيد (يمكن اختيار أكثر من نوع)')),
        Row(children: [
          for (final t in pesticideTypes) ...[
            Expanded(child: _typeCard(context, t, s.types.contains(t.id), isAr)),
            if (t != pesticideTypes.last) const SizedBox(width: 8),
          ],
        ]),
        const SizedBox(height: 8),
        Wrap(spacing: 4, runSpacing: 4, children: [
          for (final id in s.types)
            if (pesticideTypeById(id) case final t?)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  gradient: LinearGradient(colors: PesticideTypeStyle.of(id).gradient),
                ),
                child: Text(isAr ? t.labelAr : t.labelEn,
                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white)),
              ),
        ]),
        const SizedBox(height: 16),

        // Problem description
        _label(context, context.l('Problem Description', 'وصف المشكلة')),
        TextField(
          controller: _caseCtrl,
          minLines: 3,
          maxLines: 3,
          onChanged: cubit.setUserCase,
          decoration: InputDecoration(
            hintText: context.l('e.g. Severe aphid attack on wheat...', 'مثال: عندي إصابة شديدة بالمن في محصول القمح...'),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            isDense: true,
          ),
        ),
        const SizedBox(height: 16),

        // Active ingredient + AI suggest
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: scheme.onSurface.withValues(alpha: 0.03),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(context.l('Active Ingredient', 'المادة الفعالة'), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Row(children: [
              if (s.picked.isNotEmpty || s.types.isNotEmpty) ...[
                OutlinedButton.icon(
                  onPressed: cubit.resetSelection,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: scheme.error,
                    backgroundColor: scheme.error.withValues(alpha: 0.08),
                    side: BorderSide(color: scheme.error.withValues(alpha: 0.3)),
                    minimumSize: const Size(0, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                  icon: const Icon(Icons.restart_alt, size: 14),
                  label: Text(context.l('Reset', 'إعادة ضبط')),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: (s.suggestLoading || s.caseBlank || s.materialsLoading) ? null : cubit.aiSuggest,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: p.accent,
                    backgroundColor: p.accent.withValues(alpha: 0.1),
                    side: BorderSide(color: p.accent.withValues(alpha: 0.25)),
                    minimumSize: const Size(0, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                  icon: s.suggestLoading
                      ? SizedBox(width: 13, height: 13, child: CircularProgressIndicator(strokeWidth: 2, color: p.accent))
                      : const Icon(Icons.auto_fix_high, size: 14),
                  label: Text(
                    s.suggestLoading ? context.l('Thinking...', 'بفكر...') : context.l('AI Pick Type + Material', 'AI اختيار النوع + المادة'),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ]),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              child: s.suggestThinking.isEmpty
                  ? const SizedBox(width: double.infinity)
                  : Container(
                      margin: const EdgeInsets.only(top: 8),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.purple.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.purple.withValues(alpha: 0.3)),
                      ),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Icon(Icons.psychology_outlined, size: 14, color: Colors.purple),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            s.suggestThinking.length > 200 ? s.suggestThinking.substring(s.suggestThinking.length - 200) : s.suggestThinking,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 10, fontFamily: 'monospace', color: Colors.purple),
                          ),
                        ),
                      ]),
                    ),
            ),
            const SizedBox(height: 8),
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: s.materialsLoading
                  ? null
                  : () async {
                      final picked = await showMaterialPicker(context, s.dropdownMaterials);
                      if (picked != null) cubit.addMaterial(picked);
                    },
              child: InputDecorator(
                isEmpty: true,
                decoration: InputDecoration(
                  isDense: true,
                  enabled: !s.materialsLoading,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  suffixIcon: const Icon(Icons.arrow_drop_down),
                ),
                child: Text(
                  s.materialsLoading ? '...' : context.l('🔍 Select active ingredient...', '🔍 اختر مادة فعالة...'),
                  style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant),
                ),
              ),
            ),
            if (s.picked.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final m in s.picked) _materialTag(context, m, s.newlyAdded.contains(m), () => cubit.removeMaterial(m)),
              ]),
            ],
          ]),
        ),
        const SizedBox(height: 16),

        // Formulation groups
        _label(context, context.l('Formulation (optional)', 'شكل المبيد (اختياري)')),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final g in formulationGroups)
            FilterChip(
              selected: s.selectedGroups.contains(g.id),
              showCheckmark: false,
              onSelected: (_) => cubit.toggleGroup(g.id),
              label: Text('${g.emoji} ${isAr ? g.labelAr : g.labelEn}', style: const TextStyle(fontSize: 13)),
              selectedColor: p.accent.withValues(alpha: 0.18),
              side: BorderSide(color: s.selectedGroups.contains(g.id) ? p.accent : scheme.outlineVariant),
            ),
        ]),
        const SizedBox(height: 18),

        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: p.accent,
            minimumSize: const Size.fromHeight(52),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onPressed: (s.loading || s.caseBlank) ? null : _startConsultation,
          child: s.loading
              ? Row(mainAxisSize: MainAxisSize.min, children: [
                  const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white)),
                  const SizedBox(width: 10),
                  Text(context.l('Analyzing...', 'جاري التحليل...'), style: const TextStyle(fontWeight: FontWeight.bold)),
                ])
              : Text('🧪 ${context.l('Start Consultation', 'ابدأ الاستشارة')}',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
        ),
      ]),
    );
  }

  Widget _typeCard(BuildContext context, PesticideType t, bool sel, bool isAr) {
    final style = PesticideTypeStyle.of(t.id);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => context.read<PesticideCubit>().toggleType(t.id),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: sel ? LinearGradient(colors: style.gradient, begin: Alignment.topLeft, end: Alignment.bottomRight) : null,
            color: sel ? null : style.color.withValues(alpha: 0.08),
            border: Border.all(color: sel ? Colors.transparent : style.color.withValues(alpha: 0.5), width: 2),
            boxShadow: sel ? [BoxShadow(color: style.color.withValues(alpha: 0.5), blurRadius: 20, spreadRadius: 3)] : null,
          ),
          child: Stack(children: [
            Column(mainAxisSize: MainAxisSize.min, children: [
              Center(child: PesticideTypeIcon(typeId: t.id, color: sel ? Colors.white : style.color)),
              const SizedBox(height: 4),
              Text(
                isAr ? t.labelAr : t.labelEn,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: sel ? Colors.white : null),
              ),
            ]),
            if (sel)
              PositionedDirectional(
                top: -2,
                end: 0,
                child: Container(
                  width: 18,
                  height: 18,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.3), shape: BoxShape.circle),
                  child: const Text('✓', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Colors.white)),
                ),
              ),
          ]),
        ),
      ),
    );
  }

  Widget _materialTag(BuildContext context, String label, bool isNew, VoidCallback onRemove) {
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    return TweenAnimationBuilder<double>(
      key: ValueKey('$label-$isNew'),
      tween: Tween(begin: isNew ? 0 : 1, end: 1),
      duration: Duration(milliseconds: isNew ? 1600 : 1),
      builder: (context, t, child) {
        // Pulsing glow while newly added (web GlowingMaterialTag)
        final glow = isNew ? (math.sin(t * math.pi * 6).abs()) : 0.0;
        return Transform.scale(
          scale: isNew ? (t < 0.1 ? t * 11.5 : (t < 0.3 ? 1.15 - (t - 0.1) * 0.75 : 1)) : 1,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              boxShadow: glow > 0 ? [BoxShadow(color: p.accent.withValues(alpha: 0.9 * glow), blurRadius: 18 * glow)] : null,
            ),
            child: child,
          ),
        );
      },
      child: Container(
        padding: const EdgeInsetsDirectional.only(start: 12, end: 2, top: 2, bottom: 2),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: p.accent.withValues(alpha: 0.4)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(width: 4),
          InkResponse(
            onTap: onRemove,
            radius: 18,
            child: Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: scheme.error.withValues(alpha: 0.08), shape: BoxShape.circle),
              child: Icon(Icons.close, size: 15, color: scheme.error),
            ),
          ),
        ]),
      ),
    );
  }

  // ── Right chat card ─────────────────────────────────────────────────────
  Widget _chat(BuildContext context, PesticideState s) {
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    final cubit = context.read<PesticideCubit>();
    final height = math.max(460.0, MediaQuery.of(context).size.height * 0.75);
    final dotColor = s.loading ? p.accent : (s.hasChatStarted ? Colors.green : scheme.outlineVariant);

    return Container(
      key: _chatCardKey,
      height: height,
      decoration: _card(context),
      clipBehavior: Clip.antiAlias,
      child: Column(children: [
        // Header
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: scheme.onSurface.withValues(alpha: 0.03),
            border: Border(bottom: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5))),
          ),
          child: Row(children: [
            Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [p.accent, p.leaf])),
              child: const Text('🤖', style: TextStyle(fontSize: 15)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('AgriBot', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                Text(context.l('Agricultural Pesticide Advisor', 'مستشار المبيدات الزراعي'),
                    style: TextStyle(fontSize: 10, color: scheme.onSurfaceVariant)),
              ]),
            ),
            if (s.hasChatStarted)
              IconButton(
                tooltip: context.l('Reset Chat', 'إعادة ضبط المحادثة'),
                onPressed: cubit.resetChat,
                icon: Icon(Icons.restart_alt, size: 18, color: scheme.error),
              ),
            const SizedBox(width: 6),
            Container(width: 8, height: 8, decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle)),
          ]),
        ),

        // Messages
        Expanded(
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n is ScrollUpdateNotification && n.dragDetails != null) {
                final atBottom = n.metrics.maxScrollExtent - n.metrics.pixels < 50;
                if (atBottom != _autoScroll) setState(() => _autoScroll = atBottom);
              }
              return false;
            },
            child: !s.hasChatStarted
                ? Center(
                    child: Opacity(
                      opacity: 0.5,
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Container(
                            width: 80,
                            height: 80,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(shape: BoxShape.circle, color: scheme.surfaceContainerHighest),
                            child: const Text('🧪', style: TextStyle(fontSize: 36)),
                          ),
                          const SizedBox(height: 14),
                          Text(context.l('Start Your Consultation', 'ابدأ الاستشارة'),
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 4),
                          Text(
                            context.l('Describe your problem, use AI to pick ingredients, then press Start.',
                                'اكتب مشكلتك، استخدم AI لاختيار المواد الفعالة، ثم اضغط "ابدأ الاستشارة".'),
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant, height: 1.5),
                          ),
                        ]),
                      ),
                    ),
                  )
                : ListView(
                    controller: _chatScroll,
                    padding: const EdgeInsets.all(14),
                    children: [
                      for (var i = 0; i < s.chat.length; i++) ...[
                        PesticideChatBubble(
                          key: ValueKey('msg-$i-${s.chat[i].content.hashCode}'),
                          isAI: s.chat[i].isAssistant,
                          content: s.chat[i].content,
                          thinking: s.chat[i].thinking,
                          suggestedActions: s.chat[i].suggestedActions,
                          onActionClick: _sendFollowUp,
                          onTranslate: s.chat[i].isAssistant ? () => cubit.translateMessage(i) : null,
                          onRegenerate: () {
                            setState(() => _autoScroll = true);
                            cubit.regenerateLast();
                          },
                          isLast: i == s.chat.length - 1 && !s.loading,
                        ),
                        const SizedBox(height: 16),
                      ],
                      if (s.loading)
                        PesticideChatBubble(
                          isAI: true,
                          content: s.streamingContent,
                          thinking: s.streamingThinking,
                          isStreaming: true,
                        ),
                    ],
                  ),
          ),
        ),

        // Follow-up input
        if (s.hasChatStarted && !s.loading)
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5)))),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                child: TextField(
                  controller: _followCtrl,
                  minLines: 1,
                  maxLines: 3,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _sendFollowUp(),
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: context.l('💬 Reply to the advisor... (Enter to send)', '💬 ردّ على الاستشاري... (Enter للإرسال)'),
                    isDense: true,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 46,
                height: 46,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: p.accent,
                    padding: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: _followCtrl.text.trim().isEmpty ? null : () => _sendFollowUp(),
                  child: const Icon(Icons.send, size: 18),
                ),
              ),
            ]),
          ),
      ]),
    );
  }
}
