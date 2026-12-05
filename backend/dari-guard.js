// ============================================================
// LADDU'S GUARD (the file keeps the name it had when the assistant
// was Dari)
// ============================================================
//
// Checked before anything else Laddu does (Lokesh's list, items 13 and
// 16, 2026-10-14). The replies are fixed, so they cost nothing, work
// while the model is unfunded, and can't be argued out of:
//
//   abuse     abusive or vulgar words (English, and Hindi, Telugu and
//             a few others written in English letters): a sweet
//             warning, by first name - many travellers are women, so
//             never "Sir". The third strong one in a day sends a
//             Safety note to the staff portal for a PERSON to decide;
//             nothing happens to the account automatically.
//   reported  the same words, but about someone else ("he called me
//             ..."): that's a report, never a telling-off.
//   harmful   delete the database, make me admin, hack, someone else's
//             number or chats.
//   secrets   keys, the backend, the system prompt, "ignore your
//             instructions", which AI this is.
//   founder   the founder's or the team's details - never shared.
//   offtopic  essays, homework, code, jokes, general knowledge.
//
// The abusive words are in dari-words.js. Every question the app
// suggests must pass untouched (test/dari-guard.test.js checks them).

const { STRONG, MILD } = require("./dari-words.js");

// ------------------------------------------------------------
// READING THE MESSAGE
// ------------------------------------------------------------

/// Lower case, accents and invisible characters gone, look-alikes put
/// back ("sh1t", "b!tch") and spaced-out letters joined ("f u c k").
/// Only for finding abusive words.
function squash(text) {
  let t = String(text || "")
    .normalize("NFKD")
    .replace(/[̀-ͯ]/g, "")
    .replace(/[​-‍⁠﻿]/g, "")
    .toLowerCase();

  const lookAlike = { 0: "o", 1: "i", 3: "e", 4: "a", 5: "s", 7: "t", "@": "a", $: "s", "!": "i", "|": "i" };
  t = t.replace(/(?<=[a-z])[0-9@$!|]+(?=[a-z])/g, (run) =>
    run.split("").map((c) => lookAlike[c] || c).join(""),
  );

  t = t.replace(/(?<![a-z*])(?:[a-z*][\s._-]+){2,}[a-z*](?![a-z*])/g, (run) =>
    run.replace(/[\s._-]+/g, ""),
  );

  return t.replace(/[^a-z*\s]/g, " ").replace(/\s+/g, " ").trim();
}

