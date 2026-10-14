import 'package:flutter/material.dart';

import '../services/connect_service.dart';
import 'connect_person_tile.dart';
import 'place_search_field.dart';
import '../theme/look.dart';

/// "Where are you going next?" - set, change or clear the trip other
/// travellers see in Connect. Only the place and dates; never where you
/// are. Returns true when it changed.
Future<bool> showHeadingSheet(
  BuildContext context, {
  Heading? current,
  String? place,
}) async {
  final changed = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _HeadingSheet(current: current, place: place),
  );

  return changed == true;
}

class _HeadingSheet extends StatefulWidget {
  const _HeadingSheet({this.current, this.place});

  final Heading? current;

  /// A place to start with, e.g. the one searched for in Connect.
  final String? place;

  @override
  State<_HeadingSheet> createState() => _HeadingSheetState();
}

class _HeadingSheetState extends State<_HeadingSheet> {
  late final _place = TextEditingController(
    text: widget.place ?? widget.current?.place ?? "",
  );

  late DateTimeRange? _dates =
      widget.current?.from != null && widget.current?.until != null
      ? DateTimeRange(start: widget.current!.from!, end: widget.current!.until!)
      : null;

  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _place.dispose();
    super.dispose();
  }

  Future<void> _pickDates() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
      initialDateRange: _dates,
    );

    if (picked != null && mounted) setState(() => _dates = picked);
  }

  Future<void> _save({bool clear = false}) async {
    final place = _place.text.trim();

    if (!clear && place.length < 2) {
      setState(() => _error = "Choose where you're going.");
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await ConnectService.setHeading(
        clear ? null : place,
        from: clear ? null : _dates?.start,
        until: clear ? null : _dates?.end,
      );

      if (mounted) Navigator.pop(context, true);
    } on ConnectException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final dates = _dates == null
        ? ""
        : headingDates(_dates!.start, _dates!.end);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              "Where are you going next?",
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              "Travellers going the same way see it in Connect and can ask "
              "to connect. Only the place and dates - never where you are.",
              style: TextStyle(
                fontSize: 13,
                height: 1.45,
                color: context.look.soft,
              ),
            ),
            const SizedBox(height: 16),
            PlaceSearchField(
              controller: _place,
              decoration: InputDecoration(
                labelText: "Place",
                hintText: "Goa, Munnar, Hampi…",
                prefixIcon: const Icon(Icons.place_outlined),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(13),
                ),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _saving ? null : _pickDates,
              icon: const Icon(Icons.date_range_outlined),
              label: Text(dates.isEmpty ? "Add dates (optional)" : dates),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: TextStyle(color: context.look.danger)),
            ],
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text("Save"),
            ),
            if (widget.current != null)
              TextButton(
                onPressed: _saving ? null : () => _save(clear: true),
                style: TextButton.styleFrom(
                  foregroundColor: context.look.danger,
                ),
                child: const Text("I'm not going anywhere now"),
              ),
          ],
        ),
      ),
    );
  }
}
