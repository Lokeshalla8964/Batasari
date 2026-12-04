import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

/// Places across India for search suggestions - cities, hill stations,
/// beaches, pilgrimage and heritage sites, parks and treks.
///
/// Built in rather than fetched: suggestions appear as you type, work
/// offline, and need no geocoding service (the free ones forbid
/// type-ahead use). Only names and states - nothing here claims a
/// guide exists; the 12 places with full guides are in
/// destination_data.dart.
///
/// The hand-picked list below is joined at start-up by about 3,900 more
/// from Wikidata - every state, city and well-known sight - in
/// assets/data/india_places.tsv (see tool/india_places/build.js), so a
/// search for "ra" offers Rajasthan, Ranchi and Rameswaram the moment
/// it is typed.
enum PlaceKind { city, hills, beach, pilgrimage, heritage, nature, adventure }

class IndiaPlace {
  final String name;

  /// Empty for a state or union territory itself.
  final String state;
  final PlaceKind kind;

  /// What it is in a word or two - "Waterfall", "City", "State" - for
  /// places from the index; the hand-picked ones fall back to [kind].
  final String? label;

  final double? lat;
  final double? lng;

  /// Its Wikidata id ("Q1437"), so its famous sights are looked up for
  /// exactly this place and not another of the same name.
  final String? wikidata;

  /// How well known it is - roughly, how many Wikipedia editions write
  /// about it. Ranks suggestions.
  final int fame;

  final bool worldHeritage;

  /// Other names it is searched by ("Rajamahendravaram" for
  /// Rajahmundry).
  final List<String> aliases;

  /// A free photo of it on Wikimedia: "c:ab/File.jpg" on Commons,
  /// "e:ab/File.jpg" on English Wikipedia (see
  /// tool/india_places/build.js). Null for about a third of places.
  final String? photo;

  const IndiaPlace(
    this.name,
    this.state,
    this.kind, {
    this.label,
    this.lat,
    this.lng,
    this.wikidata,
    this.fame = 0,
    this.worldHeritage = false,
    this.aliases = const [],
    this.photo,
  });

  /// Widths Wikimedia makes copies at. Any other width is refused
  /// (HTTP 400): asking for 640 left every place page's photo blank.
  static const photoWidths = [120, 250, 330, 500];

  /// A copy of [photo] about [width] pixels wide, straight from Wikimedia
  /// - or null when there is no photo. [width] is rounded down to one of
  /// [photoWidths] (500 at most).
  String? photoUrl(int width) {
    final p = photo;

    if (p == null || p.length < 7 || p[1] != ":" || p[4] != "/") return null;

    final wiki = p.startsWith("c:") ? "commons" : "en";
    final hash = p.substring(2, 4);
    final file = Uri.encodeComponent(p.substring(5));
    final size = photoWidths.lastWhere(
      (w) => w <= width,
      orElse: () => photoWidths.first,
    );

    return "https://upload.wikimedia.org/wikipedia/$wiki/thumb/"
        "${hash[0]}/$hash/$file/${size}px-$file";
  }

  /// The photo's own page, naming its author and licence.
  String? get photoPage {
    final p = photo;

    if (p == null || p.length < 7) return null;

    final file = Uri.encodeComponent(p.substring(5));

    return p.startsWith("c:")
        ? "https://commons.wikimedia.org/wiki/File:$file"
        : "https://en.wikipedia.org/wiki/File:$file";
  }

  String get kindLabel =>
      label ??
      switch (kind) {
        PlaceKind.city => "City",
        PlaceKind.hills => "Hill station",
        PlaceKind.beach => "Beach",
        PlaceKind.pilgrimage => "Pilgrimage",
        PlaceKind.heritage => "Heritage",
        PlaceKind.nature => "Nature",
        PlaceKind.adventure => "Adventure",
      };

  /// "City · Karnataka"; just "State" for a state.
  String get subtitle => state.isEmpty ? kindLabel : "$kindLabel · $state";
}

const _c = PlaceKind.city;
const _h = PlaceKind.hills;
const _b = PlaceKind.beach;
const _p = PlaceKind.pilgrimage;
const _r = PlaceKind.heritage;
const _n = PlaceKind.nature;
const _a = PlaceKind.adventure;

const String _tg = "Telangana";
const String _ap = "Andhra Pradesh";
const String _ka = "Karnataka";
const String _tn = "Tamil Nadu";
const String _kl = "Kerala";
const String _mh = "Maharashtra";
const String _ga = "Goa";
const String _gj = "Gujarat";
const String _rj = "Rajasthan";
const String _up = "Uttar Pradesh";
const String _uk = "Uttarakhand";
const String _hp = "Himachal Pradesh";
const String _jk = "Jammu & Kashmir";
const String _mp = "Madhya Pradesh";
const String _wb = "West Bengal";
const String _od = "Odisha";

