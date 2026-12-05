// Laddu on Home (lib/widgets/buddy): what a tap, pokes, a drag and a
// long press do, sleeping at night, animations off, the greeting and
// its daily limit, and hiding behind a card - and coming home when the
// card scrolls away.

import 'dart:math' as math;

import 'package:batasari/theme/app_theme.dart';
import 'package:batasari/widgets/buddy/buddy_acts.dart';
import 'package:batasari/widgets/buddy/buddy_painter.dart';
import 'package:batasari/widgets/buddy/buddy_prefs.dart';
import 'package:batasari/widgets/buddy/buddy_spot.dart';
import 'package:batasari/widgets/buddy/buddy_stage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _screen = Size(393, 852);

/// Where its box sits at home on this screen (see BuddyStage._home).
const _home = Offset(393 - kBuddyBox - 8, 852 - 94 - kBuddyBox * 0.95);

/// A point on its body, for tapping.
final _body = _home + const Offset(44, 60);

/// A random that always says "go for a walk".
class _Walker implements math.Random {
  @override
  double nextDouble() => 0.1;
  @override
  int nextInt(int max) => 0;
  @override
  bool nextBool() => false;
}

class _Harness {
  int opened = 0;
  int menus = 0;
  DateTime now = DateTime(2026, 12, 5, 10);
}

