/// Temples' own official apps and booking websites (Lokesh's notebook,
/// 17 Oct 2026: "add the TTD app to the Tirupati one, and for other
/// temples also, if they have their own").
///
/// Only the temple trust's own. Fake "darshan booking" apps and sites
/// that take money are common - Google Play lists a dozen for TTD alone
/// - so every entry here was checked by hand on 17 Oct 2026:
///
/// - TTDevasthanams: Google Play com.ttdapp, publisher "TTD Official",
///   contact addresses at tirumala.org (TTD's own domain), described as
///   "Tirumala Tirupati Devasthanams Mobile App (Official)"; App Store
///   id 1217015929, publisher Tirumala Tirupati Devasthanams. Booking
///   site ttdevasthanams.ap.gov.in (a government domain).
/// - Srisaila Devasthanam: srisailadevasthanam.org, the temple's site
///   named by the Endowments Department in its fake-website warnings.
/// - Yadagirigutta: yadagiriguttatemple.telangana.gov.in (a Telangana
///   government domain).
///
/// Not listed until they can be checked: TTD's new Venkatadri map app
/// (launched 12 Oct 2026, not yet findable on Google Play), and
/// Bhadrachalam (its old booking address now belongs to a private
/// company).
library;

class TempleLink {
  const TempleLink({
    required this.title,
    required this.publisher,
    required this.about,
    this.androidPackage,
    this.iosAppId,
    this.webUrl,
  });

  /// "TTDevasthanams".
  final String title;

  /// Who runs it: the temple trust.
  final String publisher;

  /// One line on what it does.
  final String about;

  /// Google Play id, when there is an official app.
  final String? androidPackage;

  /// App Store id, when there is an official app.
  final String? iosAppId;

  /// The official booking website.
  final String? webUrl;

  bool get isApp => androidPackage != null || iosAppId != null;
}

class _Temple {
  const _Temple(this.names, this.links);

  /// Place names it belongs to, lower case, as the app's guides,
  /// search and famous places spell them. Matched whole, so "Srisailam
  /// Dam" doesn't get the temple's card.
  final List<String> names;
  final List<TempleLink> links;
}

const _temples = <_Temple>[
  _Temple(
    [
      'tirupati',
      'tirumala',
      'tirumala temple',
      'tirumala venkateswara temple',
      'venkateswara temple, tirumala',
      'sri venkateswara temple, tirumala',
      'sri venkateswara swamy temple, tirumala',
    ],
    [
      TempleLink(
        title: 'TTDevasthanams',
        publisher: 'Tirumala Tirupati Devasthanams',
        about: 'Darshan, rooms and sevas, booked with TTD itself.',
        androidPackage: 'com.ttdapp',
        iosAppId: '1217015929',
        webUrl: 'https://ttdevasthanams.ap.gov.in/',
      ),
    ],
  ),
  _Temple(
    [
      'srisailam',
      'srisailam temple',
      'sri mallikarjuna swamy temple',
      'mallikarjuna swamy temple, srisailam',
      'srisailam mallikarjuna temple',
      'bhramaramba mallikarjuna temple',
    ],
    [
      TempleLink(
        title: 'Srisaila Devasthanam',
        publisher: 'Srisaila Devasthanam',
        about: 'Run by the temple itself, not by an agent.',
        webUrl: 'https://www.srisailadevasthanam.org/',
      ),
    ],
  ),
  _Temple(
    [
      'yadadri',
      'yadadri temple',
      'yadagirigutta',
      'yadagirigutta temple',
      'sri lakshmi narasimha swamy temple, yadagirigutta',
      'yadadri lakshmi narasimha temple',
    ],
    [
      TempleLink(
        title: 'Yadagirigutta Temple',
        publisher: 'Sri Lakshmi Narasimha Swamy Devasthanam',
        about: 'Run by the temple itself, not by an agent.',
        webUrl: 'https://yadagiriguttatemple.telangana.gov.in/',
      ),
    ],
  ),
];

/// The official apps and sites for [place], or none.
List<TempleLink> templeLinksFor(String place) {
  final key = place.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  for (final t in _temples) {
    if (t.names.contains(key)) return t.links;
  }
  return const [];
}