const List<IndiaPlace> indiaPlaces = [
  // ---------------------------------------------------------- Telangana
  IndiaPlace("Hyderabad", _tg, _c),
  IndiaPlace("Secunderabad", _tg, _c),
  IndiaPlace("Warangal", _tg, _r),
  IndiaPlace("Karimnagar", _tg, _c),
  IndiaPlace("Nizamabad", _tg, _c),
  IndiaPlace("Khammam", _tg, _c),
  IndiaPlace("Nalgonda", _tg, _c),
  IndiaPlace("Mahbubnagar", _tg, _c),
  IndiaPlace("Adilabad", _tg, _c),
  IndiaPlace("Siddipet", _tg, _c),
  IndiaPlace("Vikarabad", _tg, _c),
  IndiaPlace("Ananthagiri Hills", _tg, _h),
  IndiaPlace("Bhadrachalam", _tg, _p),
  IndiaPlace("Yadagirigutta", _tg, _p),
  IndiaPlace("Vemulawada", _tg, _p),
  IndiaPlace("Basara", _tg, _p),
  IndiaPlace("Bhongir", _tg, _r),
  IndiaPlace("Ramappa Temple", _tg, _r),
  IndiaPlace("Nagarjuna Sagar", _tg, _n),
  IndiaPlace("Kuntala Waterfall", _tg, _n),
  IndiaPlace("Bogatha Waterfall", _tg, _n),
  IndiaPlace("Pakhal Lake", _tg, _n),
  IndiaPlace("Laknavaram Lake", _tg, _n),
  IndiaPlace("Pochampally", _tg, _r),

  // ---------------------------------------------------- Andhra Pradesh
  IndiaPlace("Vijayawada", _ap, _c),
  IndiaPlace("Visakhapatnam", _ap, _c),
  IndiaPlace("Guntur", _ap, _c),
  IndiaPlace("Nellore", _ap, _c),
  IndiaPlace("Kurnool", _ap, _c),
  IndiaPlace("Tirupati", _ap, _p),
  IndiaPlace("Tirumala", _ap, _p),
  IndiaPlace("Kakinada", _ap, _c),
  IndiaPlace("Rajahmundry", _ap, _c),
  IndiaPlace("Anantapur", _ap, _c),
  IndiaPlace("Kadapa", _ap, _c),
  IndiaPlace("Ongole", _ap, _c),
  IndiaPlace("Srikakulam", _ap, _c),
  IndiaPlace("Araku Valley", _ap, _h),
  IndiaPlace("Lambasingi", _ap, _h),
  IndiaPlace("Horsley Hills", _ap, _h),
  IndiaPlace("Srisailam", _ap, _p),
  IndiaPlace("Srikalahasti", _ap, _p),
  IndiaPlace("Mantralayam", _ap, _p),
  IndiaPlace("Ahobilam", _ap, _p),
  IndiaPlace("Annavaram", _ap, _p),
  IndiaPlace("Simhachalam", _ap, _p),
  IndiaPlace("Puttaparthi", _ap, _p),
  IndiaPlace("Gandikota", _ap, _r),
  IndiaPlace("Lepakshi", _ap, _r),
  IndiaPlace("Belum Caves", _ap, _n),
  IndiaPlace("Borra Caves", _ap, _n),
  IndiaPlace("Papi Kondalu", _ap, _n),
  IndiaPlace("Maredumilli", _ap, _n),
  IndiaPlace("Talakona", _ap, _n),
  IndiaPlace("Ethipothala Falls", _ap, _n),
  IndiaPlace("Rushikonda Beach", _ap, _b),
  IndiaPlace("Yarada Beach", _ap, _b),
  IndiaPlace("Suryalanka Beach", _ap, _b),

  // --------------------------------------------------------- Karnataka
  IndiaPlace("Bengaluru", _ka, _c),
  IndiaPlace("Mysuru", _ka, _c),
  IndiaPlace("Mangaluru", _ka, _c),
  IndiaPlace("Hubballi", _ka, _c),
  IndiaPlace("Belagavi", _ka, _c),
  IndiaPlace("Kalaburagi", _ka, _c),
  IndiaPlace("Bidar", _ka, _r),
  IndiaPlace("Udupi", _ka, _p),
  IndiaPlace("Coorg", _ka, _h),
  IndiaPlace("Chikmagalur", _ka, _h),
  IndiaPlace("Sakleshpur", _ka, _h),
  IndiaPlace("Kudremukh", _ka, _a),
  IndiaPlace("Agumbe", _ka, _n),
  IndiaPlace("Nandi Hills", _ka, _h),
  IndiaPlace("Hampi", _ka, _r),
  IndiaPlace("Badami", _ka, _r),
  IndiaPlace("Belur", _ka, _r),
  IndiaPlace("Halebidu", _ka, _r),
  IndiaPlace("Gokarna", _ka, _b),
  IndiaPlace("Murudeshwar", _ka, _p),
  IndiaPlace("Dharmasthala", _ka, _p),
  IndiaPlace("Kukke Subramanya", _ka, _p),
  IndiaPlace("Sringeri", _ka, _p),
  IndiaPlace("Jog Falls", _ka, _n),
  IndiaPlace("Dandeli", _ka, _a),
  IndiaPlace("Bandipur", _ka, _n),
  IndiaPlace("Kabini", _ka, _n),

  // --------------------------------------------------------- Tamil Nadu
  IndiaPlace("Chennai", _tn, _c),
  IndiaPlace("Coimbatore", _tn, _c),
  IndiaPlace("Madurai", _tn, _p),
  IndiaPlace("Tiruchirappalli", _tn, _c),
  IndiaPlace("Salem", _tn, _c),
  IndiaPlace("Vellore", _tn, _c),
  IndiaPlace("Thanjavur", _tn, _r),
  IndiaPlace("Kanchipuram", _tn, _p),
  IndiaPlace("Ooty", _tn, _h),
  IndiaPlace("Kodaikanal", _tn, _h),
  IndiaPlace("Coonoor", _tn, _h),
  IndiaPlace("Yercaud", _tn, _h),
  IndiaPlace("Yelagiri", _tn, _h),
  IndiaPlace("Valparai", _tn, _h),
  IndiaPlace("Mahabalipuram", _tn, _r),
  IndiaPlace("Rameswaram", _tn, _p),
  IndiaPlace("Dhanushkodi", _tn, _b),
  IndiaPlace("Kanyakumari", _tn, _b),
  IndiaPlace("Tiruvannamalai", _tn, _p),
  IndiaPlace("Palani", _tn, _p),
  IndiaPlace("Velankanni", _tn, _p),
  IndiaPlace("Hogenakkal Falls", _tn, _n),
  IndiaPlace("Courtallam", _tn, _n),
  IndiaPlace("Karaikudi", _tn, _r),

  // ------------------------------------------------------------ Kerala
  IndiaPlace("Kochi", _kl, _c),
  IndiaPlace("Thiruvananthapuram", _kl, _c),
  IndiaPlace("Kozhikode", _kl, _c),
  IndiaPlace("Thrissur", _kl, _c),
  IndiaPlace("Munnar", _kl, _h),
  IndiaPlace("Wayanad", _kl, _h),
  IndiaPlace("Vagamon", _kl, _h),
  IndiaPlace("Thekkady", _kl, _n),
  IndiaPlace("Alleppey", _kl, _n),
  IndiaPlace("Kumarakom", _kl, _n),
  IndiaPlace("Varkala", _kl, _b),
  IndiaPlace("Kovalam", _kl, _b),
  IndiaPlace("Athirappilly Falls", _kl, _n),
  IndiaPlace("Sabarimala", _kl, _p),
  IndiaPlace("Guruvayur", _kl, _p),

  // ------------------------------------------------------- Maharashtra
  IndiaPlace("Mumbai", _mh, _c),
  IndiaPlace("Pune", _mh, _c),
  IndiaPlace("Nagpur", _mh, _c),
  IndiaPlace("Nashik", _mh, _c),
  IndiaPlace("Aurangabad", _mh, _c),
  IndiaPlace("Kolhapur", _mh, _c),
  IndiaPlace("Lonavala", _mh, _h),
  IndiaPlace("Mahabaleshwar", _mh, _h),
  IndiaPlace("Panchgani", _mh, _h),
  IndiaPlace("Matheran", _mh, _h),
  IndiaPlace("Alibaug", _mh, _b),
  IndiaPlace("Tarkarli", _mh, _b),
  IndiaPlace("Ganpatipule", _mh, _b),
  IndiaPlace("Ajanta Caves", _mh, _r),
  IndiaPlace("Ellora Caves", _mh, _r),
  IndiaPlace("Shirdi", _mh, _p),
  IndiaPlace("Trimbakeshwar", _mh, _p),
  IndiaPlace("Pandharpur", _mh, _p),
  IndiaPlace("Lonar Lake", _mh, _n),
  IndiaPlace("Tadoba", _mh, _n),

  // -------------------------------------------------------------- Goa
  IndiaPlace("Goa", _ga, _b),
  IndiaPlace("Panaji", _ga, _c),
  IndiaPlace("Calangute", _ga, _b),
  IndiaPlace("Baga", _ga, _b),
  IndiaPlace("Anjuna", _ga, _b),
  IndiaPlace("Palolem", _ga, _b),
  IndiaPlace("Dudhsagar Falls", _ga, _n),

  // ---------------------------------------------------------- Gujarat
  IndiaPlace("Ahmedabad", _gj, _c),
  IndiaPlace("Surat", _gj, _c),
  IndiaPlace("Vadodara", _gj, _c),
  IndiaPlace("Rajkot", _gj, _c),
  IndiaPlace("Rann of Kutch", _gj, _n),
  IndiaPlace("Dwarka", _gj, _p),
  IndiaPlace("Somnath", _gj, _p),
  IndiaPlace("Gir National Park", _gj, _n),
  IndiaPlace("Saputara", _gj, _h),
  IndiaPlace("Statue of Unity", _gj, _r),
  IndiaPlace("Diu", "Daman & Diu", _b),

  // -------------------------------------------------------- Rajasthan
  IndiaPlace("Jaipur", _rj, _r),
  IndiaPlace("Jodhpur", _rj, _r),
  IndiaPlace("Udaipur", _rj, _r),
  IndiaPlace("Jaisalmer", _rj, _r),
  IndiaPlace("Pushkar", _rj, _p),
  IndiaPlace("Ajmer", _rj, _p),
  IndiaPlace("Mount Abu", _rj, _h),
  IndiaPlace("Bikaner", _rj, _c),
  IndiaPlace("Chittorgarh", _rj, _r),
  IndiaPlace("Kumbhalgarh", _rj, _r),
  IndiaPlace("Ranthambore", _rj, _n),

  // ----------------------------------------------- Delhi, Punjab, UP
  IndiaPlace("Delhi", "Delhi", _c),
  IndiaPlace("Noida", _up, _c),
  IndiaPlace("Gurugram", "Haryana", _c),
  IndiaPlace("Chandigarh", "Chandigarh", _c),
  IndiaPlace("Amritsar", "Punjab", _p),
  IndiaPlace("Ludhiana", "Punjab", _c),
  IndiaPlace("Lucknow", _up, _c),
  IndiaPlace("Kanpur", _up, _c),
  IndiaPlace("Varanasi", _up, _p),
  IndiaPlace("Agra", _up, _r),
  IndiaPlace("Prayagraj", _up, _p),
  IndiaPlace("Ayodhya", _up, _p),
  IndiaPlace("Mathura", _up, _p),
  IndiaPlace("Vrindavan", _up, _p),
  IndiaPlace("Fatehpur Sikri", _up, _r),

  // -------------------------------------------------------- Uttarakhand
  IndiaPlace("Dehradun", _uk, _c),
  IndiaPlace("Rishikesh", _uk, _a),
  IndiaPlace("Haridwar", _uk, _p),
  IndiaPlace("Mussoorie", _uk, _h),
  IndiaPlace("Nainital", _uk, _h),
  IndiaPlace("Auli", _uk, _h),
  IndiaPlace("Lansdowne", _uk, _h),
  IndiaPlace("Almora", _uk, _h),
  IndiaPlace("Ranikhet", _uk, _h),
  IndiaPlace("Chopta", _uk, _a),
  IndiaPlace("Kedarnath", _uk, _p),
  IndiaPlace("Badrinath", _uk, _p),
  IndiaPlace("Valley of Flowers", _uk, _n),
  IndiaPlace("Jim Corbett", _uk, _n),
  IndiaPlace("Kedarkantha", _uk, _a),

  // ---------------------------------------------------- Himachal Pradesh
  IndiaPlace("Shimla", _hp, _h),
  IndiaPlace("Manali", _hp, _h),
  IndiaPlace("Dharamshala", _hp, _h),
  IndiaPlace("McLeod Ganj", _hp, _h),
  IndiaPlace("Kasol", _hp, _a),
  IndiaPlace("Kasauli", _hp, _h),
  IndiaPlace("Dalhousie", _hp, _h),
  IndiaPlace("Spiti Valley", _hp, _a),
  IndiaPlace("Bir Billing", _hp, _a),
  IndiaPlace("Tirthan Valley", _hp, _n),
  IndiaPlace("Triund", _hp, _a),
  IndiaPlace("Hampta Pass", _hp, _a),

  // ----------------------------------------------- J&K and Ladakh
  IndiaPlace("Srinagar", _jk, _h),
  IndiaPlace("Gulmarg", _jk, _h),
  IndiaPlace("Pahalgam", _jk, _h),
  IndiaPlace("Sonamarg", _jk, _h),
  IndiaPlace("Vaishno Devi", _jk, _p),
  IndiaPlace("Jammu", _jk, _c),
  IndiaPlace("Leh", "Ladakh", _a),
  IndiaPlace("Nubra Valley", "Ladakh", _a),
  IndiaPlace("Pangong Lake", "Ladakh", _n),

  // --------------------------------------------------- Madhya Pradesh
  IndiaPlace("Bhopal", _mp, _c),
  IndiaPlace("Indore", _mp, _c),
  IndiaPlace("Gwalior", _mp, _r),
  IndiaPlace("Ujjain", _mp, _p),
  IndiaPlace("Omkareshwar", _mp, _p),
  IndiaPlace("Khajuraho", _mp, _r),
  IndiaPlace("Orchha", _mp, _r),
  IndiaPlace("Mandu", _mp, _r),
  IndiaPlace("Sanchi", _mp, _r),
  IndiaPlace("Pachmarhi", _mp, _h),
  IndiaPlace("Kanha", _mp, _n),
  IndiaPlace("Bandhavgarh", _mp, _n),

  // ----------------------------------------------------------- East
  IndiaPlace("Kolkata", _wb, _c),
  IndiaPlace("Darjeeling", _wb, _h),
  IndiaPlace("Kalimpong", _wb, _h),
  IndiaPlace("Siliguri", _wb, _c),
  IndiaPlace("Digha", _wb, _b),
  IndiaPlace("Sundarbans", _wb, _n),
  IndiaPlace("Sandakphu", _wb, _a),
  IndiaPlace("Bhubaneswar", _od, _c),
  IndiaPlace("Puri", _od, _p),
  IndiaPlace("Konark", _od, _r),
  IndiaPlace("Chilika Lake", _od, _n),
  IndiaPlace("Patna", "Bihar", _c),
  IndiaPlace("Bodh Gaya", "Bihar", _p),
  IndiaPlace("Nalanda", "Bihar", _r),
  IndiaPlace("Ranchi", "Jharkhand", _c),
  IndiaPlace("Raipur", "Chhattisgarh", _c),

  // ------------------------------------------------------- North-east
  IndiaPlace("Guwahati", "Assam", _c),
  IndiaPlace("Kaziranga", "Assam", _n),
  IndiaPlace("Shillong", "Meghalaya", _h),
  IndiaPlace("Cherrapunji", "Meghalaya", _n),
  IndiaPlace("Dawki", "Meghalaya", _n),
  IndiaPlace("Gangtok", "Sikkim", _h),
  IndiaPlace("Tawang", "Arunachal Pradesh", _h),
  IndiaPlace("Ziro", "Arunachal Pradesh", _n),
  IndiaPlace("Kohima", "Nagaland", _h),
  IndiaPlace("Imphal", "Manipur", _c),
  IndiaPlace("Aizawl", "Mizoram", _h),
  IndiaPlace("Agartala", "Tripura", _c),

  // ------------------------------------------------------------ Islands
  IndiaPlace("Port Blair", "Andaman & Nicobar", _b),
  IndiaPlace("Havelock Island", "Andaman & Nicobar", _b),
  IndiaPlace("Neil Island", "Andaman & Nicobar", _b),
  IndiaPlace("Puducherry", "Puducherry", _b),
  IndiaPlace("Lakshadweep", "Lakshadweep", _b),
];

