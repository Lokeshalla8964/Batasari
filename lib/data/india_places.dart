/// Places across India for search suggestions - cities, hill stations,
/// beaches, pilgrimage and heritage sites, parks and treks.
///
/// Built in rather than fetched: suggestions appear as you type, work
/// offline, and need no geocoding service (the free ones forbid
/// type-ahead use). Only names and states - nothing here claims a
/// guide exists; the 12 places with full guides are in
/// destination_data.dart.
enum PlaceKind { city, hills, beach, pilgrimage, heritage, nature, adventure }

class IndiaPlace {
  final String name;
  final String state;
  final PlaceKind kind;

  const IndiaPlace(this.name, this.state, this.kind);

  String get kindLabel => switch (kind) {
    PlaceKind.city => "City",
    PlaceKind.hills => "Hill station",
    PlaceKind.beach => "Beach",
    PlaceKind.pilgrimage => "Pilgrimage",
    PlaceKind.heritage => "Heritage",
    PlaceKind.nature => "Nature",
    PlaceKind.adventure => "Adventure",
  };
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
/// forms and spellings.
const Map<String, String> _aliases = {
  "bangalore": "Bengaluru",
  "mysore": "Mysuru",
  "mangalore": "Mangaluru",
  "hubli": "Hubballi",
  "belgaum": "Belagavi",
  "gulbarga": "Kalaburagi",
  "vizag": "Visakhapatnam",
  "vishakapatnam": "Visakhapatnam",
  "rajamahendravaram": "Rajahmundry",
  "yadadri": "Yadagirigutta",
  "trivandrum": "Thiruvananthapuram",
  "calicut": "Kozhikode",
  "cochin": "Kochi",
  "alappuzha": "Alleppey",
  "pondicherry": "Puducherry",
  "pondy": "Puducherry",
  "kodagu": "Coorg",
  "chikkamagaluru": "Chikmagalur",
  "udhagamandalam": "Ooty",
  "trichy": "Tiruchirappalli",
  "madras": "Chennai",
  "bombay": "Mumbai",
  "calcutta": "Kolkata",
  "gurgaon": "Gurugram",
  "allahabad": "Prayagraj",
  "benares": "Varanasi",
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

/// Up to [limit] places matching [query]: names starting with it first,
/// then names with a word starting with it, then anywhere in the name
/// or state.
List<IndiaPlace> searchIndiaPlaces(String query, {int limit = 8}) {
  final q = query.trim().toLowerCase();

  if (q.isEmpty) return const [];

  int score(IndiaPlace p) {
    final name = p.name.toLowerCase();

    if (name == q) return 0;
    if (name.startsWith(q)) return 1;
    if (name.split(RegExp(r"[\s-]")).any((w) => w.startsWith(q))) return 2;
    // Inside a word only once there's enough to go on - "go" should
    // not suggest Ongole.
    if (q.length >= 3 && name.contains(q)) return 3;
    if (p.state.toLowerCase().startsWith(q)) return 4;
    return 99;
  }

  // A typed old or other name counts as a strong match for its place.
  final aliased = {
    for (final e in _aliases.entries)
      if (e.key.startsWith(q)) e.value,
  };

  int ranked(IndiaPlace p) =>
      aliased.contains(p.name) ? (score(p) < 1 ? score(p) : 1) : score(p);

  final hits =
      [
        for (final p in indiaPlaces)
          if (ranked(p) < 99) p,
      ]..sort((a, b) {
        final d = ranked(a).compareTo(ranked(b));
        return d != 0 ? d : a.name.length.compareTo(b.name.length);
      });

  return hits.take(limit).toList();
}
