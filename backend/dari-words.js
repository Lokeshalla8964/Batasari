// ============================================================
// THE WORDS LADDU WON'T ANSWER
// ============================================================
//
// Used by dari-guard.js (Lokesh's list, items 13 and 16, 2026-10-14).
// Edit the lists here; test/dari-guard.test.js has the cases that must
// and must not match, so run `node --test` after a change.
//
// Each abusive word is matched as a whole word, in any case, with
// letters stretched ("fuuuck"), masked with * ("f*ck"), spaced out
// ("f u c k") or swapped for look-alikes ("sh1t", "b!tch").
//
// Words that are innocent in another Indian language are deliberately
// LEFT OUT, because telling off someone who did nothing wrong is worse
// than missing a swear word:
//   randi   Telugu "please come"     (only Hindi phrases: "randi ki"...)
//   chod    Hindi "leave" (chhod)    (only "madarchod", "behenchod"...)
//   choot   Hindi "discount" (chhoot)
//   dengu   a common spelling of dengue (only the Telugu verb forms)
//   kutti   Malayalam "little one";  kamini, a name;  ganda, Kannada
//           "husband";  sunni, a faith;  poori, a food;  otha, Tamil
//           "single";  saala, mild everyday Hindi.
// Mild insults (idiot, stupid, useless, pagal, vedhava) aren't here
// either: Lokesh asked about abusive and vulgar words, and a frustrated
// traveller shouldn't be told off for "this stupid app".

/// A word as a pattern: each letter may repeat, a vowel may be masked
/// with *, and a space may be left out ("boli maga", "bolimaga").
function stretch(word) {
  return word
    .split("")
    .map((c) => {
      if (c === " ") return "\\s*";
      if ("aeiou".includes(c)) return `[${c}*]+`;
      return `${c}+`;
    })
    .join("");
}

/// A whole word: [stem] stretched, then [suffix] (a regex, or "").
function w(stem, suffix = "") {
  return `${stretch(stem)}${suffix}`;
}

// ------------------------------------------------------------
// STRONG: a warning, and they count towards a Safety note
// ------------------------------------------------------------