/// Shown when nothing is trending yet: well-known picks, labelled as
/// such - never as "trending", which would claim activity that isn't
/// there.
const List<String> popularInIndia = [
  "Goa",
  "Manali",
  "Tirupati",
  "Hampi",
  "Coorg",
  "Puducherry",
  "Araku Valley",
  "Rishikesh",
];

/// Other names people type for the same place - old names, short
/// forms and spellings. A hand-picked place takes them when it joins the
/// index ([mergePlaces]); any other place in the list is found by them
/// in search too (Shivamogga, Berhampur - his notes, 3 Dec 2026).
const Map<String, String> _aliases = {
  "bangalore": "Bengaluru",
  "mysore": "Mysuru",
  "mangalore": "Mangaluru",
  "hubli": "Hubballi",
  "belgaum": "Belagavi",
  "gulbarga": "Kalaburagi",
  "vizag": "Visakhapatnam",
  "vishakapatnam": "Visakhapatnam",
  "vishakhapatnam": "Visakhapatnam",
  "rajamahendravaram": "Rajahmundry",
  "rajamundry": "Rajahmundry",
  "bezawada": "Vijayawada",
  "tirupathi": "Tirupati",
  "badrachalam": "Bhadrachalam",
  "srisailum": "Srisailam",
  "basar": "Basara",
  "orugallu": "Warangal",
  "palamuru": "Mahbubnagar",
  "mahabubnagar": "Mahbubnagar",
  "samalkot": "Samarlakota",
  "samalkota": "Samarlakota",
  "berhampur": "Brahmapur",
  "cuddapah": "Kadapa",
  "shivamogga": "Shimoga",
  "bellary": "Ballari",
  "davangere": "Davanagere",
  "kanya kumari": "Kanyakumari",
  "yadadri": "Yadagirigutta",
  "trivandrum": "Thiruvananthapuram",
  "calicut": "Kozhikode",
  "cochin": "Kochi",
  "alappuzha": "Alleppey",
  "pondicherry": "Puducherry",
  "pondy": "Puducherry",
  "tanjore": "Thanjavur",
  "tuticorin": "Thoothukudi",
  "quilon": "Kollam",
  "trichur": "Thrissur",
  "palghat": "Palakkad",
  "cannanore": "Kannur",
  "kodagu": "Coorg",
  "chikkamagaluru": "Chikmagalur",
  "udhagamandalam": "Ooty",
  "ootacamund": "Ooty",
  "trichy": "Tiruchirappalli",
  "madras": "Chennai",
  "bombay": "Mumbai",
  "calcutta": "Kolkata",
  "baroda": "Vadodara",
  "poona": "Pune",
  "nasik": "Nashik",
  "simla": "Shimla",
  "gauhati": "Guwahati",
  "cawnpore": "Kanpur",
  "gurgaon": "Gurugram",
  "allahabad": "Prayagraj",
  "benares": "Varanasi",
  "banaras": "Varanasi",
  "kashi": "Varanasi",
  "sambhajinagar": "Aurangabad",
  "mahabalipuram": "Mahabalipuram",
  "mamallapuram": "Mahabalipuram",
  "sohra": "Cherrapunji",
  "swaraj dweep": "Havelock Island",
  "ladakh": "Leh",
  "kutch": "Rann of Kutch",
  "corbett": "Jim Corbett",
};

