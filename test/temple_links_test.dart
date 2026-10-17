import 'package:batasari/data/temple_links.dart';
import 'package:batasari/theme/app_theme.dart';
import 'package:batasari/widgets/temple_official_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test("Tirupati and Tirumala get TTD's own app and website", () {
    for (final name in [
      'Tirupati',
      'Tirumala Temple',
      '  tirumala   temple ',
      'Sri Venkateswara Temple, Tirumala',
    ]) {
      final links = templeLinksFor(name);
      expect(links, hasLength(1), reason: name);
      expect(links.single.androidPackage, 'com.ttdapp', reason: name);
      expect(links.single.webUrl, 'https://ttdevasthanams.ap.gov.in/');
    }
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
      '',
    ]) {
      expect(templeLinksFor(name), isEmpty, reason: name);
    }
  });

  test("every website link is https", () {
    for (final name in ['Tirupati', 'Srisailam', 'Yadadri']) {
      for (final link in templeLinksFor(name)) {
        expect(link.webUrl, startsWith('https://'), reason: name);
      }
    }
  });

  testWidgets("the card shows on Tirupati and is empty elsewhere", (t) async {
    Widget page(String place) => MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(body: TempleOfficialCard(place: place)),
    );

    await t.pumpWidget(page('Tirupati'));
    expect(find.text('TTDevasthanams'), findsOneWidget);
    expect(find.textContaining('official'), findsWidgets);

    await t.pumpWidget(page('Araku Valley'));
    expect(find.byType(Container), findsNothing);
    expect(find.textContaining('official'), findsNothing);
  });
}
