import 'package:flutter/widgets.dart';

/// A card on Home the buddy may hide behind and peek out from - the
/// "Plan a trip" card, the shortcuts. It only marks the place; the
/// buddy lives above the screen and finds the card through this.
///
/// No GlobalKey on purpose: during a route change two Homes can be
/// built at once, and a shared key would throw.
class BuddySpot extends StatefulWidget {
  const BuddySpot({super.key, required this.line, required this.child});

  /// What the buddy says when it pops out in front of this card.
  final String line;

  final Widget child;

  /// The marked cards that are laid out now, newest first.
  static List<BuddyPlace> places() => [
    for (final spot in _BuddySpotState._live.reversed)
      if (spot._rect() case final rect?) BuddyPlace._(rect, spot),
  ];

  @override
  State<BuddySpot> createState() => _BuddySpotState();
}

class _BuddySpotState extends State<BuddySpot> {
  static final List<_BuddySpotState> _live = [];

  @override
  void initState() {
    super.initState();
    _live.add(this);
  }

  @override
  void dispose() {
    _live.remove(this);
    super.dispose();
  }

  /// Where the card is on the screen, or null when it isn't laid out.
  Rect? _rect() {
    if (!mounted) return null;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// One card, where it was when asked.
class BuddyPlace {
  BuddyPlace._(this.rect, this._spot);

  final Rect rect;
  final _BuddySpotState _spot;

  String get line => _spot.widget.line;

  /// False once the card moved (a scroll) or went away.
  bool stillThere() {
    final now = _spot._rect();
    return now != null && (now.topLeft - rect.topLeft).distance < 2;
  }
}