// ============================================================
// THE FULL INDEX
// ============================================================

/// The icon group for a kind from the index ("Waterfall" -> nature).
PlaceKind placeKindFor(String label) => switch (label) {
  "Hill station" => PlaceKind.hills,
  "Beach" || "Island" => PlaceKind.beach,
  "Temple" ||
  "Jain temple" ||
  "Buddhist temple" ||
  "Stupa" ||
  "Gurudwara" ||
  "Dargah" ||
  "Mosque" ||
  "Church" ||
  "Place of worship" ||
  "Ghat" => PlaceKind.pilgrimage,
  "Fort" ||
  "Palace" ||
  "Mausoleum" ||
  "Stepwell" ||
  "Museum" ||
  "Heritage site" ||
  "Monument" ||
  "Attraction" ||
  "Amusement park" => PlaceKind.heritage,
  "Waterfall" ||
  "Cave" ||
  "National park" ||
  "Tiger reserve" ||
  "Wildlife sanctuary" ||
  "Biosphere reserve" ||
  "Nature reserve" ||
  "Valley" ||
  "Lake" ||
  "Dam" ||
  "Zoo" ||
  "Botanical garden" ||
  "Garden" ||
  "Park" => PlaceKind.nature,
  "Mountain" || "Hill" || "Mountain pass" => PlaceKind.adventure,
  _ => PlaceKind.city,
};