Widget _stage(
  _Harness h, {
  bool still = false,
  String? name = "Asha",
  math.Random? random,
  Widget? under,
  Key? key,
}) {
  return MaterialApp(
    key: key,
    theme: AppTheme.light,
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: still),
        child: Scaffold(
          body: Stack(
            children: [
              ?under,
              Positioned.fill(
                child: BuddyStage(
                  onOpenChat: () => h.opened++,
                  onMenu: () => h.menus++,
                  firstName: name,
                  now: () => h.now,
                  random: random,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

final _drawing = find.byWidgetPredicate(
  (w) => w is CustomPaint && w.painter is BuddyPainter,
);

/// Its box's top left - not the drawing, which leans as it dances.
Offset _where(WidgetTester tester) => tester.getTopLeft(find.byKey(kBuddyKey));

BuddyPose _pose(WidgetTester tester) =>
    (tester.widget<CustomPaint>(_drawing).painter! as BuddyPainter).pose;

/// Lets the saved settings load and the frames run for [ms].
Future<void> _run(WidgetTester tester, int ms) async {
  for (var i = 0; i < ms ~/ 50; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  setUp(() {
    BuddyPrefs.debugReset();
    BuddyStage.debugReset();
  });

  /// Met before and greeted today: no hello in the way.
  void quietDay() => SharedPreferences.setMockInitialValues({
    BuddyPrefs.metKey: true,
    BuddyPrefs.greetedKey: "2026-12-05",
  });

  Future<void> start(WidgetTester tester, Widget app) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = _screen;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app);
    await _run(tester, 200);
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
  }

  testWidgets("sits where Dari's button was, and a tap opens the chat", (
    tester,
  ) async {
    quietDay();
    final h = _Harness();
    await start(tester, _stage(h));

    expect(_where(tester), _home);

    await tester.tapAt(_body);
    await _run(tester, 150);
    expect(h.opened, 0, reason: "waits to see if it's a poke");
    await _run(tester, 400);
    expect(h.opened, 1);

    await finish(tester);
  });

  testWidgets("quick taps are pokes: it giggles, and five make it angry", (
    tester,
  ) async {
    quietDay();
    final h = _Harness();
    await start(tester, _stage(h));

    await tester.tapAt(_body);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tapAt(_body);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text("Hehe!"), findsOneWidget);
    expect(_pose(tester).face, isNot(BuddyFace.smile));

    for (var i = 0; i < 3; i++) {
      await tester.tapAt(_body);
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text("Hey! Stop poking me!"), findsOneWidget);
    await _run(tester, 400);
    expect(_pose(tester).face, BuddyFace.angry);

    // Then it makes up.
    await _run(tester, 1500);
    expect(find.text("Okay, okay. Friends again?"), findsOneWidget);
    await _run(tester, 4000);

    expect(h.opened, 0, reason: "pokes never open the chat");
    expect(_where(tester), _home);

    await finish(tester);
  });

  testWidgets("a long press opens its menu", (tester) async {
    quietDay();
    final h = _Harness();
    await start(tester, _stage(h));

    await tester.longPressAt(_body);
    await tester.pump();
    expect(h.menus, 1);
    expect(h.opened, 0);

    await finish(tester);
  });

  testWidgets("dragged anywhere, it walks back home", (tester) async {
    quietDay();
    final h = _Harness();
    await start(tester, _stage(h));

    final gesture = await tester.startGesture(_body);
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(-20, -30));
      await tester.pump(const Duration(milliseconds: 30));
    }
    expect(find.text("Whoa!"), findsOneWidget);
    expect(_pose(tester).face, BuddyFace.surprised);
    final carried = _where(tester);
    expect((carried - _home).distance, greaterThan(250));

    await gesture.up();
    await _run(tester, 300);
    expect((_where(tester) - _home).distance, greaterThan(200));

    await _run(tester, 5000);
    expect(_where(tester), _home);
    expect(h.opened, 0);

    await finish(tester);
  });

  testWidgets("asleep at night; a tap wakes it with a yawn, then the chat", (
    tester,
  ) async {
    quietDay();
    final h = _Harness()..now = DateTime(2026, 12, 5, 23, 10);
    await start(tester, _stage(h));

    expect(_pose(tester).face, BuddyFace.sleepy);
    expect(_pose(tester).extra, BuddyExtra.zzz);

    await tester.tapAt(_body);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text("Mmm... hi!"), findsOneWidget);
    await _run(tester, 400);
    expect(h.opened, 0, reason: "the yawn first");
    await _run(tester, 1000);
    expect(h.opened, 1);

    await finish(tester);

    // Woken, it stays up a while.
    await start(tester, _stage(h, key: const ValueKey("again")));
    expect(_pose(tester).face, isNot(BuddyFace.sleepy));
    await finish(tester);
  });

  testWidgets("with animations off it stays still and a tap opens at once", (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final h = _Harness();
    await start(tester, _stage(h, still: true));
    await _run(tester, 3000);

    expect(find.textContaining("I'm Laddu"), findsNothing);
    expect(tester.binding.hasScheduledFrame, isFalse);

    await tester.tapAt(_body);
    await tester.pump();
    expect(h.opened, 1);

    await finish(tester);
  });

  testWidgets("says hello the first time, once a day", (tester) async {
    SharedPreferences.setMockInitialValues({});
    final h = _Harness();
    await start(tester, _stage(h));
    await _run(tester, 1300);
    expect(find.text("Hi Asha! I'm Laddu."), findsOneWidget);
    await _run(tester, 2400);
    expect(find.text("Tap me if you need help."), findsOneWidget);
    await _run(tester, 3500);
    await finish(tester);

    // Back on Home the same day: nothing.
    await start(tester, _stage(h, key: const ValueKey("later")));
    await _run(tester, 2000);
    expect(find.byType(Text), findsNothing);
    await finish(tester);

    // The next morning: a short hello, by name.
    h.now = DateTime(2026, 12, 6, 9);
    await start(tester, _stage(h, key: const ValueKey("tomorrow")));
    await _run(tester, 1300);
    expect(find.text("Good morning, Asha!"), findsOneWidget);
    await _run(tester, 3000);
    await finish(tester);
  });

  test("speaks up by itself three times a day at most", () {
    final day = DateTime(2026, 12, 5, 10);
    for (var i = 0; i < BuddyPrefs.maxOwnWordsPerDay; i++) {
      expect(BuddyPrefs.canSpeak(day), isTrue);
      BuddyPrefs.spoke(day);
    }
    expect(BuddyPrefs.canSpeak(day), isFalse);
    expect(BuddyPrefs.canSpeak(day.add(const Duration(days: 1))), isTrue);
  });

  testWidgets("hides behind a card, peeks, pops out and comes home", (
    tester,
  ) async {
    quietDay();
    final h = _Harness();
    const card = Rect.fromLTWH(20, 300, 353, 140);
    final top = ValueNotifier<double>(card.top);
    await start(
      tester,
      _stage(
        h,
        random: _Walker(),
        under: ValueListenableBuilder<double>(
          valueListenable: top,
          builder: (context, y, _) => Positioned(
            left: card.left,
            top: y,
            width: card.width,
            height: card.height,
            child: const BuddySpot(
              line: "Plan a trip with me?",
              child: ColoredBox(color: Colors.orange),
            ),
          ),
        ),
      ),
    );

    // Nobody has touched the screen for a while.
    h.now = h.now.add(const Duration(seconds: 30));
    await _run(tester, 3000);

    // Walking there, then up and behind the card.
    var behind = false;
    for (var i = 0; i < 120 && !behind; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      behind = find
          .ancestor(of: _drawing, matching: find.byType(ClipRect))
          .evaluate()
          .isNotEmpty;
    }
    expect(behind, isTrue, reason: "it should be peeking over the card");
    final peeking = _where(tester);
    expect(peeking.dy, lessThan(card.top - kBuddyBox * 0.6));
    expect(peeking.dy + kBuddyBox * 0.64, lessThan(card.top));

    // Pops out, says its line, walks home.
    await _run(tester, 2800);
    expect(find.text("Plan a trip with me?"), findsOneWidget);
    await _run(tester, 6000);
    expect(_where(tester), _home);

    await finish(tester);
  });

  testWidgets("the card scrolls away mid-walk: it comes home", (tester) async {
    quietDay();
    final h = _Harness();
    final top = ValueNotifier<double>(300);
    await start(
      tester,
      _stage(
        h,
        random: _Walker(),
        under: ValueListenableBuilder<double>(
          valueListenable: top,
          builder: (context, y, _) => Positioned(
            left: 20,
            top: y,
            width: 353,
            height: 140,
            child: const BuddySpot(
              line: "Plan a trip with me?",
              child: ColoredBox(color: Colors.orange),
            ),
          ),
        ),
      ),
    );

    h.now = h.now.add(const Duration(seconds: 30));
    await _run(tester, 3400);
    expect(
      (_where(tester) - _home).distance,
      greaterThan(5),
      reason: "on its way",
    );

    top.value = 120;
    await tester.pump();
    await _run(tester, 6000);
    expect(_where(tester), _home);
    expect(find.text("Plan a trip with me?"), findsNothing);

    await finish(tester);
  });
}
