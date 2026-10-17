import 'package:batasari/data/temple_links.dart';
import 'package:batasari/theme/app_theme.dart';
import 'package:batasari/widgets/temple_official_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test("Tirupati and Tirumala get TTD's own app and website", () {
    for (final name in ['Tirupati', 'tirumala', '  Tirupati ']) {
      final links = templeLinksFor(name);
      expect(links, hasLength(1), reason: name);
      expect(links.single.androidPackage, 'com.ttdapp', reason: name);
      expect(links.single.webUrl, 'https://ttdevasthanams.ap.gov.in/');
    }
  });

  test("famous places and Nearby match by Wikidata id", () {
    // Tirumala Venkateswara Temple, Tiruchanur (a TTD temple, from
    // Nearby) and Tirupati itself.
    for (final id in ['Q9375937', 'wikidata/Q24908589', 'Q1436816']) {
      expect(
        templeLinksFor('anything', wikidata: id).single.androidPackage,
        'com.ttdapp',
        reason: id,
      );
    }
    // Srisailam's temple, as famous places name it.
    expect(
      templeLinksFor('Mallikarjuna Temple', wikidata: 'Q2767976').single.webUrl,
      'https://www.srisailadevasthanam.org/',
    );
    expect(
      templeLinksFor('Meenakshi Temple', wikidata: 'Q1424358').single.webUrl,
      'https://maduraimeenakshi.hrce.tn.gov.in/',
    );
  });

  test("a place with a Wikidata id is never matched by its name", () {
    // Another "Tirupati" (a district, say) gets nothing.
    expect(templeLinksFor('Tirupati', wikidata: 'Q42'), isEmpty);
    // Plenty of temples are called "Mallikarjuna Temple".
    expect(
      templeLinksFor('Mallikarjuna Temple', wikidata: 'Q99999999'),
      isEmpty,
    );
    // A map id isn't a Wikidata id: the name decides.
    expect(templeLinksFor('Tirupati', wikidata: 'node/123'), hasLength(1));
  });

  test("temples without an app get their official website", () {
    final srisailam = templeLinksFor('Srisailam').single;
    expect(srisailam.isApp, isFalse);
    expect(srisailam.webUrl, 'https://www.srisailadevasthanam.org/');
    expect(templeLinksFor('Yadagirigutta').single.webUrl, isNotNull);
  });

  test("other places, and places near a temple, get nothing", () {
    for (final name in [
      'Srisailam Dam',
      'Akasa Ganga',
      'Araku Valley',
      'Tirupati Bus Stand',
      'Bhadrachalam',
      '',
    ]) {
      expect(templeLinksFor(name), isEmpty, reason: name);
    }
  });

  test("every link is https, and every app has a website too", () {
    for (final link in allTempleLinks) {
      expect(link.webUrl, startsWith('https://'), reason: link.title);
      expect(link.title.trim(), isNotEmpty);
      expect(link.about.trim(), isNotEmpty);
    }
  });

  test("no Wikidata id is listed twice", () {
    final ids = allTempleIds.toList();
    expect(ids.toSet(), hasLength(ids.length));
    for (final id in ids) {
      expect(id, matches(RegExp(r'^Q\d+$')));
    }
  });

  group("the card", () {
    Widget page(String place, {String? wikidata}) => MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: SingleChildScrollView(
          child: TempleOfficialCard(place: place, wikidata: wikidata),
        ),
      ),
    );

    testWidgets("shows TTD's app on Tirupati", (t) async {
      await t.pumpWidget(page('Tirupati'));
      expect(find.text('TTDevasthanams'), findsOneWidget);
      expect(find.text("Get the TTDevasthanams app"), findsOneWidget);
      expect(find.text("Or use the official website"), findsOneWidget);
    });

    testWidgets("shows a website-only temple's website", (t) async {
      await t.pumpWidget(page('Meenakshi Temple', wikidata: 'Q1424358'));
      expect(find.text('Meenakshi Temple'), findsOneWidget);
      expect(find.text("Open the official website"), findsOneWidget);
      expect(find.text("Or use the official website"), findsNothing);
    });

    testWidgets("keeps a long app name off the button", (t) async {
      await t.pumpWidget(page('Kashi Vishwanath', wikidata: 'Q3675'));
      expect(find.text('Shri Kashi Vishwanath Temple'), findsOneWidget);
      expect(find.text("Get the official app"), findsOneWidget);
    });

    testWidgets("is empty for other places", (t) async {
      await t.pumpWidget(page('Araku Valley'));
      expect(find.byType(Container), findsNothing);
      expect(find.textContaining('official'), findsNothing);
    });
  });
}