/// Regions rather than places: a hand-picked place is never merged into
/// one through a nickname ("ladakh" is typed for Leh, but Leh is not
/// the union territory of Ladakh).
const Set<String> _regionKinds = {
  "State",
  "Union territory",
  "District",
  "Neighbourhood",
};

/// The rows of assets/data/india_places.tsv: name, state, kind, lat,
/// lng, fame, Wikidata id, World Heritage (1/0), other names ("|"),
/// photo.
@visibleForTesting
List<IndiaPlace> parsePlaceIndex(String tsv) {
  final places = <IndiaPlace>[];

  for (final line in const LineSplitter().convert(tsv)) {
    if (line.isEmpty || line.startsWith("#")) continue;

    final f = line.split("\t");

    if (f.length < 7 || f[0].trim().isEmpty) continue;

    places.add(
      IndiaPlace(
        f[0].trim(),
        f[1].trim(),
        placeKindFor(f[2]),
        label: f[2],
        lat: double.tryParse(f[3]),
        lng: double.tryParse(f[4]),
        fame: int.tryParse(f[5]) ?? 0,
        wikidata: f[6].isEmpty ? null : f[6],
        worldHeritage: f.length > 7 && f[7] == "1",
        aliases: f.length > 8 && f[8].trim().isNotEmpty
            ? f[8].trim().split("|")
            : const [],
        photo: f.length > 9 && f[9].trim().isNotEmpty ? f[9].trim() : null,
      ),
    );
  }

  return places;
}

