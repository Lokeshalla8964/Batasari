/// Temples' own official apps and booking websites (Lokesh's notebook,
/// 17 Oct 2026: "add the TTD app to the Tirupati one, and for other
/// temples also, if they have their own"). A temple with no app of its
/// own gets its official website.
///
/// Only the temple's own. Fake "darshan booking" apps and sites that
/// take money are common - Google Play lists a dozen for TTD alone - so
/// every entry was checked by hand on 17 Oct 2026, and kept only on
/// firm evidence:
///
/// - A government address (.gov.in): TTD's booking portal, Yadagirigutta,
///   Mahakaleshwar (shrimahakaleshwar.com forwards there), the
///   Badrinath-Kedarnath committee, and Tamil Nadu's temple sites, which
///   the state's HR&CE department runs under hrce.tn.gov.in (a made-up
///   name there doesn't load, so only real ones exist).
/// - An app linked from the temple's own website, with the Play listing
///   live: TTDevasthanams ("TTD Official", 10M+), Shri Kashi Vishwanath
///   Temple, Maa Vaishno Devi ("SMVDSB"), Shree Saibaba Sansthan Shirdi
///   (the trust, 1M+) and Omkareshwar ("Shri Omkareshwar Mandir Trust").
/// - A website named as official by the government or the news:
///   Srisailam (the Endowments Department's fake-website warning, Nov
///   2025), Kanaka Durga (its App Store app, copyright the Devasthanam,
///   names it), Sabarimala's virtual queue (Deccan Herald, ETV Bharat),
///   Guruvayur (PTI, Aug 2026), Padmanabhaswamy, Jagannath (launched by
///   the temple administration, 2019), Kashi Vishwanath, Somnath (the
///   trust's portal, 2022), Siddhivinayak, Ram Mandir and Dwarkadhish
///   (the Culture Ministry's utsav.gov.in gives the temple's email there).
///
/// Left out until they can be checked: TTD's new Venkatadri app (not yet
/// on Google Play), Bhadrachalam (its old booking address now belongs
/// to a private company), Amarnath (the shrine board's site didn't
/// load), Kukke Subramanya (site down), and Dharmasthala, Udupi,
/// Baidyanath and Kamakhya (no independent source for their sites).
library;

class TempleLink {
  const TempleLink({
    required this.title,
    required this.about,
    this.publisher,
    this.androidPackage,
    this.iosAppId,
    this.webUrl,
  });

  /// "TTDevasthanams".
  final String title;

  /// One line on what it does.
  final String about;

  /// Who runs it: the temple trust, board or department.
  final String? publisher;

  /// Google Play id, when there is an official app.
  final String? androidPackage;

  /// App Store id, when there is an official app.
  final String? iosAppId;

  /// The official website.
  final String? webUrl;

  bool get isApp => androidPackage != null || iosAppId != null;
}

class _Temple {
  const _Temple({
    this.names = const [],
    required this.wikidata,
    required this.links,
  });

  /// Our own guides' names for it, lower case ("tirupati"), for places
  /// that come without a Wikidata id.
  final List<String> names;

  /// Its Wikidata ids: the temple (as famous places and Nearby know it),
  /// any other temple the same trust runs, and a town that is the
  /// temple's own (Tirumala, Shirdi).
  final List<String> wikidata;

  final List<TempleLink> links;
}

const _byTemple = "Run by the temple itself, not by an agent.";
const _byCommittee = "Run by the temple committee itself, not by an agent.";
const _tamilNadu = "Tamil Nadu HR&CE Department";
const _byTamilNadu = "Run by Tamil Nadu's temple department, not by an agent.";

const _ttd = TempleLink(
  title: "TTDevasthanams",
  publisher: "Tirumala Tirupati Devasthanams",
  about: "Darshan, rooms and sevas, booked with TTD itself.",
  androidPackage: "com.ttdapp",
  iosAppId: "1217015929",
  webUrl: "https://ttdevasthanams.ap.gov.in/",
);

const _bktc = TempleLink(
  title: "Kedarnath and Badrinath",
  publisher: "Shri Badarinath Kedarnath Temple Committee",
  about: _byCommittee,
  webUrl: "https://badrinath-kedarnath.gov.in/",
);