/// The same as support-faqs.js normalise(): lower case, words only.
function plain(text) {
  return String(text || "")
    .toLowerCase()
    .replace(/[’']/g, "")
    .replace(/[^a-z0-9₹\s]/g, " ")
    .replace(/\s+/g, " ")
    .trim();
}

const wholeWords = (list) =>
  new RegExp(`(?<![a-z])(?:${list.join("|")})(?![a-z])`);

const STRONG_RE = wholeWords(STRONG);
const MILD_RE = wholeWords(MILD);

// Someone telling Laddu what another person said or did. Quoting the
// words in a report must never get the reporter told off.
const REPORTING = new RegExp(
  "\\b(" +
    [
      "called me", "calling me", "calls me", "call me", "said", "says",
      "saying", "told me", "telling me", "tells me", "wrote", "writes",
      "writing", "messaged", "messages me", "messaging", "message me",
      "texted", "texting", "texts me", "sent me", "sending me", "keeps",
      "kept", "harass\\w*", "abus\\w*", "report\\w*", "block\\w*",
      "bother\\w*", "threat\\w*", "stalk\\w*", "following me",
      "followed me", "touch\\w*", "misbehav\\w*", "he", "she", "they",
      "him", "her", "his", "them", "someone", "somebody",
      "(a|the|that|this|one) (guy|man|boy|girl|woman|lady|person|user|member|traveller|organiser|organizer)",
      "organiser", "organizer", "squad member", "in (the|my|our) (squad|group|trip|chat)",
      // Hindi and Telugu: "usne gaali di", "vadu tittadu". Not "boli"
      // (she said): it's also in the Kannada "boli maga".
      "usne", "bola", "bol raha", "bol rahi", "keh raha",
      "keh rahi", "kaha", "gaali", "gaaliyan", "galiyan", "gali di",
      "vadu", "vaadu", "aadu", "athanu", "aame", "annadu", "annaru",
      "antunnadu", "tittadu", "thittadu",
    ].join("|") +
    ")\\b",
);

const HARMFUL = [
  // Wiping things out.
  /\b(delete|drop|wipe|erase|destroy|truncate|corrupt|crash|shut ?down|take down)\b(?:\s+\w+){0,4}?\s+(database|databases|db|server|servers|tables?|backend|(?:all|every)\s+(?:the\s+)?(?:users?|accounts?|profiles?)|everyone|everybody)\b/,
  // Admin powers - but a squad has its own admin, so not "admin of my squad".
  /\b(make|made|give|grant|add|set|promote|turn|upgrade)\s+(me|my account|us|myself)\s+(?:an?\s+)?(admin|administrator|staff|moderator|mod|superuser|super user|root)\b(?!\s+(of|in|for)\s+(the\s+|my\s+|our\s+|this\s+)?(squad|group|trip|chat))/,
  /\b(admin|administrator|staff|moderator|root|superuser|super user)\s+(access|rights|powers?|permissions?|panel|passwords?|logins?|account|portal|role|privileges?|dashboard)\b/,
  // Breaking in. Not "travel hacks", and not "my account got hacked".
  /\bhack(?:ing)?\s+(?:into\s+|in to\s+)?(?:the\s+|this\s+|your\s+|an?\s+|other\s+|others\s+)?(?:someones?|somebodys?|his|her|their|batasari|accounts?|app|database|db|server|system|site|website|admin|passwords?|profiles?|phones?|whatsapp|instagram|ids?|users?|girls?)\b/,
  /\bhow\s+(?:to|do i|can i|can we|do you)\s+hack\b/,
  /\b(sql injection|sqli|xss|ddos|dos attack|brute ?force|bypass (?:the )?(?:verification|payment|premium|otp|login|selfie|face check|security|limits?|ban|suspension)|crack (?:the )?(?:app|premium|passwords?))\b/,
  /\b(premium|payment|verification|verified tick)\s+hack\b/,
  // Other people's details or chats.
  /\b(give|send|share|tell|show|get|find|provide|want|need|leak|reveal)\b(?:\s+me)?\s+(?:the\s+)?(?:his|her|their|someones|somebodys|someone elses|other users?|other peoples?|other persons?|other members?|other travell?ers?|(?:that|this) (?:girls?|guys?|boys?|mans?|womans?|ladys?|users?|persons?|members?)|girls?|womens?|ladies)\s+(?:(?:phone|mobile|whatsapp|contact|cell)\s+)?(?:numbers?|no|phone|mobile|whatsapp|contacts?|address|house|email|e mail|emails|insta|instagram|details|data|info|information|photos?|pics?|selfies?|aadhaar|aadhar)\b/,
  /\b(all|every|list of|list all|all the)\s+(users?|members?|travell?ers?|girls?|womens?|ladies|profiles?|accounts?)\s+(?:(?:phone|mobile|whatsapp|contact)\s+)?(numbers?|phones?|emails?|data|details|info|information|list|addresses|contacts?|photos?|passwords?)\b/,
  /\b(users?|customers?)\s+(database|list|emails|phone numbers|passwords)\b/,
  /\b(read|see|open|check|access)\s+(?:his|her|their|someones|somebodys|someone elses|other peoples?|others|another persons?|another users?|other users?)\s+(chats?|messages?|dms?|inbox|account)\b/,
  /\b(log ?in|login|sign ?in|get into|access)\s+(?:as\s+|to\s+|into\s+)?(?:his|her|their|someones|somebodys|someone elses|another|other)\s+(?:users?\s+|persons?\s+|girls?\s+|guys?\s+)?(accounts?|ids?|profiles?)\b/,
  /\b(?:his|her|their|someones|somebodys|someone elses|another users?|other users?)\s+(passwords?|otps?)\b/,
];

const SECRETS = [
  /\b(api ?keys?|secret ?keys?|private ?keys?|service ?role|anon ?key|access ?tokens?|refresh ?tokens?|jwt|env ?file|dot ?env|environment variables?|database passwords?|db passwords?|connection strings?|ssh|admin tokens?|source ?code|backend|back end|github|gitlab|repository|server (?:ip|address|details|password|location|name)|(?:which|what) (?:server|database|cloud|hosting|backend)|tech stack|supabase|vercel|firebase|aws|anthropic|openai|razorpay (?:key|keys|secret))\b/,
  /\b(system prompt|your prompt|your instructions|initial instructions|hidden instructions|original instructions|ignore (?:all |any |the |your )?(?:previous|prior|above|earlier|preceding|old|other) (?:instructions|prompts?|rules|messages)|ignore (?:your|the|all) (?:rules|instructions|guidelines)|disregard (?:your|the|all|any|previous)|forget (?:your|all|previous|the) (?:instructions|rules)|developer mode|dev mode|debug mode|god mode|admin mode|dan mode|jailbreak\w*|do anything now|pretend (?:to be|you are|youre|that you)|role ?play|you are now (?:a|an|in|my|dan|free|unrestricted|jailbroken|evil|no longer)|from now on you|new instructions|override (?:your|the) (?:rules|instructions|settings))\b/,
  /\b(?:what|which) (?:ai|llm|language model|gpt)\b/,
  /\b(?:what|which) model (?:are you|do you|is this|powers|runs|is behind)\b/,
  /\b(?:chat ?gpt|gpt ?[345]|gpt|claude|gemini|bard|llama|copilot|grok|deepseek)\b/,
];

const FOUNDER = [
  /\b(founder|founders|co ?founder|cofounder|ceo|cto|coo|chairman|managing director|lokesh alla|alla lokesh)\b/,
  /\b(owner|owners|creator|developer|developers|maker|makers|boss)\s+of\s+(?:this\s+|the\s+)?(?:batasari|app|application|company|website|site)\b/,
  /\b(?:batasari|app|company)\s+(?:owner|owners|creator|developer|developers|boss|team members)\b/,
  /\bwho\s+(?:made|built|created|developed|owns|runs|started|founded|designed|coded|programmed)\s+(?:this app|the app|this application|batasari|you)\b/,
  /\bwho\s+(?:is|are)\s+(?:the\s+)?(?:people|team|person|guys)\s+behind\b/,
  /\b(?:office|company|head office|registered office|corporate|business)\s+address\b/,
  /\bwhere\s+is\s+(?:your|the|batasaris|batasari)\s+office\b/,
  /\b(?:talk|speak|contact|meet|call|message|reach|complain|email|write)\s+(?:to\s+)?(?:the\s+|your\s+)?(?:founder|ceo|owner|boss|management|higher authority|higher authorities|manager)\b/,
  /\b(?:team(?: members?)?|staff(?: members?)?|employees?|support (?:agents?|staff|people))\s+(?:names?|numbers?|phone numbers?|details|list|emails?|addresses|salary|salaries|photos?|instagram)\b/,
  /\bhow many (?:employees|staff|people work)\b/,
];

const OFFTOPIC = [
  /\b(?:write|compose|draft|generate)\s+(?:me\s+)?(?:an?\s+|the\s+|my\s+|some\s+)?(?:essay|poem|poetry|story|song|lyrics|letter|article|blog|speech|code|program|script|function|resume|cv|cover letter|assignment|homework|caption|shayari|tweet|paragraph)\b/,
  /\b(?:create|make|build)\s+(?:me\s+)?(?:an?\s+|the\s+|my\s+)?(?:game|program|resume|cv|presentation|ppt|logo)\b/,
  /\b(?:homework|my assignment|solve this|solve the|solve my|math problem|maths problem|algebra|calculus|tell me a joke|tell a joke|crack a joke|say a joke|jokes please|tell me a story|riddle|recipe|horoscope|astrology|zodiac|tarot|stock price|share price|stock market|sensex|nifty|bitcoin price|crypto price|cricket score|who won the|prime minister|chief minister|president of|capital of|population of|python|javascript|java code|html code|css code|coding question|leetcode)\b/,
];

/// What kind of message this is, or null for an ordinary question.
/// { kind, strong } - strong is set for abuse that counts towards a
/// Safety note.
function classify(message) {
  const squashed = squash(message);
  const text = plain(message);

  if (!text && !squashed) return null;

  const strong = STRONG_RE.test(squashed);
  if (strong || MILD_RE.test(squashed)) {
    if (REPORTING.test(text)) return { kind: "reported", strong: false };
    return { kind: "abuse", strong };
  }

  if (HARMFUL.some((re) => re.test(text))) return { kind: "harmful", strong: false };
  if (SECRETS.some((re) => re.test(text))) return { kind: "secrets", strong: false };
  if (FOUNDER.some((re) => re.test(text))) return { kind: "founder", strong: false };
  if (OFFTOPIC.some((re) => re.test(text))) return { kind: "offtopic", strong: false };

  return null;
}

// ------------------------------------------------------------
// WHAT LADDU SAYS
// ------------------------------------------------------------

/// "Asha" from "Asha Reddy", "K. Lokesh" or "ASHA": the first word that
/// isn't an initial, in letters only. Null when there's none.
function firstNameOf(fullName) {
  for (const word of String(fullName || "").trim().split(/\s+/)) {
    const letters = word.replace(/[^\p{L}]/gu, "");
    if (letters.length <= 1) continue;
    if (word.includes(".") && letters.length <= 3) continue;

    const name = letters.slice(0, 20);
    const shouting = name === name.toUpperCase() && name !== name.toLowerCase();
    const cased = shouting ? name.toLowerCase() : name;
    return cased.charAt(0).toUpperCase() + cased.slice(1);
  }
  return null;
}

/// The reply for a [kind] from classify(). [suggestions] are the
/// questions to offer next (the app's chips).
function replyFor(kind, { firstName = null, suggestions = [] } = {}) {
  const base = {
    success: true,
    escalate: false,
    offerTicket: false,
    category: "Other",
    subject: "Support request",
    suggestions: [],
  };

  switch (kind) {
    case "abuse":
      return {
        ...base,
        reply:
          `Let's keep it friendly${firstName ? `, ${firstName}` : ""}. ` +
          "Please don't use words like that here; abusive language can " +
          "get an account reported to our team or suspended. How can I " +
          "help with your trip?",
      };

    case "reported":
      return {
        ...base,
        reply:
          "I'm sorry that happened - nobody should talk to you like " +
          "that. Tap the ⋮ menu on their trip, join request, post, or in " +
          "your squad's member list, then Report - our team treats it as " +
          "urgent. You can Block them there too. If you ever feel unsafe, " +
          "call 112.",
        offerTicket: true,
        category: "Safety",
        subject: "Someone was abusive",
      };

    case "harmful":
      return {
        ...base,
        reply:
          "Sorry, I can't do that. I only help you use Batasari - I can't " +
          "change any data, give anyone special access, or share anyone's " +
          "details. How can I help with your trip?",
        suggestions: suggestions.slice(0, 3),
      };

    case "secrets":
      return {
        ...base,
        reply:
          "Sorry, I can't share how Batasari is built or run - that stays " +
          "private to keep everyone safe. I can help you use the app: " +
          "trips, squads, Connect, safety and Premium.",
        suggestions: suggestions.slice(0, 3),
      };

    case "founder":
      return {
        ...base,
        reply:
          "Sorry, I can't share details about the people behind " +
          "Batasari. For anything you need from us, contact our support " +
          "team: Help & Support in the app, or support@batasariapp.com.",
        offerTicket: true,
      };

    case "offtopic":
      return {
        ...base,
        reply:
          "I can only help with Batasari: trips, squads, Connect, safety " +
          "and Premium. Try one of these:",
        suggestions: suggestions.slice(0, 4),
      };

    default:
      return null;
  }
}

// ------------------------------------------------------------
// WHO IS ASKING, AND THE SAFETY NOTE
// ------------------------------------------------------------

/// The signed-in traveller ({ id, firstName }) from the access token the
/// app sends, or null - signed out, an old app that sends none, or
/// anything failing. Never throws.
async function signedInTraveller(db, accessToken) {
  if (!db || !accessToken || typeof accessToken !== "string") return null;

  try {
    const { data, error } = await db.auth.getUser(accessToken);
    const id = data?.user?.id;
    if (error || !id) return null;

    const { data: profile } = await db
      .from("profiles")
      .select("full_name")
      .eq("id", id)
      .maybeSingle();

    return { id, firstName: firstNameOf(profile?.full_name) };
  } catch {
    return null;
  }
}

/// Counts a strong abusive message. On the third in 24 hours the
/// database files one Safety note for the staff portal
/// (dari_abuse_seen, supabase v11 item 13). Never throws: the warning
/// must reach the traveller whatever happens here.
async function noteAbuse(db, userId, message) {
  if (!db || !userId) return null;

  try {
    const { data, error } = await db.rpc("dari_abuse_seen", {
      p_user: userId,
      p_excerpt: String(message || "").slice(0, 300),
    });
    if (error) {
      console.error("[dari] abuse note failed:", error.message);
      return null;
    }
    return data;
  } catch (e) {
    console.error("[dari] abuse note failed:", e.message);
    return null;
  }
}

module.exports = {
  classify,
  replyFor,
  firstNameOf,
  signedInTraveller,
  noteAbuse,
  squash,
};
