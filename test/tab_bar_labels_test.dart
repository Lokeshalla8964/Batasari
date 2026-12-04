// flutter test test/tab_bar_labels_test.dart
//
// The bottom tab bar's names show in full on narrow phones and with
// bigger font settings: "Connect", never "Connec".
//
// Lokesh, 3 Dec 2026: his phone showed "Connec" under the people icon.
// A name too wide for its tab was cut without an overflow error, so
// every_screen_layout_test.dart couldn't see it.

import 'package:batasari/theme/app_theme.dart';
import 'package:batasari/widgets/look_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// The same five tabs as HomeScreen's phone tab bar.
const tabs = [
  PillTab("Home", Icons.home_outlined, Icons.home_rounded),
  PillTab("Explore", Icons.explore_outlined, Icons.explore),
  PillTab("Connect", Icons.people_outline, Icons.people),
  PillTab("Create", Icons.add_circle_outline, Icons.add_circle),
  PillTab("Chat", Icons.chat_bubble_outline, Icons.chat_bubble),
];

/// Phone widths in dp, from a small phone to a large one.
const widths = [320.0, 360.0, 384.0, 393.0, 412.0];

/// Android's font sizes, up to the 200% that Android 14 allows.
const textScales = [1.0, 1.15, 1.3, 1.6, 2.0];

/// The app's own fonts, so names are as wide as on a phone.
Future<void> _loadFonts() async {
  const families = {
    "General Sans": [
      "assets/fonts/GeneralSans-Regular.ttf",
      "assets/fonts/GeneralSans-Medium.ttf",
      "assets/fonts/GeneralSans-Semibold.ttf",
      "assets/fonts/GeneralSans-Bold.ttf",
    ],
    "Batasari Display": [
      "assets/fonts/BatasariDisplay-Bold.ttf",
      "assets/fonts/BatasariDisplay-SemiBoldItalic.ttf",
      "assets/fonts/BatasariDisplay-BoldItalic.ttf",
    ],
  };
  for (final entry in families.entries) {
    final loader = FontLoader(entry.key);
    for (final asset in entry.value) {
      loader.addFont(rootBundle.load(asset));
    }
    await loader.load();
  }
}

void main() {
  setUpAll(_loadFonts);

  testWidgets("every tab name shows in full", (tester) async {
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.view.devicePixelRatio = 3;

    final cut = <String>[];
    for (final width in widths) {
      tester.view.physicalSize = Size(width * 3, 800 * 3);
      for (final scale in textScales) {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        for (var open = 0; open < tabs.length; open++) {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.light,
              home: Scaffold(
                bottomNavigationBar: PillTabBar(
                  key: ValueKey("$width $scale $open"),
                  tabs: tabs,
                  index: open,
                  onSelect: (_) {},
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          for (final tab in tabs) {
            final where =
                "${tab.label}${tab == tabs[open] ? " (open)" : ""} "
                "on $width dp at ${scale}x";
            final name = tester.renderObject<RenderParagraph>(
              find.text(tab.label),
            );
            final needed = name.getMaxIntrinsicWidth(double.infinity);
            if (needed > name.size.width + 0.5) {
              cut.add(
                "$where: ${name.size.width.toStringAsFixed(1)} of "
                "${needed.toStringAsFixed(1)} dp",
              );
            }

            // And drawn inside its own tab with a little room each side,
            // so two shrunk names never read as one ("ExploreConnect").
            final shown = tester.getRect(find.text(tab.label));
            final slot = tester.getRect(
              find
                  .ancestor(
                    of: find.text(tab.label),
                    matching: find.byType(InkWell),
                  )
                  .first,
            );
            if (shown.left < slot.left + 1 || shown.right > slot.right - 1) {
              cut.add("$where: touches the next tab");
            }
          }
        }
      }
    }

    expect(cut, isEmpty, reason: cut.join("\n"));
  });
}