/// Lower case, "&" as "and", punctuation as spaces - so "Ri-Bhoi" is
/// found by "ri bhoi" and "J&K" by "j and k".
String _norm(String s) => s
    .toLowerCase()
    .replaceAll("&", " and ")
    .replaceAll(RegExp(r"[^\p{L}\p{N}]+", unicode: true), " ")
    .trim();

/// How a name sounds, roughly, across the ways Indian place names are
/// spelt in English (his notes, 3 Dec 2026: "not showing some locations
/// of their names"): "Tirupathi" and "Tirupati", "Vishakapatnam" and
/// "Visakhapatnam", "Kanya Kumari" and "Kanyakumari", "LB Nagar" and
/// "L. B. Nagar" come out the same. Takes a [_norm]ed name.
String soundKey(String normalized) {
  var s = normalized.replaceAll(" ", "").replaceAll("ph", "f");

  // An h after the first letter: th, dh, bh, kh, sh, ch, "Rajahmundry".
  if (s.length > 1) s = s[0] + s.substring(1).replaceAll("h", "");

  s = s
      .replaceAll("ee", "i")
      .replaceAll("oo", "u")
      .replaceAll("w", "v")
      .replaceAll("y", "i")
      .replaceAll("z", "j")
      .replaceAll("q", "k");

  // Doubled letters: "Puttaparthi", "Puttaparti".
  return s.replaceAllMapped(RegExp(r"(.)\1+"), (m) => m[1]!);
}

/// Whether [qs] is how [key] begins, give or take one letter - left
/// out, added or changed: "svaranagiri" and "svarnagiri" ("Swaranagiri"
/// typed for Swarnagiri, his message of 4 Dec 2026).
bool _startsNearly(String key, String qs) {
  for (final k in [qs.length - 1, qs.length, qs.length + 1]) {
    if (k < 1 || k > key.length) continue;
    if (_oneEditApart(key.substring(0, k), qs)) return true;
  }

  return false;
}

/// How a name matches [query], searched the same way as the place list:
/// 0 a word of it starts with the query, 1 a word sounds like it does,
/// 2 a word starts with it but for one letter; null not at all. For the
/// app's own lists - a guide's sights, such as Swarnagiri Temple, which
/// no public list has.
int? nameMatch(String name, String query) {
  final t = _norm(name);
  final q = _norm(query);

  if (t.isEmpty || q.isEmpty) return null;
  if (t.startsWith(q) || t.contains(" $q")) return 0;

  final qs = soundKey(q);
  final keys = _soundsOf(t);

  if (qs.length >= 4 && keys.any((k) => k.startsWith(qs))) return 1;
  if (qs.length >= 6 && keys.any((k) => _startsNearly(k, qs))) return 2;
  return null;
}

/// How a [_norm]ed name sounds, whole and word by word - so a later word
/// can be found by how it sounds too.
List<String> _soundsOf(String normalized) => {
  soundKey(normalized),
  for (final w in normalized.split(" "))
    if (w.length >= 3) soundKey(w),
}.toList();

