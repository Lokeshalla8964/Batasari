import 'package:flutter/material.dart';

import '../data/india_places.dart';
import '../services/place_service.dart';
import '../theme/app_theme.dart';

/// A place field that suggests places across India as you type - "Go"
/// → Goa, Gokarna - with the state and what kind of place it is.
///
/// Before anything is typed it offers what's trending on Batasari
/// (places with the most upcoming trips), or, when nothing is posted
/// yet, a few popular picks labelled as such. Any text is still
/// accepted: the list helps, it doesn't restrict.
class PlaceSearchField extends StatefulWidget {
  const PlaceSearchField({
    super.key,
    required this.controller,
    this.decoration,
    this.validator,
    this.onSelected,
    this.onChanged,
  });

  final TextEditingController controller;
  final InputDecoration? decoration;
  final FormFieldValidator<String>? validator;

  /// A suggestion was picked.
  final ValueChanged<String>? onSelected;

  /// The text changed by typing.
  final ValueChanged<String>? onChanged;

  @override
  State<PlaceSearchField> createState() => _PlaceSearchFieldState();
}

class _Option {
  final String name;
  final String subtitle;
  final IconData icon;

  /// Shown above the first option: "Trending now" / "Popular in India".
  final String? header;

  const _Option(this.name, this.subtitle, this.icon, {this.header});
}

IconData _iconFor(PlaceKind kind) => switch (kind) {
  PlaceKind.city => Icons.location_city_outlined,
  PlaceKind.hills => Icons.landscape_outlined,
  PlaceKind.beach => Icons.beach_access_outlined,
  PlaceKind.pilgrimage => Icons.temple_hindu_outlined,
  PlaceKind.heritage => Icons.account_balance_outlined,
  PlaceKind.nature => Icons.forest_outlined,
  PlaceKind.adventure => Icons.hiking,
};

class _PlaceSearchFieldState extends State<PlaceSearchField> {
  final FocusNode _focus = FocusNode();
  List<TrendingPlace> _trending = const [];

  @override
  void initState() {
    super.initState();
    PlaceService.trending().then((t) {
      if (mounted) setState(() => _trending = t);
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  Iterable<_Option> _options(TextEditingValue value) {
    final q = value.text.trim();

    if (q.isEmpty) {
      if (_trending.isNotEmpty) {
        return [
          for (var i = 0; i < _trending.length; i++)
            _Option(
              _trending[i].name,
              "${_trending[i].trips} "
              "${_trending[i].trips == 1 ? "trip" : "trips"} posted",
              Icons.trending_up,
              header: i == 0 ? "Trending now" : null,
            ),
        ];
      }

      return [
        for (var i = 0; i < popularInIndia.length; i++)
          _Option(
            popularInIndia[i],
            indiaPlaces
                    .where((p) => p.name == popularInIndia[i])
                    .map((p) => p.state)
                    .firstOrNull ??
                "India",
            Icons.star_border,
            header: i == 0 ? "Popular in India" : null,
          ),
      ];
    }

    final counts = {for (final t in _trending) t.name.toLowerCase(): t.trips};

    return searchIndiaPlaces(q).map((p) {
      final n = counts[p.name.toLowerCase()];
      return _Option(
        p.name,
        "${p.state} · ${p.kindLabel}"
        "${n == null ? "" : " · $n ${n == 1 ? "trip" : "trips"}"}",
        _iconFor(p.kind),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => RawAutocomplete<_Option>(
        textEditingController: widget.controller,
        focusNode: _focus,
        optionsBuilder: _options,
        displayStringForOption: (o) => o.name,
        onSelected: (o) {
          widget.onSelected?.call(o.name);
          _focus.unfocus();
        },
        fieldViewBuilder: (context, controller, focusNode, onSubmit) {
          return TextFormField(
            controller: controller,
            focusNode: focusNode,
            validator: widget.validator,
            textCapitalization: TextCapitalization.words,
            onChanged: widget.onChanged,
            onFieldSubmitted: (_) => onSubmit(),
            decoration:
                widget.decoration ??
                const InputDecoration(
                  labelText: "Place",
                  prefixIcon: Icon(Icons.place_outlined),
                  border: OutlineInputBorder(),
                ),
          );
        },
        optionsViewBuilder: (context, onSelected, options) {
          final list = options.toList();
          final header = list.isEmpty ? null : list.first.header;

          return Align(
            alignment: Alignment.topLeft,
            child: Material(
              elevation: 6,
              borderRadius: BorderRadius.circular(14),
              clipBehavior: Clip.antiAlias,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: 320,
                  maxWidth: constraints.maxWidth,
                ),
                child: ListView(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  shrinkWrap: true,
                  children: [
                    if (header != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                        child: Text(
                          header,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.muted,
                            letterSpacing: 0.3,
                          ),
                        ),
                      ),
                    for (final o in list)
                      ListTile(
                        dense: true,
                        leading: Icon(o.icon, color: AppTheme.primary),
                        title: Text(
                          o.name,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(o.subtitle),
                        onTap: () => onSelected(o),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
