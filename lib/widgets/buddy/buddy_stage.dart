import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../theme/look.dart';
import 'buddy_acts.dart';
import 'buddy_painter.dart';
import 'buddy_prefs.dart';
import 'buddy_spot.dart';

/// Laddu on Home, where Dari's button was (Lokesh, 5 Dec 2026).
///
/// - Tap: a happy hop, and the chat opens.
/// - Quick taps are pokes: it giggles. Five, and it gets angry - then
///   makes up.
/// - Drag: it dangles, feet kicking, and walks back home when let go.
/// - Long press: its menu ([onMenu]) - chat, or hide it.
/// - Left alone it blinks, looks about, plays, and now and then walks
///   to a card on Home ([BuddySpot]), hides behind it, peeks, and pops
///   out.
/// - At night (10 pm to 6 am) it sleeps. A tap wakes it with a yawn.
///
/// It speaks up by itself at most three times a day ([BuddyPrefs]).
/// With animations turned off on the phone it stays still, and a tap
/// opens the chat at once.
///
/// Fills the screen above the Navigator; only the buddy itself takes
/// touches, everything else passes through to the app below.
/// The buddy's box on the stage - tests find it by this.
const kBuddyKey = ValueKey<String>("buddy");

class BuddyStage extends StatefulWidget {
  const BuddyStage({
    super.key,
    required this.onOpenChat,
    required this.onMenu,
    this.firstName,
    this.now = DateTime.now,
    this.random,
  });

  final VoidCallback onOpenChat;
  final VoidCallback onMenu;

  /// For "Hi Asha!"; null when the account has no real name yet.
  final String? firstName;

  /// The time it believes it is - tests set it.
  final DateTime Function() now;

  final math.Random? random;

  /// Forgets what it remembered while the app ran (woken, walks).
  @visibleForTesting
  static void debugReset() {
    _BuddyStageState._wokenAt = null;
    _BuddyStageState._lastTrip = null;
    _BuddyStageState._lastPlay = null;
    _BuddyStageState._trips = 0;
  }

  @override
  State<BuddyStage> createState() => _BuddyStageState();
}