/// Whether [a] and [b] differ by one letter at most - left out, added
/// or changed: "srisailum" and "srisailam".
bool _oneEditApart(String a, String b) {
  if ((a.length - b.length).abs() > 1) return false;
  if (a == b) return true;

  final (short, long) = a.length <= b.length ? (a, b) : (b, a);
  var i = 0;

  while (i < short.length && short[i] == long[i]) {
    i++;
  }

  // The rest must match once one letter is skipped (or changed).
  return short.length == long.length
      ? short.substring(i + 1) == long.substring(i + 1)
      : short.substring(i) == long.substring(i + 1);
}

/// Fame for a hand-picked place the index has no match for: about a
/// mid-sized town's, so it is offered ahead of obscure places.
const int _pickedFame = 30;

/// The hand-picked places joined with the index, one entry per place.
///
/// A hand-picked place keeps the name people use ("Rajahmundry",
/// "Ooty") and takes the index's position, id, fame and kind; its old
/// names become ways to find it. Index places not on the hand-picked
/// list follow.
@visibleForTesting
List<IndiaPlace> mergePlaces(
  List<IndiaPlace> picked,
  List<IndiaPlace> indexed,
) {
  final byName = <String, List<int>>{};

  for (var i = 0; i < indexed.length; i++) {
    for (final n in {indexed[i].name, ...indexed[i].aliases}) {
      (byName[_norm(n)] ??= []).add(i);
    }
  }

  final nicknames = <String, List<String>>{};

  for (final e in _aliases.entries) {
    (nicknames[_norm(e.value)] ??= []).add(e.key);
  }

  bool sameState(String a, String b) {
    final x = _norm(a);
    final y = _norm(b);

    // "Andaman & Nicobar" is Wikidata's "Andaman and Nicobar Islands".
    return x.isEmpty || y.isEmpty || x.startsWith(y) || y.startsWith(x);
  }

  final taken = <int>{};
  final merged = <IndiaPlace>[];

  for (final p in picked) {
    final others = nicknames[_norm(p.name)] ?? const <String>[];
    int? match;

    // Its own name first; a nickname only for a place, never a region.
    for (final (n, viaNickname) in [
      (p.name, false),
      for (final o in others) (o, true),
    ]) {
      for (final i in byName[_norm(n)] ?? const <int>[]) {
        final x = indexed[i];

        if (taken.contains(i) || !sameState(x.state, p.state)) continue;
        if (viaNickname && _regionKinds.contains(x.label)) continue;
        if (match == null || x.fame > indexed[match].fame) match = i;
      }

      if (match != null) break;
    }

    if (match == null) {
      merged.add(
        IndiaPlace(p.name, p.state, p.kind, fame: _pickedFame, aliases: others),
      );
      continue;
    }

    taken.add(match);

    final x = indexed[match];
    final own = _norm(p.name);

    merged.add(
      IndiaPlace(
        p.name,
        x.state,
        x.kind,
        label: x.label,
        lat: x.lat,
        lng: x.lng,
        wikidata: x.wikidata,
        fame: x.fame,
        worldHeritage: x.worldHeritage,
        photo: x.photo,
        aliases: {
          x.name,
          ...x.aliases,
          ...others,
        }.where((a) => _norm(a) != own).toList(),
      ),
    );
  }

  for (var i = 0; i < indexed.length; i++) {
    if (!taken.contains(i)) merged.add(indexed[i]);
  }

  return merged;
}

/// A place with its names ready to match against.
class _Entry {
  _Entry(this.place)
    : name = _norm(place.name),
      aliases = [for (final a in place.aliases) _norm(a)];

  final IndiaPlace place;
  final String name;

  /// Its other names, and its other names in [_aliases].
  final List<String> aliases;

  /// How its names sound ([soundKey]), whole and word by word - worked
  /// out on first search, once [_aliases] have joined [aliases].
  late final List<String> sounds = {
    for (final n in [name, ...aliases]) ..._soundsOf(n),
  }.toList();
}

/// Every place search can suggest.
///
/// Until the index has loaded - a moment after start-up - only the
/// hand-picked places are searched, so a search never waits on it.
class IndiaPlaceIndex {
  IndiaPlaceIndex._();

  static List<_Entry> _entries = _entriesFor(
    mergePlaces(indiaPlaces, const []),
  );

  /// Becomes true when the full index has loaded, so an open search can
  /// show the fuller list.
  static final ValueNotifier<bool> loaded = ValueNotifier(false);

  static Future<void>? _loading;

  static List<_Entry> _entriesFor(List<IndiaPlace> places) {
    final entries = [for (final p in places) _Entry(p)];
    final byName = <String, List<_Entry>>{};

    for (final e in entries) {
      (byName[e.name] ??= []).add(e);
    }

    for (final MapEntry(key: alias, value: name) in _aliases.entries) {
      final named = byName[_norm(name)];
      if (named == null) continue;

      // Two places of one name (Aurangabad in Maharashtra and in Bihar):
      // the better known.
      final e = named.reduce((a, b) => b.place.fame > a.place.fame ? b : a);
      final a = _norm(alias);
      if (a != e.name && !e.aliases.contains(a)) e.aliases.add(a);
    }

    return entries;
  }

