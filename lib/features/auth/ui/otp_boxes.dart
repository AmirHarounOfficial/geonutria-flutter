import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/config/app_themes.dart';

/// One box per digit (web `OtpBoxes`): digits only, max 6. Typing, deleting
/// and pasting move between the boxes. A single transparent field sits over
/// the boxes so the keyboard, paste and SMS/e-mail one-time-code autofill all
/// behave natively.
class OtpBoxes extends StatefulWidget {
  const OtpBoxes({
    super.key,
    required this.value,
    required this.onChanged,
    required this.label,
    this.autoFocus = false,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final String label;
  final bool autoFocus;

  @override
  State<OtpBoxes> createState() => _OtpBoxesState();
}

class _OtpBoxesState extends State<OtpBoxes> {
  late final TextEditingController _ctl = TextEditingController(text: _clean(widget.value));
  final _focus = FocusNode();

  static String _clean(String v) {
    final d = v.replaceAll(RegExp(r'\D'), '');
    return d.length > 6 ? d.substring(0, 6) : d;
  }

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void didUpdateWidget(covariant OtpBoxes old) {
    super.didUpdateWidget(old);
    final v = _clean(widget.value);
    if (v != _ctl.text) {
      _ctl.value = TextEditingValue(text: v, selection: TextSelection.collapsed(offset: v.length));
    }
  }

  @override
  void dispose() {
    _ctl.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = context.palette.accent;
    final code = _ctl.text;
    return Semantics(
      label: widget.label,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Stack(
          children: [
            Row(
              children: [
                for (var i = 0; i < 6; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: AspectRatio(
                      aspectRatio: 0.85,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: i < code.length
                              ? accent.withValues(alpha: 0.08)
                              : scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            width: 2,
                            color: _focus.hasFocus && i == (code.length < 6 ? code.length : 5)
                                ? accent
                                : (i < code.length
                                    ? accent.withValues(alpha: 0.5)
                                    : scheme.outlineVariant),
                          ),
                        ),
                        child: Text(
                          i < code.length ? code[i] : '',
                          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            Positioned.fill(
              child: Opacity(
                opacity: 0,
                child: TextField(
                  controller: _ctl,
                  focusNode: _focus,
                  autofocus: widget.autoFocus,
                  keyboardType: TextInputType.number,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  showCursor: false,
                  enableInteractiveSelection: true,
                  maxLength: 6,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  decoration: const InputDecoration(
                    counterText: '',
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                  ),
                  onChanged: (v) {
                    setState(() {});
                    widget.onChanged(v);
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
