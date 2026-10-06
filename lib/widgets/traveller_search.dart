import 'dart:async';

import 'package:flutter/material.dart';

import '../routing/app_routes.dart';
import '../screens/profile/traveller_profile_screen.dart';
import '../services/traveller_search_service.dart';
import 'glass/glass.dart';

/// The box at the top of Connect: "Search travellers by name or
/// Batasari ID". The parent owns the text, so it can swap the trips list
/// for [TravellerSearchResults] while something is typed.
class TravellerSearchField extends StatelessWidget {
  const TravellerSearchField({
    super.key,
    required this.controller,
    required this.onChanged,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: "Search travellers by name or Batasari ID",
        prefixIcon: const Icon(Icons.person_search_outlined),
        suffixIcon: controller.text.isEmpty
            ? null
            : IconButton(
                tooltip: "Clear",
                icon: const Icon(Icons.close),
                onPressed: () {
                  controller.clear();
                  onChanged("");
                },
              ),
        filled: true,
        fillColor: context.glass.glass,
        contentPadding: const EdgeInsets.symmetric(vertical: 17),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: BorderSide(color: context.glass.glassLine),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: BorderSide(color: context.glass.glassLine),
        ),
      ),
    );
  }
}

/// Travellers matching [query]: looked up 400 ms after typing stops,
/// once there are three letters (or a Batasari ID).
class TravellerSearchResults extends StatefulWidget {
  const TravellerSearchResults({super.key, required this.query});

  final String query;

  static const Duration pause = Duration(milliseconds: 400);

  @override
  State<TravellerSearchResults> createState() => _TravellerSearchResultsState();
}

class _TravellerSearchResultsState extends State<TravellerSearchResults> {
  Timer? _timer;

  /// What was last looked up, and what came of it.
  String? _term;
  bool _loading = false;
  List<TravellerCard>? _found;
  String? _error;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didUpdateWidget(TravellerSearchResults old) {
    super.didUpdateWidget(old);
    if (widget.query != old.query) _schedule();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _schedule() {
    _timer?.cancel();

    final q = widget.query.trim();
    if (!TravellerSearchService.canSearch(q)) return;
    if (q == _term && (_loading || _found != null)) return;

    _timer = Timer(TravellerSearchResults.pause, () => _search(q));
  }

  Future<void> _search(String term) async {
    setState(() {
      _term = term;
      _loading = true;
      _error = null;
    });

    try {
      final found = await TravellerSearchService.search(term);

      // Typing moved on while this was out: a newer search will answer.
      if (!mounted || term != _term) return;

      setState(() {
        _found = found;
        _loading = false;
      });
    } on TravellerSearchException catch (e) {
      if (!mounted || term != _term) return;

      setState(() {
        _found = null;
        _error = e.message;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.query.trim();

    if (!TravellerSearchService.canSearch(q)) {
      return const _Note(
        icon: Icons.person_search_outlined,
        text:
            "Type at least 3 letters of a name, or a Batasari ID like "
            "0B82B945.",
      );
    }

    // Typed, but the pause hasn't passed yet: nothing to show for these
    // words so far - an older answer would be for different ones.
    if (_loading || _term != q) {
      return Column(
        children: [
          for (var i = 0; i < 3; i++)
            Container(
              height: 68,
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: context.glass.chip,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: context.glass.glassLine),
              ),
            ),
        ],
      );
    }

    final error = _error;

    if (error != null) {
      // Signed out: trying again can't help, signing in can.
      final signedOut = !TravellerSearchService.signedIn;

      return _Note(
        icon: signedOut ? Icons.lock_outline : Icons.error_outline,
        text: error,
        action: TextButton(
          onPressed: signedOut
              ? () => Navigator.pushNamed(context, AppRoutes.login)
              : () => _search(q),
          child: Text(signedOut ? "Sign in" : "Try again"),
        ),
      );
    }

    final found = _found ?? const <TravellerCard>[];

    if (found.isEmpty) {
      return const _Note(
        icon: Icons.person_off_outlined,
        text: "No travellers found",
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          found.length == 1 ? "1 traveller" : "${found.length} travellers",
          style: GlassTheme.heading(21, color: context.glass.ink),
        ),
        const SizedBox(height: 12),
        for (final t in found) TravellerTile(traveller: t),
      ],
    );
  }
}

/// One traveller in a search: photo, name, Verified tick, home city.
class TravellerTile extends StatelessWidget {
  const TravellerTile({super.key, required this.traveller});

  final TravellerCard traveller;

  @override
  Widget build(BuildContext context) {
    final t = traveller;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: PressScale(
        child: GlassSurface(
          radius: 22,
          soft: true,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => TravellerProfileScreen(traveller: t),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    TravellerPhoto(traveller: t),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  t.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GlassTheme.heading(
                                    17,
                                    color: context.glass.ink,
                                  ),
                                ),
                              ),
                              if (t.verified) ...[
                                const SizedBox(width: 4),
                                Icon(
                                  Icons.verified,
                                  size: 17,
                                  color: context.glass.success,
                                ),
                              ],
                              if (t.isYou) ...[
                                const SizedBox(width: 6),
                                Text(
                                  "(you)",
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: context.glass.ink2,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          if (t.homeCity != null) ...[
                            const SizedBox(height: 3),
                            Text(
                              t.homeCity!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: context.glass.ink2,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right, color: context.glass.ink2),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text, this.action});

  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;

    return GlassSurface(
      width: double.infinity,
      radius: 24,
      soft: true,
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: g.chip,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: g.glassLine),
            ),
            child: Icon(icon, size: 26, color: g.ink3),
          ),
          const SizedBox(height: 12),
          Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              height: 1.4,
              color: context.glass.ink2,
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}