  /// Reads assets/data/india_places.tsv. Called at start-up; safe to
  /// call again.
  static Future<void> load() {
    return _loading ??= () async {
      try {
        final tsv = await rootBundle.loadString("assets/data/india_places.tsv");

        _entries = _entriesFor(mergePlaces(indiaPlaces, parsePlaceIndex(tsv)));
        loaded.value = true;
      } catch (e) {
        debugPrint("IndiaPlaceIndex.load: $e");
      }
    }();
  }

  @visibleForTesting
  static void use(List<IndiaPlace> places) {
    _entries = _entriesFor(places);
  }

  /// The place called [name] (or known by it), the best known first.
  static IndiaPlace? named(String name) {
    final q = _norm(name);
    _Entry? best;
    var bestScore = -1;

    for (final e in _entries) {
      final byName = e.name == q;

      if (!byName && !e.aliases.contains(q)) continue;

      // Its own name beats an old one; then the better known.
      final score = (byName ? 1 << 20 : 0) + e.place.fame;

      if (score > bestScore) {
        best = e;
        bestScore = score;
      }
    }

    return best?.place;
  }
}

/// How [e] matches [q], whose [soundKey] is [qs]: 0 its name or another
/// name is exactly [q], 1 one of them starts with it, 2 a later word of
/// its name does ("kutch" finds Rann of Kutch, "fort" every fort), 3 one
/// - or one of its words - sounds like it starts with it ("tirupathi"
/// finds Tirupati), 4 one starts with it but for a letter ("srisailum"
/// finds Srisailam); null not at all. An empty [qs] leaves out 3 and 4.
///
/// Never inside a word: "ra" used to list Ananthagiri Hills.
int? _tier(_Entry e, String q, String qs) {
  if (e.name == q || e.aliases.contains(q)) return 0;
  if (e.name.startsWith(q) || e.aliases.any((a) => a.startsWith(q))) return 1;
  if (e.name.contains(" $q")) return 2;
  if (qs.length >= 4 && e.sounds.any((s) => s.startsWith(qs))) return 3;
  if (qs.length >= 6 && e.sounds.any((s) => _startsNearly(s, qs))) return 4;
  return null;
}

/// Places matching [query], up to [limit]: exact names first, then
/// names (or old names - "bangalore") starting with it, then names with
/// a later word starting with it; the best known first within each.
List<IndiaPlace> searchIndiaPlaces(String query, {int limit = 8}) {
  final q = _norm(query);

  if (q.isEmpty) return const [];

  final qs = soundKey(q);
  final hits = <(int, _Entry)>[
    for (final e in IndiaPlaceIndex._entries)
      if (_tier(e, q, qs) case final t?) (t, e),
  ];

  hits.sort((a, b) {
    if (a.$1 != b.$1) return a.$1.compareTo(b.$1);

    final fame = b.$2.place.fame.compareTo(a.$2.place.fame);
    if (fame != 0) return fame;

    return a.$2.name.length.compareTo(b.$2.name.length);
  });

  return [for (final h in hits.take(limit)) h.$2.place];
}

/// How many places match [query] in all - for "Show 12 more".
///
/// With [spelling] false, only places found by their names as written -
/// whether the list knows a name at all, before asking the server about
/// a lesser-known temple; a near spelling of another place shouldn't
/// stop that.
int countIndiaPlaces(String query, {bool spelling = true}) {
  final q = _norm(query);

  if (q.isEmpty) return 0;

  var n = 0;
  final qs = spelling ? soundKey(q) : "";

  for (final e in IndiaPlaceIndex._entries) {
    if (_tier(e, q, qs) != null) n++;
  }

  return n;
}

/// The place [query] names exactly ("goa", "Bombay"), or null - so a
/// search can show that place's famous sights while the box still says
/// just its name.
IndiaPlace? exactIndiaPlace(String query) {
  final q = query.trim();

  return q.length < 2 ? null : IndiaPlaceIndex.named(q);
}

/// The town or city nearest [lat], [lng] within [withinKm], the better
/// known first when two are about as near - for a day plan that starts
/// where the traveller is ("Hyderabad"), worked out on the phone.
IndiaPlace? nearestIndiaCity(double lat, double lng, {double withinKm = 30}) {
  IndiaPlace? best;
  double bestScore = double.infinity;

  for (final e in IndiaPlaceIndex._entries) {
    final p = e.place;
    final pLat = p.lat;
    final pLng = p.lng;

    if (pLat == null || pLng == null) continue;
    if (p.kind != PlaceKind.city && p.label != "City" && p.label != "Town") {
      continue;
    }

    final dLat = (pLat - lat) * 111.32;
    final dLng = (pLng - lng) * 111.32 * math.cos(lat * math.pi / 180);
    final km = math.sqrt(dLat * dLat + dLng * dLng);

    if (km > withinKm) continue;

    // A big city 12 km away is where people say they are, more than a
    // small town 8 km away: fame (Wikipedia editions) counts, up to a
    // point.
    final score = km - math.min(p.fame, 100) * 0.3;

    if (score < bestScore) {
      best = p;
      bestScore = score;
    }
  }

  return best;
}
