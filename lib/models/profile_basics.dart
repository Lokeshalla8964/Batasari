/// Gender and languages as the profile stores them, and how they read.
///
/// Gender is chosen once, at sign-up - "woman", "man" or "unspecified" -
/// and is locked after that: only staff can correct it (see the
/// profiles_guard_gender trigger, supabase v11). It is shown on profile
/// cards as "Female", "Male" or "Prefer not to say".
///
/// Languages are one comma-separated text, the same field Edit Profile
/// has always written ("Telugu, Hindi, English"), so both screens read
/// and write the same thing.
class Gender {
  Gender._();

  static const String woman = "woman";
  static const String man = "man";
  static const String unspecified = "unspecified";

  /// In the order sign-up offers them.
  static const List<String> values = [woman, man, unspecified];

  static bool isValid(Object? value) =>
      value is String && values.contains(value);

  /// "Female", "Male" or "Prefer not to say"; null when not chosen.
  static String? label(Object? value) => switch (value) {
    Gender.woman => "Female",
    Gender.man => "Male",
    Gender.unspecified => "Prefer not to say",
    _ => null,
  };

  /// The gender a profile row carries: the one chosen at sign-up, or
  /// for an account verified before sign-up asked, the one staff
  /// confirmed with the tick - "Prefer not to say" when they confirmed
  /// no gender, the group Connect already puts them in. Null when
  /// neither is there.
  static String? of(Map<String, dynamic>? row) {
    final chosen = row?["gender"];
    if (isValid(chosen)) return chosen as String;

    final confirmed = row?["verified_gender"];
    if (confirmed == woman || confirmed == man) return confirmed as String;

    if (row?["is_verified"] == true) return unspecified;

    return null;
  }
}

class Languages {
  Languages._();

  /// Offered as chips at sign-up. Anyone who speaks another one can add
  /// it in Edit Profile, and it is kept.
  static const List<String> offered = [
    "English",
    "Telugu",
    "Hindi",
    "Tamil",
    "Kannada",
    "Malayalam",
    "Marathi",
    "Bengali",
    "Gujarati",
    "Odia",
    "Punjabi",
    "Urdu",
  ];

  /// "telugu,  Hindi ,, english" -> ["Telugu", "Hindi", "English"]:
  /// trimmed, without blanks or repeats (ignoring case), and spelled the
  /// way [offered] spells it where one matches.
  static List<String> parse(String? text) {
    final out = <String>[];
    final seen = <String>{};

    for (final part in (text ?? "").split(",")) {
      final name = part.trim();
      if (name.isEmpty) continue;

      final key = name.toLowerCase();
      if (!seen.add(key)) continue;

      out.add(
        offered.firstWhere((o) => o.toLowerCase() == key, orElse: () => name),
      );
    }

    return out;
  }

  /// The stored text for [languages], tidied the same way.
  static String join(Iterable<String> languages) =>
      parse(languages.join(",")).join(", ");
}
