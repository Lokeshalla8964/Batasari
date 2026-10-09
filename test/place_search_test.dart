import 'package:batasari/data/india_places.dart';
import 'package:batasari/widgets/place_search_field.dart';
import 'package:batasari/services/place_service.dart';
import 'package:batasari/widgets/trending_tag.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test("search ranks prefix matches first and knows other names", () {
    expect(searchIndiaPlaces("go").map((p) => p.name).take(2), [
      "Goa",
      "Gokarna",
    ]);
    expect(searchIndiaPlaces("vizag").first.name, "Visakhapatnam");
    expect(searchIndiaPlaces("bangalore").first.name, "Bengaluru");
    // Two letters only match the start of a word.
    expect(searchIndiaPlaces("go").any((p) => p.name == "Ongole"), isFalse);
  });

  testWidgets("typing suggests places across India", (tester) async {
    final controller = TextEditingController();
    String? picked;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: PlaceSearchField(
              controller: controller,
              onSelected: (v) => picked = v,
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byType(TextFormField));
    await tester.enterText(find.byType(TextFormField), "Go");
    await tester.pumpAndSettle();

    expect(find.text("Goa"), findsOneWidget);
    expect(find.text("Gokarna"), findsOneWidget);

    await tester.tap(find.text("Gokarna"));
    await tester.pumpAndSettle();

    expect(picked, "Gokarna");
    expect(controller.text, "Gokarna");
  });

  testWidgets("Trending shows only on a place 3+ travellers are going to", (
    tester,
  ) async {
    PlaceService.debugSetTrending(["Araku Valley"]);
    addTearDown(() => PlaceService.debugSetTrending(const []));

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              // Typed differently by the poster: still the same place.
              TrendingTag(place: "araku valley, Andhra Pradesh"),
              TrendingTag(place: "Goa"),
              TrendingTag(place: null),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text("Trending"), findsOneWidget);
  });
}
