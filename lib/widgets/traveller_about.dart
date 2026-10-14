import 'package:flutter/material.dart';

import '../models/profile_basics.dart';
import '../services/about_service.dart';
import '../theme/app_theme.dart';

/// Someone's "About me" - their bio and a row of short facts (age,
/// work, home city, languages, travel style). Shown under the organiser
/// of a trip and under each join request, so people can decide who to
/// travel with.
///
/// Draws nothing until loaded, and nothing when the person hasn't added
/// anything - unless [emptyNote] is set.
class TravellerAboutView extends StatefulWidget {
  const TravellerAboutView({
    super.key,
    required this.userId,
    this.compact = false,
    this.emptyNote,
  });

  final String userId;

  /// A tighter version for lists, without the interests line.
  final bool compact;

  /// Shown when the person has added nothing, e.g. "No About me yet".
  final String? emptyNote;

  @override
  State<TravellerAboutView> createState() => _TravellerAboutViewState();
}

class _TravellerAboutViewState extends State<TravellerAboutView> {
  TravellerAbout? _about;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final about = await AboutService.fetch(widget.userId);

    if (!mounted) return;

    setState(() {
      _about = about;
      _loaded = true;
    });
  }

  Widget _fact(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: AppTheme.primaryWash,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppTheme.primary),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              text,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppTheme.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final a = _about;

    if (!_loaded) return const SizedBox.shrink();

    if (a == null || a.isEmpty) {
      final note = widget.emptyNote;
      if (note == null) return const SizedBox.shrink();

      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(
          note,
          style: const TextStyle(fontSize: 12.5, color: AppTheme.muted),
        ),
      );
    }

    final facts = <Widget>[
      if (a.wouldTravelAgain > 0)
        _fact(
          Icons.thumb_up_alt_outlined,
          "${a.wouldTravelAgain} would travel with them again",
        ),
      if (a.age != null) _fact(Icons.cake_outlined, "${a.age}"),
      if (Gender.label(a.gender) case final gender?)
        _fact(Icons.person_outline, gender),
      if (a.occupation != null) _fact(Icons.work_outline, a.occupation!),
      if (a.homeCity != null) _fact(Icons.home_outlined, a.homeCity!),
      if (a.languages != null) _fact(Icons.translate, a.languages!),
      if (a.travelBudget != null)
        _fact(
          Icons.savings_outlined,
          a.travelBudget == "budget" ? "Budget traveller" : "Comfort traveller",
        ),
      if (a.travelPace != null)
        _fact(
          a.travelPace == "planner" ? Icons.event_note : Icons.bolt,
          a.travelPace == "planner" ? "Planner" : "Spontaneous",
        ),
    ];

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (a.bio != null) ...[
            Text(
              "“${a.bio!}”",
              maxLines: widget.compact ? 2 : 4,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13.5,
                height: 1.4,
                fontStyle: FontStyle.italic,
                color: AppTheme.ink,
              ),
            ),
            const SizedBox(height: 8),
          ],
          if (facts.isNotEmpty)
            Wrap(spacing: 6, runSpacing: 6, children: facts),
          if (!widget.compact && a.travelInterests != null) ...[
            const SizedBox(height: 8),
            Text(
              "Into: ${a.travelInterests!}",
              style: const TextStyle(fontSize: 12.5, color: AppTheme.muted),
            ),
          ],
        ],
      ),
    );
  }
}
