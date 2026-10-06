import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:batasari/services/famous_places_service.dart';
import 'package:batasari/theme/glass_theme.dart';
import 'package:batasari/widgets/famous_places.dart';
import 'package:batasari/widgets/glass/photo_viewer.dart';

const _withPhoto = FamousPlace(
  id: "Q1",
  name: "Charminar",
  lat: 17.3616,
  lng: 78.4747,
  kind: "Mosque",
  distanceKm: 6,
  image:
      "https://commons.wikimedia.org/wiki/Special:FilePath/Charminar.jpg?width=640",
  imagePage: "https://commons.wikimedia.org/wiki/File:Charminar.jpg",
);

const _noPhoto = FamousPlace(
  id: "Q2",
  name: "A quiet lake",
  lat: 17.4,
  lng: 78.4,
  kind: "Lake",
  distanceKm: 3,
);

Future<void> _openSheet(WidgetTester tester, FamousPlace place) async {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      theme: GlassTheme.light,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => showFamousPlaceSheet(context, place),
              child: const Text("open"),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text("open"));
  // The photo zooms forever, so step time instead of settling.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  testWidgets("a place with a photo: big photo, full screen and back", (
    tester,
  ) async {
    await _openSheet(tester, _withPhoto);

    expect(find.text("Tap to view full screen"), findsOneWidget);
    expect(find.text("Charminar"), findsOneWidget);
    // Everything under the photo is still there.
    expect(find.text("Photo: Wikimedia Commons"), findsOneWidget);
    expect(find.text("Directions"), findsOneWidget);
    expect(find.text("Plan a trip"), findsOneWidget);

    await tester.tap(
      find.bySemanticsLabel("Photo of Charminar. Tap to view full screen"),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(PhotoViewer), findsOneWidget);
    expect(
      find.text("Double-tap to zoom · Swipe down to close"),
      findsOneWidget,
    );
    expect(find.byTooltip("Zoom in"), findsOneWidget);

    await tester.tap(find.byTooltip("Zoom in"));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byTooltip("Zoom out"), findsOneWidget);

    await tester.tap(find.byTooltip("Close").last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(PhotoViewer), findsNothing);
    expect(find.text("Charminar"), findsOneWidget);
  });

  testWidgets("a place without a photo keeps the small box, no full screen", (
    tester,
  ) async {
    await _openSheet(tester, _noPhoto);

    expect(find.text("A quiet lake"), findsOneWidget);
    expect(find.text("Tap to view full screen"), findsNothing);
    expect(find.text("Directions"), findsOneWidget);
  });

  testWidgets("double-tap zooms in, and again zooms out", (tester) async {
    await _openSheet(tester, _withPhoto);

    await tester.tap(
      find.bySemanticsLabel("Photo of Charminar. Tap to view full screen"),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    Future<void> doubleTap() async {
      final at = tester.getCenter(find.byType(InteractiveViewer));
      await tester.tapAt(at);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tapAt(at);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    await doubleTap();
    expect(find.byTooltip("Zoom out"), findsOneWidget);

    await doubleTap();
    expect(find.byTooltip("Zoom in"), findsOneWidget);
  });

  testWidgets("swiping a photo down closes the viewer", (tester) async {
    await _openSheet(tester, _withPhoto);

    await tester.tap(
      find.bySemanticsLabel("Photo of Charminar. Tap to view full screen"),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(PhotoViewer), findsOneWidget);

    await tester.fling(
      find.byType(InteractiveViewer),
      const Offset(0, 300),
      1500,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(PhotoViewer), findsNothing);
  });
}
