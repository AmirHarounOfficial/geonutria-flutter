import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../localization/web_t.dart';
import '../validation/validation_rules.dart';

/// Port of web `components/ui/ValidatedInput.js`: a number field validated
/// against the smart range for [fieldKey]; the border turns rose (error),
/// amber (warning) or emerald (valid and touched) and the message shows under
/// the field. Like the web, validation is display-only unless the screen
/// chooses to block on [isFormValid].
class ValidatedNumberField extends StatefulWidget {
  const ValidatedNumberField({
    super.key,
    required this.fieldKey,
    required this.controller,
    required this.label,
    this.unit,
    this.onChanged,
    this.allowNegative = false,
    this.enabled = true,
    this.hint,
  });

  final String fieldKey;
  final TextEditingController controller;
  final String label;
  final String? unit;
  final String? hint;
  final ValueChanged<String>? onChanged;
  final bool allowNegative;
  final bool enabled;

  @override
  State<ValidatedNumberField> createState() => _ValidatedNumberFieldState();
}

class _ValidatedNumberFieldState extends State<ValidatedNumberField> {
  bool _touched = false;

  @override
  Widget build(BuildContext context) {
    final text = widget.controller.text;
    final show = _touched || text.isNotEmpty;
    final res = show
        ? validateField(widget.fieldKey, text, lang: context.isArabic ? 'ar' : 'en')
        : FieldResult.valid;
    final color = !show
        ? null
        : res.isError
            ? const Color(0xFFE11D48)
            : res.isWarning
                ? const Color(0xFFF59E0B)
                : (_touched ? const Color(0xFF10B981) : null);
    OutlineInputBorder? border(double w) => color == null
        ? null
        : OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: color, width: w),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: widget.controller,
          enabled: widget.enabled,
          keyboardType: TextInputType.numberWithOptions(decimal: true, signed: widget.allowNegative),
          inputFormatters: [
            // Blocks `e E +` (and `-` unless negatives are allowed), as the web does.
            FilteringTextInputFormatter.deny(RegExp(widget.allowNegative ? r'[eE+]' : r'[eE+\-]')),
          ],
          decoration: InputDecoration(
            labelText: widget.label,
            hintText: widget.hint,
            suffixText: widget.unit,
            enabledBorder: border(1.5),
            focusedBorder: border(2),
          ),
          onChanged: (v) {
            setState(() => _touched = true);
            widget.onChanged?.call(v);
          },
          onTapOutside: (_) => FocusScope.of(context).unfocus(),
        ),
        if (show && res.message.isNotEmpty)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 8, top: 4),
            child: Text(res.message, style: TextStyle(fontSize: 12, color: color)),
          ),
      ],
    );
  }
}

/// Live ticks for the server password rules (web `PasswordRules.jsx`).
class PasswordRulesView extends StatelessWidget {
  const PasswordRulesView({super.key, required this.value});
  final String value;

  @override
  Widget build(BuildContext context) {
    final rules = [
      (passwordHasLength(value), context.l('8 characters or more', '8 أحرف أو أكثر')),
      (passwordHasLetter(value), context.l('Has letters', 'فيها حروف')),
      (passwordHasDigit(value), context.l('Has numbers', 'فيها أرقام')),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 16,
        runSpacing: 4,
        children: [
          for (final (ok, text) in rules)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.check_circle, size: 16, color: ok ? const Color(0xFF10B981) : Colors.grey),
                const SizedBox(width: 4),
                Text(text, style: TextStyle(fontSize: 12, color: ok ? const Color(0xFF10B981) : Colors.grey)),
              ],
            ),
        ],
      ),
    );
  }
}
