import 'package:flutter/material.dart';

import '../data/india_places.dart';
import '../theme/look.dart';

/// A text box for a place that suggests places as you type (Lokesh,
/// 21 Oct 2026, Start a squad's Destination: "suggest places as I type").
/// The suggestions come from Batasari's own list of Indian places, on
/// the phone, so they show at once. Any words still work - tapping a
/// suggestion only fills the box.
class PlaceField extends StatefulWidget {
  const PlaceField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.validator,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final FormFieldValidator<String>? validator;

  @override
  State<PlaceField> createState() => _PlaceFieldState();
}

class _PlaceFieldState extends State<PlaceField> {
  final FocusNode _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  static Iterable<IndiaPlace> _suggest(TextEditingValue value) {
    final q = value.text.trim();
    if (q.length < 2) return const [];

    final found = searchIndiaPlaces(q, limit: 6);

    // The place is already in the box: nothing more to offer.
    if (found.length == 1 &&
        found.first.name.toLowerCase() == q.toLowerCase()) {
      return const [];
    }
    return found;
  }

  @override
  Widget build(BuildContext context) {
    final l = context.look;

    return LayoutBuilder(
      builder: (context, box) => RawAutocomplete<IndiaPlace>(
        textEditingController: widget.controller,
        focusNode: _focus,
        optionsBuilder: _suggest,
        displayStringForOption: (p) => p.name,
        fieldViewBuilder: (context, controller, focus, onSubmitted) =>
            TextFormField(
              controller: controller,
              focusNode: focus,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: widget.label,
                hintText: widget.hint,
              ),
              validator: widget.validator,
              onFieldSubmitted: (_) => onSubmitted(),
            ),
        optionsViewBuilder: (context, onSelected, options) => Align(
          alignment: Alignment.topLeft,
          child: Material(
            elevation: 6,
            color: l.surface,
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: 290,
                maxWidth: box.maxWidth,
              ),
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 6),
                shrinkWrap: true,
                children: [
                  for (final p in options)
                    ListTile(
                      dense: true,
                      leading: Icon(Icons.place_outlined, color: l.navy),
                      title: Text(
                        p.name,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: l.ink,
                        ),
                      ),
                      subtitle: Text(
                        p.subtitle,
                        style: TextStyle(fontSize: 12.5, color: l.soft),
                      ),
                      onTap: () => onSelected(p),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
