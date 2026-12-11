import 'package:flutter/material.dart';

import '../../../core/config/app_themes.dart';
import '../../../core/localization/web_t.dart';

/// Port of the web `components/PaywallPopup.js`: shown on any HTTP 402
/// (`credits-depleted`). "Top up now" routes to the billing screen; the
/// backdrop, the back button and "Not now" close it.
class PaywallPopup extends StatelessWidget {
  const PaywallPopup({super.key, required this.onTopUp});

  final VoidCallback onTopUp;

  static Future<void> show(
    BuildContext context, {
    required VoidCallback onTopUp,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: true,
      builder: (_) => PaywallPopup(onTopUp: onTopUp),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 448),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: p.accent.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.error_outline, size: 40, color: p.accent),
              ),
              const SizedBox(height: 20),
              Text(
                context.l('Out of AI credits', 'رصيد الذكاء خلص'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 12),
              Text(
                context.l(
                  'You do not have enough credits for this feature. Top up to keep using the smart farm assistant.',
                  'رصيدك مش كفاية لتشغيل الميزة دي. اشحن رصيدك وكمّل استخدام مساعد المزرعة الذكي.',
                ),
                textAlign: TextAlign.center,
                style: TextStyle(color: scheme.onSurfaceVariant, height: 1.5, fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: p.accent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () {
                    Navigator.of(context).pop();
                    onTopUp();
                  },
                  icon: const Icon(Icons.account_balance_wallet_outlined, size: 20),
                  label: Text(
                    context.l('Top up now', 'اشحن الرصيد'),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(
                    context.l('Not now', 'مش دلوقتي'),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