class _BuddyStageState extends State<BuddyStage>
    with SingleTickerProviderStateMixin {
  static const double _b = kBuddyBox;

  /// Taps closer together than this are pokes, not a tap.
  static const _tapGap = Duration(milliseconds: 300);

  // Kept while the app runs, across visits to Home - the stage itself
  // is rebuilt each time Home shows.
  static DateTime? _wokenAt;
  static DateTime? _lastTrip;
  static DateTime? _lastPlay;
  static int _trips = 0;

  late final Ticker _ticker = createTicker(_onTick);
  late final math.Random _rnd = widget.random ?? math.Random();

  Size _screen = Size.zero;
  EdgeInsets _pad = EdgeInsets.zero;
  bool _still = false;
  bool _ready = false;

  final List<BuddyAct> _queue = [];
  BuddyAct? _act;
  double _t = 0;
  Duration _last = Duration.zero;
  BuddyFrame? _frame;

  bool _carried = false;
  Offset _carry = Offset.zero;
  double _carryT = 0;
  double _swing = 0;

  int _taps = 0;
  Timer? _tapTimer;
  int _pokes = 0;
  DateTime? _lastPoke;
  bool _openWhenDone = false;

  Timer? _idle;
  Timer? _greetTimer;
  late DateTime _lastTouch;

  String? _speech;
  Timer? _speechTimer;

  @override
  void initState() {
    super.initState();
    _lastTouch = widget.now();
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
    BuddyPrefs.load().then((_) {
      if (!mounted) return;
      _ready = true;
      _settle();
      // A moment after Home shows, not on top of it appearing - and by
      // then the profile has usually loaded the name.
      _greetTimer = Timer(const Duration(milliseconds: 1200), _greet);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final screen = MediaQuery.sizeOf(context);
    final pad = MediaQuery.paddingOf(context);
    _still = MediaQuery.disableAnimationsOf(context);
    if (screen != _screen || pad != _pad) {
      _screen = screen;
      _pad = pad;
      // Turned or resized: whatever it was doing was planned for the
      // old screen. Back home.
      if (_ready) _settle();
    }
  }

  @override
  void dispose() {
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    _ticker.dispose();
    _tapTimer?.cancel();
    _idle?.cancel();
    _greetTimer?.cancel();
    _speechTimer?.cancel();
    super.dispose();
  }

  // ------------------------------------------------------------------
  // WHERE AND WHEN
  // ------------------------------------------------------------------

  /// Its spot: bottom right, feet just above the tab bar - where Dari's
  /// button sat.
  Offset get _home => Offset(
    _screen.width - _b - 8,
    _screen.height - _pad.bottom - 94 - _b * 0.95,
  );

  /// The tab bar's top, less a gap: it never walks below this.
  double get _floor => _screen.height - _pad.bottom - 94;

  bool get _asleep {
    final now = widget.now();
    if (now.hour >= 6 && now.hour < 22) return false;
    final woke = _wokenAt;
    return woke == null || now.difference(woke) > const Duration(minutes: 20);
  }

  void _onPointer(PointerEvent event) {
    if (event is PointerDownEvent || event is PointerMoveEvent) {
      _lastTouch = widget.now();
    }
  }

  /// Stops everything and stands it at home.
  void _settle() {
    _queue.clear();
    _act = null;
    _carried = false;
    if (_ticker.isActive) _ticker.stop();
    _frame = BuddyActs.rest(_home, asleep: _asleep);
    if (mounted) setState(() {});
    _scheduleIdle();
  }

  // ------------------------------------------------------------------
  // PLAYING ACTS
  // ------------------------------------------------------------------

  void _play(List<BuddyAct> acts) {
    _idle?.cancel();
    _queue
      ..clear()
      ..addAll(acts);
    _act = null;
    _next();
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
    setState(() {});
  }

  void _next() {
    if (_queue.isEmpty) {
      _act = null;
      return;
    }
    final act = _act = _queue.removeAt(0);
    _t = 0;
    if (act.say case final line?) _say(line);
    _frame = act.at(0);
  }

  void _onTick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;

    if (_carried) {
      _carryT += dt;
      _swing *= math.pow(0.03, dt).toDouble();
      _frame = BuddyActs.carried(_carry, _carryT, _swing);
      setState(() {});
      return;
    }

    var act = _act;
    if (act == null) {
      _rest();
      return;
    }

    if (act.stillFine case final fine? when !fine()) {
      // The card scrolled away while it was hiding: back home.
      final at = _frame?.pos ?? _home;
      _queue
        ..clear()
        ..add(BuddyActs.walk(at, _home));
      _next();
      setState(() {});
      return;
    }

    _t += dt;
    while (act != null && _t >= act.seconds) {
      _t -= act.seconds;
      _frame = act.at(act.seconds);
      final opens = _openWhenDone && (act.name == "hop" || act.name == "yawn");
      _next();
      if (opens) {
        _openWhenDone = false;
        widget.onOpenChat();
        if (!mounted) return;
      }
      act = _act;
    }

    if (act == null) {
      _rest();
      return;
    }
    _frame = act.at(_t);
    setState(() {});
  }

  /// Nothing left to do: walk home if away, else stand still and wait.
  void _rest() {
    final at = _frame?.pos ?? _home;
    if ((at - _home).distance > 1) {
      _queue.add(BuddyActs.walk(at, _home));
      _next();
      setState(() {});
      return;
    }
    _ticker.stop();
    _frame = BuddyActs.rest(_home, asleep: _asleep);
    setState(() {});
    _scheduleIdle();
  }

  void _say(String line) {
    _speechTimer?.cancel();
    _speech = line;
    _speechTimer = Timer(
      Duration(milliseconds: (1300 + line.length * 45).clamp(1600, 3200)),
      () {
        if (mounted) setState(() => _speech = null);
      },
    );
  }

  // ------------------------------------------------------------------
  // BY ITSELF
  // ------------------------------------------------------------------

  void _greet() {
    if (!mounted || _still || _asleep || _act != null || _carried) return;
    final now = widget.now();
    if (BuddyPrefs.greetedOn(now) || !BuddyPrefs.canSpeak(now)) return;

    final name = widget.firstName;
    final String first;
    String? second;
    if (!BuddyPrefs.met) {
      first = name == null
          ? "Hi! I'm $kBuddyName."
          : "Hi $name! I'm $kBuddyName.";
      second = "Tap me if you need help.";
    } else {
      final hello = now.hour < 12
          ? "Good morning"
          : now.hour < 17
          ? "Good afternoon"
          : "Good evening";
      first = name == null ? "$hello!" : "$hello, $name!";
    }

    BuddyPrefs.markGreeted(now);
    BuddyPrefs.markMet();
    BuddyPrefs.spoke(now);
    _play([
      BuddyActs.hello(_home, say: first),
      if (second != null) BuddyActs.hello(_home, say: second, hop: false),
    ]);
  }

  void _scheduleIdle() {
    _idle?.cancel();
    if (_still || !mounted) return;
    final wait = _asleep
        ? 4 + _rnd.nextDouble() * 4
        : 2.5 + _rnd.nextDouble() * 3.5;
    _idle = Timer(Duration(milliseconds: (wait * 1000).round()), _onIdle);
  }

  void _onIdle() {
    if (!mounted || _act != null || _carried) return;
    final state = WidgetsBinding.instance.lifecycleState;
    if (state != null && state != AppLifecycleState.resumed) {
      _scheduleIdle();
      return;
    }

    final home = _home;
    if (_asleep) {
      _play([BuddyActs.snore(home)]);
      return;
    }

    final now = widget.now();
    final r = _rnd.nextDouble();

    if (r < 0.25 && _mayWander(now)) {
      _lastTrip = now;
      _trips++;
      if (!_hideAndPeek(now)) _stroll();
      return;
    }
    if (r < 0.35 &&
        (_lastPlay == null ||
            now.difference(_lastPlay!) > const Duration(seconds: 75))) {
      _lastPlay = now;
      _play([BuddyActs.play(home)]);
      return;
    }
    _play([if (r > 0.8) BuddyActs.lookAround(home) else BuddyActs.blink(home)]);
  }

  /// Off on a walk only when nobody has touched the screen for a while,
  /// not more than every 100 seconds, and four times a run of the app
  /// at most.
  bool _mayWander(DateTime now) =>
      _trips < 4 &&
      now.difference(_lastTouch) >= const Duration(seconds: 12) &&
      (_lastTrip == null ||
          now.difference(_lastTrip!) >= const Duration(seconds: 100));

  /// To a card on screen: hides behind it, peeks, pops out in front,
  /// and walks home. False when no card has room for it.
  bool _hideAndPeek(DateTime now) {
    final top = _pad.top + 8;
    final fits = [
      for (final place in BuddySpot.places())
        if (place.rect.top - _b * 0.56 >= top &&
            place.rect.bottom + _b * 0.66 <= _floor &&
            place.rect.width >= _b * 1.6 &&
            place.rect.left >= -1 &&
            place.rect.right <= _screen.width + 1)
          place,
    ];
    if (fits.isEmpty) return false;

    final place = fits[_rnd.nextInt(fits.length)];
    final r = place.rect;
    final x = r.right - _b - 14;
    final peek = Offset(x, r.top - _b * 0.74);
    final below = Offset(x, r.bottom - _b * 0.35);
    final front = Offset(x - 6, r.top + r.height * 0.5 - _b * 0.6);

    String? say;
    if (BuddyPrefs.canSpeak(now)) {
      say = place.line;
      BuddyPrefs.spoke(now);
    }

    final fine = place.stillThere;
    _play([
      BuddyActs.walk(_home, below, stillFine: fine),
      BuddyActs.jumpBehind(below, peek, r.top, stillFine: fine),
      BuddyActs.peek(peek, r.top, stillFine: fine),
      BuddyActs.popOut(peek, front, r.top, stillFine: fine),
      BuddyActs.stand(front, say: say, stillFine: fine),
      BuddyActs.walk(front, _home),
    ]);
    return true;
  }

  /// No card in view: a short walk along the bottom and back.
  void _stroll() {
    final away = _home - const Offset(96, 0);
    _play([
      BuddyActs.walk(_home, away),
      BuddyActs.lookAround(away),
      BuddyActs.walk(away, _home),
    ]);
  }

  // ------------------------------------------------------------------
  // TOUCH
  // ------------------------------------------------------------------

  void _onTap() {
    if (_still) {
      widget.onOpenChat();
      return;
    }

    _taps++;
    _tapTimer?.cancel();

    if (_taps == 1) {
      if (_asleep) {
        _wokenAt = widget.now();
        _play([BuddyActs.yawn(_frame?.pos ?? _home)]);
      } else if (_act?.name != "yawn") {
        _play([BuddyActs.hop(_frame?.pos ?? _home)]);
      }
    } else {
      _poke();
    }

    _tapTimer = Timer(_tapGap, () {
      final single = _taps == 1;
      _taps = 0;
      if (!single || !mounted) return;
      final act = _act?.name;
      if (act == "hop" || act == "yawn") {
        _openWhenDone = true;
      } else {
        widget.onOpenChat();
      }
    });
  }

  void _poke() {
    final now = widget.now();
    final recent =
        _lastPoke != null &&
        now.difference(_lastPoke!) < const Duration(seconds: 2);
    // The tap before this one was the first poke.
    _pokes = (recent ? _pokes : 0) + (_taps == 2 ? 2 : 1);
    _lastPoke = now;
    _openWhenDone = false;

    final at = _frame?.pos ?? _home;
    if (_pokes >= 5) {
      _pokes = 0;
      _play([BuddyActs.angry(at), BuddyActs.forgive(at)]);
      return;
    }
    _play([
      BuddyActs.giggle(
        at,
        say: switch (_pokes) {
          2 => "Hehe!",
          3 => "That tickles!",
          _ => "Hihi! Stop it!",
        },
      ),
    ]);
  }

  void _onLongPress() {
    _tapTimer?.cancel();
    _taps = 0;
    widget.onMenu();
  }

  Offset _onScreen(Offset at) => Offset(
    at.dx.clamp(-_b * 0.1, math.max(0.0, _screen.width - _b * 0.9)),
    at.dy.clamp(_pad.top - _b * 0.15, math.max(0.0, _floor - _b * 0.95)),
  );

  void _onPanStart(DragStartDetails details) {
    _tapTimer?.cancel();
    _taps = 0;
    _openWhenDone = false;
    _idle?.cancel();
    _queue.clear();
    _act = null;
    _carried = true;
    _carry = (_frame?.pos ?? _home) + const Offset(0, -14);
    _carryT = 0;
    _swing = 0;
    if (!_still) _say("Whoa!");
    _frame = BuddyActs.carried(_carry, 0, 0);
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
    setState(() {});
  }

  void _onPanUpdate(DragUpdateDetails details) {
    _carry = _onScreen(_carry + details.delta);
    _swing = (_swing - details.delta.dx * 0.012).clamp(-0.35, 0.35);
    if (_still) {
      _frame = BuddyActs.carried(_carry, 0, 0);
      setState(() {});
    }
  }

  void _onPanEnd(DragEndDetails details) {
    _carried = false;
    if (_still) {
      _settle();
      return;
    }
    final at = _onScreen(_carry + const Offset(0, 14));
    _play([BuddyActs.land(at), BuddyActs.walk(at, _home)]);
  }

  // ------------------------------------------------------------------
  // DRAWING
  // ------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final frame = _frame;
    if (frame == null || _screen.isEmpty) return const SizedBox.shrink();

    return Stack(
      children: [
        Positioned(
          left: frame.pos.dx,
          top: frame.pos.dy,
          width: _b,
          height: _b,
          child: RepaintBoundary(key: kBuddyKey, child: _buddy(frame)),
        ),
        if (_speech case final line?) _bubble(frame, line),
      ],
    );
  }

  Widget _buddy(BuddyFrame frame) {
    Widget drawing = CustomPaint(painter: BuddyPainter(frame.pose));
    if (frame.tilt != 0) {
      drawing = Transform.rotate(
        angle: frame.tilt,
        alignment: Alignment.bottomCenter,
        child: drawing,
      );
    }

    Widget buddy = Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(child: IgnorePointer(child: drawing)),
        // Only the buddy takes touches - not the empty room above it
        // for the leaf and for jumps.
        Positioned(
          left: _b * 0.1,
          right: _b * 0.1,
          top: _b * 0.16,
          bottom: _b * 0.02,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: _onTap,
            onLongPress: _onLongPress,
            onPanStart: _onPanStart,
            onPanUpdate: _onPanUpdate,
            onPanEnd: _onPanEnd,
          ),
        ),
      ],
    );

    // Behind a card: the part below its edge neither shows nor takes
    // touches meant for the card.
    if (frame.hideBelow case final line?) {
      buddy = ClipRect(clipper: _Above(line - frame.pos.dy), child: buddy);
    }

    return Semantics(
      button: true,
      label: "$kBuddyName, your Batasari buddy",
      hint: "Tap to ask anything. Long press for options.",
      onTap: widget.onOpenChat,
      onLongPress: widget.onMenu,
      child: buddy,
    );
  }

  Widget _bubble(BuddyFrame frame, String line) {
    final l = context.look;
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3);
    // A complete style of its own: nothing borrowed from above the
    // Navigator, where there is no DefaultTextStyle to borrow.
    final style = TextStyle(
      inherit: false,
      fontFamily: LookText.text,
      fontSize: 14.5,
      fontWeight: FontWeight.w600,
      height: 1.3,
      letterSpacing: 0,
      color: l.ink,
      decoration: TextDecoration.none,
    );
    final painter = TextPainter(
      text: TextSpan(text: line, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 3,
    )..layout(maxWidth: 220);
    final width = painter.width.ceilToDouble() + 28;
    final height = painter.height + 16 + 8;
    painter.dispose();

    final centre = frame.pos.dx + _b / 2;
    final left = (centre - width / 2)
        .clamp(12.0, math.max(12.0, _screen.width - 12 - width))
        .toDouble();
    final tail = (centre - left).clamp(18.0, width - 18).toDouble();
    // Just above its leaf, but never up under the status bar.
    final bottomEdge = math.max(
      frame.pos.dy + _b * 0.16,
      _pad.top + 4 + height,
    );

    return Positioned(
      left: left,
      top: bottomEdge - height,
      child: IgnorePointer(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: width,
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
              decoration: l.card(radius: 16),
              child: Text(line, style: style, textScaler: scaler, maxLines: 3),
            ),
            Padding(
              padding: EdgeInsets.only(left: tail - 8),
              child: CustomPaint(
                size: const Size(16, 8),
                painter: _Tail(l.surface),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Keeps everything above [line] (in the box's own pixels).
class _Above extends CustomClipper<Rect> {
  _Above(this.line);

  final double line;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(-size.width, -size.height * 2, size.width * 2, line);

  @override
  bool shouldReclip(_Above old) => old.line != line;
}

/// The speech bubble's point, down towards the buddy.
class _Tail extends CustomPainter {
  _Tail(this.colour);

  final Color colour;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      Path()
        ..moveTo(0, 0)
        ..lineTo(size.width, 0)
        ..lineTo(size.width / 2, size.height)
        ..close(),
      Paint()..color = colour,
    );
  }

  @override
  bool shouldRepaint(_Tail old) => old.colour != colour;
}
