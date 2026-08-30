import 'package:flutter/material.dart';

import '../data/known_places.dart';

/// A text field that suggests known place names as the user types,
/// matched anywhere in the name (not just the start) so "giri" still
/// finds "Ananthagiri Hills".
///
/// Wraps RawAutocomplete rather than Autocomplete specifically because
/// it accepts an external TextEditingController - the caller's
/// existing controller keeps working exactly as before (read at
/// submit time, validated, etc.), this only adds a suggestion
/// dropdown on top of it.
class PlaceAutocompleteField extends StatelessWidget {
  final TextEditingController controller;
  final InputDecoration decoration;

  const PlaceAutocompleteField({
    super.key,
    required this.controller,
    required this.decoration,
  });

  @override
  Widget build(BuildContext context) {
    return RawAutocomplete<String>(
      textEditingController: controller,
      focusNode: FocusNode(),
      optionsBuilder: (TextEditingValue value) {
        final query = value.text.trim().toLowerCase();

        if (query.isEmpty) return const Iterable<String>.empty();

        return knownPlaces.where(
          (place) => place.toLowerCase().contains(query),
        );
      },
      onSelected: (selection) => controller.text = selection,
      fieldViewBuilder: (context, fieldController, fieldFocusNode, onSubmit) {
        return TextField(
          controller: fieldController,
          focusNode: fieldFocusNode,
          decoration: decoration,
        );
      },
      optionsViewBuilder: (context, onSelected, options) {
        return Align(
          alignment: Alignment.topLeft,
          child: Material(
            elevation: 4,
            borderRadius: BorderRadius.circular(15),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 220),
              child: ListView.builder(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                itemCount: options.length,
                itemBuilder: (context, index) {
                  final option = options.elementAt(index);

                  return ListTile(
                    dense: true,
                    leading: const Icon(
                      Icons.location_on_outlined,
                      size: 20,
                      color: Colors.grey,
                    ),
                    title: Text(option),
                    onTap: () => onSelected(option),
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }
}
