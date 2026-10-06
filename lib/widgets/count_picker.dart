import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/glass_theme.dart';

/// Pick a number with − and +, or type it: "How many can join?".
///
/// Any whole number from [min] to [max] - not a short list of fixed
/// choices. The owner decides what a number is allowed to be (a Premium
/// check, say) in [onChanged] and passes the settled number back in as
/// [value]; the box then shows that.
class CountPicker extends StatefulWidget {
  const CountPicker({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.helperText,
  });

  final String label;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;
  final String? helperText;

  @override
  State<CountPicker> createState() => _CountPickerState();
}

class _CountPickerState extends State<CountPicker> {
  late final TextEditingController _text = TextEditingController(
    text: "${widget.value}",
  );
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    // Leaving the box empty or out of range puts the real number back.
    _focus.addListener(() {
      if (!_focus.hasFocus) _showValue();
    });
  }

  @override
  void didUpdateWidget(CountPicker old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value && "${widget.value}" != _text.text) {
      _showValue();
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _showValue() {
    _text.text = "${widget.value}";
    _text.selection = TextSelection.collapsed(offset: _text.text.length);
  }

  void _step(int by) {
    final next = (widget.value + by).clamp(widget.min, widget.max);
    if (next != widget.value) widget.onChanged(next);
  }

  void _typed(String raw) {
    final n = int.tryParse(raw);
    if (n == null) return;
    widget.onChanged(n.clamp(widget.min, widget.max));
  }

  Widget _button(IconData icon, VoidCallback? onTap) {
    return SizedBox(
      width: 48,
      height: 48,
      child: IconButton.outlined(
        onPressed: onTap,
        icon: Icon(icon),
        color: context.glass.brand,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: context.glass.ink2,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            _button(
              Icons.remove,
              widget.value > widget.min ? () => _step(-1) : null,
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: 76,
              child: TextField(
                controller: _text,
                focusNode: _focus,
                textAlign: TextAlign.center,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(3),
                ],
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                onChanged: _typed,
                onSubmitted: (_) => _showValue(),
              ),
            ),
            const SizedBox(width: 10),
            _button(
              Icons.add,
              widget.value < widget.max ? () => _step(1) : null,
            ),
          ],
        ),
        if (widget.helperText != null) ...[
          const SizedBox(height: 6),
          Text(
            widget.helperText!,
            style: TextStyle(fontSize: 11.5, color: context.glass.ink2),
          ),
        ],
      ],
    );
  }
}
