import 'dart:async';

import 'package:flutter/material.dart';

import '../data/place_coordinates.dart';
import '../services/place_search_service.dart';
import '../services/user_location.dart';
import '../theme/look.dart';

/// "Where to meet" in Plan a day out: places in and around the plan's
/// city as you type - a landmark, a mall, a metro station, a temple, an
/// area. It used to offer other cities (Lokesh, 24 Oct 2026: "not showing
/// accurately"). Any words still work - tapping a suggestion only fills
/// the box.
class MeetPlaceField extends StatefulWidget {
  const MeetPlaceField({
    super.key,
    required this.controller,
    required this.city,
    this.validator,
  });

  final TextEditingController controller;

  /// The plan's city box: where to look.
  final TextEditingController city;
  final FormFieldValidator<String>? validator;

  @override
  State<MeetPlaceField> createState() => _MeetPlaceFieldState();
}

class _MeetPlaceFieldState extends State<MeetPlaceField> {
  final FocusNode _focus = FocusNode();

  /// A search is on its way.
  bool _looking = false;

  /// The suggestion just tapped: the box now says it, and that is not a
  /// new search.
  String? _picked;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  /// Where the plan's city is - or, with no city the app knows, where
  /// the traveller is.
  ({double lat, double lng})? get _around {
    final city = positionOf(widget.city.text.trim());

    return city != null
        ? (lat: city.$1, lng: city.$2)
        : UserLocation.position.value;
  }

  Future<Iterable<FoundPlace>> _suggest(TextEditingValue value) async {
    final q = value.text.trim();
    final around = _around;

    if (q.length < 2 || around == null || q == _picked) return const [];

    // A pause in the typing first: one search per pause, not per letter.
    await Future<void>.delayed(const Duration(milliseconds: 280));
    if (!mounted || widget.controller.text.trim() != q) return const [];

    setState(() => _looking = true);

    final found = await PlaceSearchService.near(
      q,
      lat: around.lat,
      lng: around.lng,
    );

    if (mounted) setState(() => _looking = false);

    // The place is already in the box: nothing more to offer.
    if (found.length == 1 &&
        found.first.name.toLowerCase() == q.toLowerCase()) {
      return const [];
    }

    return found;
  }

  static IconData _iconFor(String kind) => switch (kind) {
    "Metro station" || "Station" || "Railway station" => Icons.train_outlined,
    "Bus station" => Icons.directions_bus_outlined,
    "Airport" => Icons.flight_outlined,
    "Mall" || "Market" || "Department store" => Icons.storefront_outlined,
    "Temple" ||
    "Jain temple" ||
    "Gurudwara" ||
    "Buddhist site" ||
    "Mosque" ||
    "Church" ||
    "Dargah" ||
    "Place of worship" => Icons.temple_hindu_outlined,
    "Area" || "City" || "Town" || "Village" => Icons.location_city_outlined,
    "Park" || "Garden" || "Lake" || "Nature reserve" => Icons.park_outlined,
    "Restaurant" || "Café" || "Quick bites" => Icons.restaurant_outlined,
    "Cinema" => Icons.movie_outlined,
    "Monument" ||
    "Fort" ||
    "Palace" ||
    "Museum" ||
    "Heritage site" ||
    "Attraction" => Icons.account_balance_outlined,
    _ => Icons.place_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final l = context.look;

    return LayoutBuilder(
      builder: (context, box) => RawAutocomplete<FoundPlace>(
        textEditingController: widget.controller,
        focusNode: _focus,
        optionsBuilder: _suggest,
        displayStringForOption: (p) => p.name,
        onSelected: (p) {
          _picked = p.name;
          _focus.unfocus();
        },
        fieldViewBuilder: (context, controller, focus, onSubmitted) =>
            TextFormField(
              controller: controller,
              focusNode: focus,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: "Where to meet",
                hintText: "e.g. Charminar, Inorbit Mall, a metro station",
                helperText: "Pick a busy public place to meet.",
                suffixIcon: _looking
                    ? const Padding(
                        padding: EdgeInsets.all(14),
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : null,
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
                maxHeight: 320,
                maxWidth: box.maxWidth,
              ),
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 6),
                shrinkWrap: true,
                children: [
                  for (final p in options)
                    ListTile(
                      dense: true,
                      leading: Icon(_iconFor(p.kind), color: l.navy),
                      title: Text(
                        p.name,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: l.ink,
                        ),
                      ),
                      subtitle: Text(
                        [p.kind, ?p.area].join(" · "),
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