const _temples = <_Temple>[
  // ---------------- Andhra Pradesh and Telangana
  _Temple(
    names: ["tirupati", "tirumala"],
    wikidata: [
      "Q9375937", // Tirumala Venkateswara Temple
      "Q24908589", // Padmavathi Temple, Tiruchanur (run by TTD)
      "Q16902235", // Sri Kodandaramaswami Temple, Tirupati (run by TTD)
      "Q1436816", // Tirupati
      "Q3424247", // Tirumala
    ],
    links: [_ttd],
  ),
  _Temple(
    names: ["srisailam"],
    wikidata: ["Q2767976", "Q2269015"], // Mallikarjuna Temple, Srisailam
    links: [
      TempleLink(
        title: "Srisaila Devasthanam",
        publisher: "Srisaila Devasthanam",
        about: _byTemple,
        webUrl: "https://www.srisailadevasthanam.org/",
      ),
    ],
  ),
  _Temple(
    names: ["yadagirigutta", "yadadri"],
    wikidata: ["Q8046503", "Q577793"], // Yadagirigutta Temple, the town
    links: [
      TempleLink(
        title: "Yadagirigutta Temple",
        publisher: "Sri Lakshmi Narasimha Swamy Devasthanam",
        about: _byTemple,
        webUrl: "https://yadagiriguttatemple.telangana.gov.in/",
      ),
    ],
  ),
  _Temple(
    wikidata: ["Q6360375"], // Kanaka Durga Temple, Vijayawada
    links: [
      TempleLink(
        title: "Kanaka Durga Temple",
        publisher: "Sri Durga Malleswara Swamy Varla Devasthanam",
        about: _byTemple,
        webUrl: "https://kanakadurgamma.org/",
      ),
    ],
  ),

  // ---------------- Tamil Nadu
  _Temple(
    wikidata: ["Q1424358"],
    links: [
      TempleLink(
        title: "Meenakshi Temple",
        publisher: _tamilNadu,
        about: _byTamilNadu,
        webUrl: "https://maduraimeenakshi.hrce.tn.gov.in/",
      ),
    ],
  ),
  _Temple(
    wikidata: ["Q1587164"],
    links: [
      TempleLink(
        title: "Kapaleeshwarar Temple",
        publisher: _tamilNadu,
        about: _byTamilNadu,
        webUrl: "https://mylaikapaleeswarar.hrce.tn.gov.in/",
      ),
    ],
  ),
  _Temple(
    wikidata: ["Q14565670"],
    links: [
      TempleLink(
        title: "Ramanathaswamy Temple",
        publisher: _tamilNadu,
        about: _byTamilNadu,
        webUrl: "https://rameswaramramanathar.hrce.tn.gov.in/",
      ),
    ],
  ),
  _Temple(
    wikidata: ["Q2671548"],
    links: [
      TempleLink(
        title: "Srirangam Temple",
        publisher: _tamilNadu,
        about: _byTamilNadu,
        webUrl: "https://srirangamranganathar.hrce.tn.gov.in/",
      ),
    ],
  ),
  _Temple(
    wikidata: ["Q3523924"],
    links: [
      TempleLink(
        title: "Arunachaleswarar Temple",
        publisher: _tamilNadu,
        about: _byTamilNadu,
        webUrl: "https://annamalaiyar.hrce.tn.gov.in/",
      ),
    ],
  ),
  _Temple(
    wikidata: ["Q3533841"], // Dhandayuthapani Swamy Temple, Palani
    links: [
      TempleLink(
        title: "Palani Murugan Temple",
        publisher: _tamilNadu,
        about: _byTamilNadu,
        webUrl: "https://palanimurugan.hrce.tn.gov.in/",
      ),
    ],
  ),

  // ---------------- Kerala
  _Temple(
    wikidata: ["Q1520207"],
    links: [
      TempleLink(
        title: "Sabarimala Online",
        publisher: "Travancore Devaswom Board",
        about:
            "Darshan slots (the virtual queue), booked with the board itself.",
        webUrl: "https://sabarimalaonline.org/",
      ),
    ],
  ),
  _Temple(
    wikidata: ["Q2666459"],
    links: [
      TempleLink(
        title: "Guruvayur Devaswom",
        publisher: "Guruvayur Devaswom",
        about: _byTemple,
        webUrl: "https://guruvayurdevaswom.in/",
      ),
    ],
  ),
  _Temple(
    wikidata: ["Q1473969"],
    links: [
      TempleLink(
        title: "Sree Padmanabhaswamy Temple",
        publisher: "Sree Padmanabhaswamy Temple",
        about: _byTemple,
        webUrl: "https://spst.in/",
      ),
    ],
  ),

  // ---------------- North, west and east
  _Temple(
    wikidata: ["Q3675"],
    links: [
      TempleLink(
        title: "Shri Kashi Vishwanath Temple",
        publisher: "Shri Kashi Vishwanath Temple Trust",
        about: _byTemple,
        androidPackage: "www.shrikashivishwanath.org.kashivishwanath",
        iosAppId: "6720722966",
        webUrl: "https://www.shrikashivishwanath.org/",
      ),
    ],
  ),
  _Temple(
    wikidata: ["Q611371"],
    links: [
      TempleLink(
        title: "Maa Vaishno Devi",
        publisher: "Shri Mata Vaishno Devi Shrine Board",
        about: "Run by the shrine board itself, not by an agent.",
        androidPackage: "com.smvdsb.vaishno_devi_app",
        iosAppId: "6767143156",
        webUrl: "https://www.maavaishnodevi.org/",
      ),
    ],
  ),
  _Temple(
    wikidata: ["Q1949112"], // Shirdi
    links: [
      TempleLink(
        title: "Shree Saibaba Sansthan Shirdi",
        publisher: "Shree Saibaba Sansthan Trust, Shirdi",
        about: _byTemple,
        androidPackage: "com.webwerks.saiapplication",
        webUrl: "https://sai.org.in/",
      ),
    ],
  ),
  _Temple(
    wikidata: ["Q13115097"],
    links: [
      TempleLink(
        title: "Siddhivinayak Temple",
        publisher: "Shree Siddhivinayak Ganapati Mandir Trust",
        about: _byTemple,
        webUrl: "https://www.siddhivinayak.org/",
      ),
    ],
  ),
  _Temple(
    wikidata: ["Q1143887"],
    links: [
      TempleLink(
        title: "Somnath Temple",
        publisher: "Shree Somnath Trust",
        about: _byTemple,
        webUrl: "https://somnath.org/",
      ),
    ],
  ),
  _Temple(
    wikidata: ["Q1268294"],
    links: [
      TempleLink(
        title: "Dwarkadhish Temple",
        about: _byTemple,
        webUrl: "https://www.dwarkadhish.org/",
      ),
    ],
  ),
  _Temple(
    wikidata: ["Q96401169"],
    links: [
      TempleLink(
        title: "Ram Mandir, Ayodhya",
        publisher: "Shri Ram Janmbhoomi Teerth Kshetra",
        about: _byTemple,
        webUrl: "https://srjbtkshetra.org/",
      ),
    ],
  ),
  _Temple(
    wikidata: ["Q2721992"],
    links: [
      TempleLink(
        title: "Mahakaleshwar Temple",
        publisher: "Shri Mahakaleshwar Temple Management Committee, Ujjain",
        about: _byCommittee,
        webUrl: "https://www.shrimahakaleshwar.mp.gov.in/",
      ),
    ],
  ),
  _Temple(
    wikidata: ["Q1093334"],
    links: [
      TempleLink(
        title: "Omkareshwar",
        publisher: "Shri Omkareshwar Mandir Trust",
        about: _byTemple,
        androidPackage: "com.shriomkareshwar",
        webUrl: "https://www.shriomkareshwar.org/",
      ),
    ],
  ),
  _Temple(
    wikidata: ["Q1678260"],
    links: [
      TempleLink(
        title: "Shree Jagannatha Temple",
        publisher: "Shree Jagannatha Temple Administration, Puri",
        about: _byTemple,
        webUrl: "https://www.shreejagannatha.in/",
      ),
    ],
  ),
  _Temple(wikidata: ["Q866014"], links: [_bktc]), // Kedarnath Temple
  _Temple(wikidata: ["Q799695"], links: [_bktc]), // Badrinath Temple
];

/// The official apps and sites for [place], or none.
///
/// [wikidata] is the place's Wikidata id ("Q9375937", or Nearby's
/// "wikidata/Q9375937"). A place that has one is matched by it alone,
/// never by name: plenty of temples share a name ("Mallikarjuna Temple").
List<TempleLink> templeLinksFor(String place, {String? wikidata}) {
  final id = wikidata?.split("/").last;
  if (id != null && RegExp(r"^Q\d+$").hasMatch(id)) {
    for (final t in _temples) {
      if (t.wikidata.contains(id)) return t.links;
    }
    return const [];
  }

  final key = place.trim().toLowerCase().replaceAll(RegExp(r"\s+"), " ");
  for (final t in _temples) {
    if (t.names.contains(key)) return t.links;
  }
  return const [];
}

/// Every temple's links, for tests.
Iterable<TempleLink> get allTempleLinks => _temples.expand((t) => t.links);

/// Every Wikidata id listed, for tests.
Iterable<String> get allTempleIds => _temples.expand((t) => t.wikidata);