const STRONG = [
  // English.
  w("fuck", "(?:s|ed|er|ers|ing|in|ings|off|face|faces|head|heads|wit|tard|boy)?"),
  "f+[u*]+[c*]*k+(?:s|ed|er|ers|ing|in)?", // f**k, fu*k
  w("fuk", "(?:s|ed|er|ers|ing|in)?"),
  w("fck", "(?:s|ed|er|ers|ing|in)?"),
  w("fking"),
  w("fcking"),
  w("phuck", "(?:s|ed|er|ing|in)?"),
  w("fvck", "(?:s|ed|er|ing|in)?"),
  w("motherfuck", "(?:er|ers|ing|in|a|as)?"),
  w("mofo"),
  w("cunt", "s?"),
  w("bitch", "(?:es|y|ing)?"),
  w("biatch"),
  w("bastard", "s?"),
  w("asshole", "s?"),
  w("arsehole", "s?"),
  w("dickhead", "s?"),
  w("shithead", "s?"),
  w("cocksucker", "s?"),
  w("slut", "(?:s|ty)?"),
  w("whore", "s?"),
  w("pussy"),
  w("wanker", "s?"),
  w("twat", "s?"),
  w("douchebag", "s?"),
  w("nigger", "s?"),
  w("nigga", "(?:s|z)?"),
  w("faggot", "s?"),
  w("retard", "(?:s|ed)?"),
  w("tranny"),
  w("nudes"),
  w("send nudes"),
  w("blowjob", "s?"),
  w("blow job", "s?"),
  w("handjob", "s?"),
  w("porn", "(?:o|hub)?"),
  w("horny"),
  w("boobs"),
  w("suck my"),
  w("dick pic", "s?"),
  w("my dick"),
  w("your dick"),
  w("sex with me"),

  // Hindi, in English letters.
  "m+[a*]+d+[ae*]+r+\\s*c+h+[o*]+d+(?:a|e|i)?", // madarchod, maderchod
  "b+(?:[ae*]+)?h?[ae*]+n+\\s*c+h+[o*]+d+(?:a|e|i)?", // behenchod, bhenchod, benchod
  w("betichod"),
  "b+[ae*]*h+[ae*]+n+\\s*k+[ei*]+\\s*l+[aou*]+[dn]+[ae*]*", // bhen ke lode / laude / lund
  "b+h?[o*]+s+[au*]*d+[ie*]+(?:k+[ae*]+|w+[ae*]+l+[ae*]+)?", // bhosdi(ke), bhosadike, bosudi
  "b+h[o*]+s+d+[a*]+", // bhosda
  "c+h+[uo*]+t+(?:i|y)+[ae*]+(?:p+[a*]+)?", // chutiya, chutiye, chootiya, chutiyapa
  w("lund", "s?"),
  w("lauda"),
  w("lawda"),
  w("lavda"),
  w("laude"),
  w("lavde"),
  w("lawde"),
  w("lodu"),
  w("gaand", "(?:u|oo|fat|mara|marao)?"),
  w("gand", "(?:u|oo)?"),
  "r+[a*]+n+d+[i*]+\\s+(?:k+[aei]+|h+[ae]+i+n?)(?![a-z])", // randi ka / ki / ke / hai (never bare: Telugu "randi")
  w("randibaaz"),
  w("randikhana"),
  w("randwa"),
  w("raand"),
  w("harami"),
  w("haramkhor"),
  w("haramzad", "(?:a|e|i)?"),
  w("haramzaade"),
  w("kamin", "(?:a|e|ey)"),
  w("kameen", "(?:a|e|ey)"),
  w("kutiya"),
  w("kutte ki aulad"),
  w("kutte ke bache"),
  w("kutte ke bacche"),
  w("kutte ka bacha"),
  "b+h+[a*]+d+[wv]+[ae*]+", // bhadwa, bhadwe, bhadva
  w("chinal"),
  w("chhinal"),
  w("jhaant", "u?"),
  w("jhant", "u?"),
  w("jhaat", "u?"),
  w("jhatu"),
  w("bsdk"),
  w("bkl"),
  w("mkc"),
  w("tmkc"),
  w("bkc"),
  // Not "teri maa ki" alone ("teri maa ki tabiyat" asks after a mother)
  // or "maa chod" ("maa chhod ke gayi").
  w("maa ki chut"),
  w("teri maa ki chut"),
  w("maa ka bhosda"),
  w("suar ki aulad"),
  w("suar ke bacche"),
  w("chudai"),
  w("chudwa", "(?:na|ne|ti|ta|o)?"),

  // Telugu, in English letters.
  "l+[a*]+n+j+[a-z*]*", // lanja, lanjakodaka, lanjodaka, lanjamunda
  "d+[e*]+n+g+(?:[e*]+y+|[a*]+r+[a*]+|[u*]+t+h?[a*]+|[i*]+n+[a*]+|[u*]+d+[u*]+|[i*]+c+h+[u*]+k+[o*]+|[a*]+m+[a*]+k+[u*]+|[a*]+l+[i*]+|[e*]+s+t+h?[a*]+[a-z]*)", // dengey, dengara, dengutha... never bare "dengu"
  // "nee amma dengu", "ammanu dengu" - but not "maa amma dengu tho"
  // (my mother has dengue).
  "(?:nee|ni|ne|mee|mi)\\s*(?:(?:amma|akka|chelli|ayya|abba)\\s*(?:ni|nu|na)?)?\\s*d+[e*]+n+g+[u*]+",
  "(?:amma|akka|chelli)\\s*(?:ni|nu|na)\\s*d+[e*]+n+g+[u*]+",
  w("puku"),
  w("pukku"),
  w("erri puku"),
  w("modda", "(?:gudu|lu|kudu)?"),
  w("sulli"),
  w("kojja"),
  w("gudda moosuko"),
  w("gudda musko"),
  w("gudda balupu"),
  w("nee gudda"),
  w("ni gudda"),
  w("nee bokka"),
  w("ni bokka"),

  // Tamil, Kannada and Malayalam - only the unmistakable ones.
  "t+h+[e*]+v+[iu*]*d+[iy*]+[a*]+", // thevidiya, thevdiya, thevudiya
  w("pundai"),
  w("pundamavan", "e?"),
  w("ommala"),
  w("oombu"),
  w("koothi"),
  w("thayoli"),
  w("myre"),
  w("bolimaga"),
  w("boli maga"),
  w("sule maga"),
  w("soole maga"),
  w("sulemaga"),
  w("nin amman"),
  w("ninnamman"),
];

// ------------------------------------------------------------
// MILD: the same warning, but they never count
// ------------------------------------------------------------
//
// Vulgar, but often just frustration ("this shitty app").

const MILD = [
  w("shit", "(?:s|ty|tiest)?"),
  w("bullshit"),
  w("piss off"),
  w("screw you"),
  w("f off"),
  w("stfu"),
  w("bakchod", "i?"),
];

module.exports = { STRONG, MILD, stretch };
