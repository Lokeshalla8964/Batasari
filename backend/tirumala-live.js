// ============================================================
// TIRUMALA LIVE - GET /api/tirumala/live
// ============================================================
//
// Lokesh, 9 Nov 2026: show live Tirumala updates in the app, filled in
// by the backend itself - there is no staff to type them in every day -
// and refreshed every 30-60 seconds, from TTD's own website.
//
// Two public TTD sources, and nothing else:
//
//   1. www.tirumala.org - the home page's "Slotted Sarva Darshan" box:
//      the SSD slot running now, the day it is for, and the tickets
//      left. TTD changes it through the day.
//   2. news.tirumala.org - TTD News. Every morning (about 8 am) it posts
//      "Total pilgrims who had darshan on DD.MM.YYYY": yesterday's
//      pilgrims, tonsures and hundi, and today's queue - the waiting
//      compartments and the hours for free darshan without an SSD
//      token. Read through WordPress's public JSON API, which hands over
//      the same post the page shows.
//
// The app asks every 45 seconds. TTD is asked far less: the SSD box at
// most every 2 minutes and the bulletin every 15, from each running
// copy, and Vercel's edge gives everyone the same answer for 30
// seconds. Both are public pages; neither robots.txt shuts them off.
//
// 3. TTD News's newest posts, for "TTD news" (Lokesh, 14 Dec 2026: "any
//    new info given by TTD has to be scrolled there - tickets cancelled
//    or given, a seva opened or closed"). TTD posts 10-20 items a day,
//    mostly the day's processions and visits; only the notices that
//    change a pilgrim's plans are kept (pickNews): tickets, tokens and
//    quotas, sevas and darshan stopped, cancelled or moved, closures,
//    and the month's festival list. Each keeps TTD's own headline and
//    its link - nothing is reworded, so nothing can be said wrong. Read
//    every 15 minutes, like the bulletin. A notice shows until the last
//    day it is about, in India time, and is gone the next midnight
//    (Lokesh, 20 Dec 2026: "everyday date to date news and remove old
//    ones daily") - see lastDayOf.
//
// A source that fails keeps its last good reading, with the time it was
// read. Nothing is guessed: the bulletin's wording drifts ("Waiting
// Compartments..31", "Waiting compartments… outside line at Krishna
// Teja guest house"), so every field may be null - a number that cannot
// be read is left out, never made up.

const SSD_URL = "https://www.tirumala.org/";
const NEWS_URL = "https://news.tirumala.org/";
const BULLETIN_API =
  "https://news.tirumala.org/wp-json/wp/v2/posts" +
  "?search=total%20pilgrims%20who%20had%20darshan" +
  "&orderby=date&order=desc&per_page=3" +
  "&_fields=id,date_gmt,link,title,content";

const QUOTA_API =
  "https://news.tirumala.org/wp-json/wp/v2/posts" +
  "?search=quota%20release&orderby=date&order=desc&per_page=4" +
  "&_fields=id,date_gmt,link,title,content";

const NEWS_API =
  "https://news.tirumala.org/wp-json/wp/v2/posts" +
  "?orderby=date&order=desc&per_page=100" +
  "&_fields=id,date_gmt,link,title";
// TTD posts many times a day, mostly not for pilgrims. With the page
// before, 200 posts reach back about three weeks (to 19 Nov on 14 Dec
// 2026), so a notice like a token release stays on show while it matters.
const NEWS_OLDER = `${NEWS_API}&page=2`;
// The whole text of a few notices, by id: the days a headline leaves out.
const NEWS_BODIES =
  "https://news.tirumala.org/wp-json/wp/v2/posts" +
  "?_fields=id,content&per_page=20&include=";

const SSD_EVERY_MS = 2 * 60 * 1000;
const NEWS_EVERY_MS = 15 * 60 * 1000;
// A notice that names no last day is dropped this many days after it
// was posted; one that does stays until that day, but never longer than
// NEWS_DATED_DAYS. At most NEWS_MAX are kept.
const NEWS_DAYS = 30;
const NEWS_DATED_DAYS = 60;
const NEWS_MAX = 10;
const DAY_MS = 24 * 60 * 60 * 1000;
const BULLETIN_EVERY_MS = 15 * 60 * 1000;
// The quota notice comes once a month.
const QUOTA_EVERY_MS = 3 * 60 * 60 * 1000;
// After a failed read: try again sooner than the usual gap, not at once.
const RETRY_MS = 60 * 1000;
const FETCH_TIMEOUT_MS = 8000;

// An honest name, so TTD can see who is asking and how to reach us.
const USER_AGENT = "BatasariBot/1.0 (+https://batasariapp.com)";

const MONTHS = {
  jan: 1, feb: 2, mar: 3, apr: 4, may: 5, jun: 6,
  jul: 7, aug: 8, sep: 9, oct: 10, nov: 11, dec: 12,
};

// ------------------------------------------------------------
// READING THE TEXT
// ------------------------------------------------------------

function decodeEntities(s) {
  return String(s)
    .replace(/&#(\d+);/g, (_, n) => String.fromCodePoint(Number(n)))
    .replace(/&#x([0-9a-f]+);/gi, (_, n) => String.fromCodePoint(parseInt(n, 16)))
    .replace(/&nbsp;/g, " ")
    .replace(/&quot;/g, '"')
    .replace(/&lt;/g, "<")
    .replace(/&gt;/g, ">")
    .replace(/&amp;/g, "&");
}

/// HTML to one line of plain text.
function plainText(html) {
  return decodeEntities(String(html ?? "").replace(/<[^>]*>/g, " "))
    .replace(/\s+/g, " ")
    .trim();
}

/// "78,228" -> 78228. Anything that is not a plain count -> null.
function count(text) {
  if (text == null || !/^\d[\d,]*$/.test(String(text).trim())) return null;
  return Number(String(text).replace(/,/g, ""));
}

/// "10-Nov-2026" -> "2026-11-10".
function isoFromDayMonYear(text) {
  const m = /^(\d{1,2})-([A-Za-z]{3})-(\d{4})$/.exec(String(text ?? "").trim());
  const month = m && MONTHS[m[2].toLowerCase()];
  if (!month) return null;
  return `${m[3]}-${String(month).padStart(2, "0")}-${m[1].padStart(2, "0")}`;
}

/// "08.11.2026" or "09-11-2026" -> "2026-11-08".
function isoFromDmy(text) {
  const m = /(\d{1,2})[.\-/](\d{1,2})[.\-/](\d{4})/.exec(String(text ?? ""));
  if (!m) return null;
  return `${m[3]}-${m[2].padStart(2, "0")}-${m[1].padStart(2, "0")}`;
}

// ------------------------------------------------------------
// SOURCE 1: THE SSD BOX ON WWW.TIRUMALA.ORG
// ------------------------------------------------------------

function spanText(html, id) {
  const m = new RegExp(`<span[^>]*\\bid="${id}"[^>]*>([\\s\\S]*?)</span>`, "i").exec(html);
  return m ? plainText(m[1]) : null;
}

/// The running SSD slot, the day it is for and the tickets left, from
/// the box's ASP.NET labels (cph_Home_lblSlotName and the rest). Null
/// when the box is missing or empty - TTD changed the page.
function parseSsd(html) {
  const slot = spanText(html, "cph_Home_lblSlotName") || null;
  const date = isoFromDayMonYear(spanText(html, "cph_Home_lblSlotDate"));
  const ticketsLeft = count(spanText(html, "cph_Home_lblAvailableQuota"));
  const note = spanText(html, "cph_Home_lblNote") || null;

  if (!slot && !date && ticketsLeft == null) return null;

  return {
    slot,
    date,
    ticketsLeft,
    // TTD's own line under the numbers, kept short. Worth showing when
    // the numbers are missing - tokens stopped for a festival, say.
    note: note ? note.slice(0, 240) : null,
  };
}

// ------------------------------------------------------------
// SOURCE 1, AGAIN: TODAY'S SCHEDULE ON WWW.TIRUMALA.ORG
// ------------------------------------------------------------
// Lokesh, 10 Nov 2026: the darshan and seva timings, live, under the
// Tirumala card. TTD's own "Day Schedules" box sits on the same home
// page as the SSD box, so it costs no extra request. It changes with
// the weekday (a Tuesday adds Ashtadala Pada Padmaradhana), and TTD
// lists the day's own seva first.

/// Minutes into the temple's day, which starts with Suprabhatam before
/// dawn and runs past midnight: 02:30 sorts first, 00:45 last.
function dayMinutes(hhmm) {
  const [h, m] = hhmm.split(":").map(Number);
  const minutes = h * 60 + m;
  return minutes < 120 ? minutes + 1440 : minutes;
}

/// "06:00 - 07:00 hrs" -> {from: "06:00", to: "07:00"}; "00:45 hrs" -> {from: "00:45", to: null}.
function timeRange(text) {
  const m = /^(\d{1,2})[:.](\d{2})\s*(?:-\s*(\d{1,2})[:.](\d{2}))?\s*(?:hrs)?\.?$/i.exec(String(text).trim());
  if (!m) return null;
  return {
    from: `${m[1].padStart(2, "0")}:${m[2]}`,
    to: m[3] ? `${m[3].padStart(2, "0")}:${m[4]}` : null,
  };
}

/// Today's sevas and darshan hours, in the temple's order. "closed" marks
/// what pilgrims don't attend - TTD's "(Ekantam)", and Ekanta Seva and
/// its preparations. Null when the box is missing.
function parseSchedule(html) {
  const block = /<div[^>]*\bid="cph_Home_divEvents"[^>]*>([\s\S]*?)<\/div>/i.exec(html);
  if (!block) return null;

  const cells = [...block[1].matchAll(/<td[^>]*>([\s\S]*?)<\/td>/gi)]
    .map((m) => plainText(m[1]))
    .filter(Boolean);

  const items = [];
  for (let i = 0; i < cells.length - 1; i++) {
    const time = timeRange(cells[i]);
    if (!time || timeRange(cells[i + 1])) continue;

    const name = cells[i + 1].replace(/\s*,\s*/g, ", ").replace(/\s+/g, " ").trim();
    items.push({ ...time, name, closed: /ekant/i.test(name) });
    i++;
  }
  if (!items.length) return null;

  items.sort((a, b) => dayMinutes(a.from) - dayMinutes(b.from));

  // "10-11-2026 , Tuesday"
  const stamp = spanText(html, "cph_Home_spnDate") || "";
  const weekday = /,\s*([A-Za-z]+)/.exec(stamp)?.[1] ?? null;

  return { date: isoFromDmy(stamp), weekday, items };
}

// ------------------------------------------------------------
// SOURCE 2: THE DAILY BULLETIN ON TTD NEWS
// ------------------------------------------------------------

/// Free darshan hours, without an SSD token: "…15 H." -> {from: 15}.
/// "12 to 14 Hrs" -> {from: 12, to: 14}.
function darshanHours(body) {
  const hours = String.raw`(\d+(?:\.\d+)?)(?:\s*(?:to|-|–)\s*(\d+(?:\.\d+)?))?\s*(?:H|Hrs?|hours?)\b`;
  const m =
    // The line for pilgrims without a token, when the bulletin has both.
    new RegExp(String.raw`Sarva\s*darshan\w*\s*\(?\s*without\s+SSD[^0-9]*?` + hours, "i").exec(body) ||
    new RegExp(String.raw`Sarva\s*darshan\w*[^0-9]*?` + hours, "i").exec(body);
  if (!m) return { from: null, to: null };
  return { from: Number(m[1]), to: m[2] != null ? Number(m[2]) : null };
}

/// One TTD News post: yesterday's totals and today's queue. Null when
/// nothing in it can be read.
function parseBulletin(post) {
  if (!post) return null;

  const title = plainText(post.title?.rendered ?? post.title);
  const body = plainText(post.content?.rendered ?? post.content);

  // "Total pilgrims who had darshan on 08.11.2026: 78,228"
  const head = /darshan\s+on\s+([\d.\-/]+)\s*[:\-–]?\s*([\d,]+)/i.exec(title);
  const yesterday = {
    date: head ? isoFromDmy(head[1]) : null,
    pilgrims: head ? count(head[2]) : null,
    tonsures: count(/Tonsures\s*[:.…\-–]*\s*([\d,]+)/i.exec(body)?.[1]),
    hundiCrore: null,
  };

  // "Hundi kanukalu: 4.01 CR", "4.17CR", "3.34 Cr" - or lakhs.
  const hundi = /Hundi\s+kanukalu\s*[:.…\-–]*\s*(?:Rs\.?|₹)?\s*(\d+(?:\.\d+)?)\s*(crores?|cr|lakhs?|lacs?)\b/i.exec(body);
  if (hundi) {
    const value = Number(hundi[1]);
    yesterday.hundiCrore = /^la/i.test(hundi[2]) ? Number((value / 100).toFixed(4)) : value;
  }

  // "Present Situation on 09-11-2026: Waiting Compartments..31" or
  // "…Waiting compartments… outside line at Krishna Teja guest house".
  const queue = {
    date: isoFromDmy(/Present\s+Situation\s+on\s+([\d.\-/]+)/i.exec(body)?.[1]),
    compartments: null,
    queueNote: null,
    freeDarshanHours: null,
    freeDarshanHoursTo: null,
  };

  const waiting = /Waiting\s+compartments?\s*[.…:\-–]*\s*([\s\S]*?)\s*(?=Approx|$)/i.exec(body);
  if (waiting) {
    const what = waiting[1].replace(/[\s.…,;:]+$/, "").trim();
    if (/^\d+$/.test(what)) {
      queue.compartments = Number(what);
    } else if (what) {
      queue.queueNote = (what[0].toUpperCase() + what.slice(1)).slice(0, 140);
    }
  }

  const hours = darshanHours(body);
  queue.freeDarshanHours = hours.from;
  queue.freeDarshanHoursTo = hours.to;

  const has = (o) => Object.values(o).some((v) => v != null);
  if (!has(yesterday) && !has(queue)) return null;

  return {
    yesterday: has(yesterday) ? yesterday : null,
    queue: has(queue) ? queue : null,
    postedAt: post.date_gmt ? new Date(`${post.date_gmt}Z`).toISOString() : null,
    link: typeof post.link === "string" ? post.link : null,
  };
}

// ------------------------------------------------------------
// SOURCE 3: TTD'S MONTHLY QUOTA NOTICE ON TTD NEWS
// ------------------------------------------------------------
// Lokesh, 10 Nov 2026: Free, ₹300 and ₹500 darshan "all in one place".
// TTD shows ₹300 and Srivani (₹500 VIP break) tickets left only after
// login, but posts when each month's tickets go on sale: "Oct 24, 10 AM:
// Rs. 300 Special Entry Darshan", "11 AM: Srivani Trust darshan tickets"
// (a line without a date keeps the one above).

const MONTH_INDEX = {
  jan: 1, feb: 2, mar: 3, apr: 4, may: 5, jun: 6, jul: 7, aug: 8, sep: 9, oct: 10, nov: 11, dec: 12,
};

/// The notice's lines, as plain text.
function lines(html) {
  return decodeEntities(String(html ?? "").replace(/<\/(p|li|div|h\d)>|<br\s*\/?>/gi, "\n").replace(/<[^>]*>/g, " "))
    .split("\n")
    .map((l) => l.replace(/\s+/g, " ").trim())
    .filter(Boolean);
}

/// A TTD News quota notice -> {forMonth: "2027-01", sed300, srivani}
/// (sale times as ISO, India time). Null when it isn't one.
function parseQuota(post) {
  if (!post) return null;
  const title = plainText(post.title?.rendered ?? post.title);
  if (!/quota/i.test(title)) return null;

  const text = lines(post.content?.rendered ?? post.content);
  const posted = post.date_gmt ? new Date(`${post.date_gmt}Z`) : null;
  const postYear = posted ? posted.getUTCFullYear() : null;
  const postMonth = posted ? posted.getUTCMonth() + 1 : null;

  // "...for the month of January 2027", or the title: "JANUARY DARSHAN ..."
  const forText = /for the month of ([A-Za-z]+)\s+(\d{4})/i.exec(text.join(" "));
  let forMonth = null;
  if (forText && MONTH_INDEX[forText[1].slice(0, 3).toLowerCase()]) {
    forMonth = `${forText[2]}-${String(MONTH_INDEX[forText[1].slice(0, 3).toLowerCase()]).padStart(2, "0")}`;
  } else {
    const m = /^([A-Za-z]+)\s+DARSHAN/i.exec(title);
    const month = m && MONTH_INDEX[m[1].slice(0, 3).toLowerCase()];
    if (month && postYear) forMonth = `${month < postMonth ? postYear + 1 : postYear}-${String(month).padStart(2, "0")}`;
  }

  const sales = { sed300: null, srivani: null };
  let day = null;
  let month = null;
  for (const line of text) {
    const m = /^(?:([A-Za-z]{3,9})\.?\s+(\d{1,2}),?\s*)?(\d{1,2})(?::(\d{2}))?\s*(AM|PM)\s*:\s*(.+)$/i.exec(line);
    if (!m) continue;
    if (m[1] && MONTH_INDEX[m[1].slice(0, 3).toLowerCase()]) {
      month = MONTH_INDEX[m[1].slice(0, 3).toLowerCase()];
      day = Number(m[2]);
    }
    if (!month || !day || !postYear) continue;

    const kind = /special entry darshan|rs\.?\s*300\b|₹\s*300\b/i.test(m[6]) ? "sed300"
      : /srivani/i.test(m[6]) ? "srivani"
      : null;
    if (!kind || sales[kind]) continue;

    let hour = Number(m[3]) % 12;
    if (/pm/i.test(m[5])) hour += 12;
    const year = month < postMonth - 6 ? postYear + 1 : postYear;
    sales[kind] = `${year}-${String(month).padStart(2, "0")}-${String(day).padStart(2, "0")}` +
      `T${String(hour).padStart(2, "0")}:${m[4] ?? "00"}:00+05:30`;
  }

  if (!forMonth || (!sales.sed300 && !sales.srivani)) return null;

  return {
    forMonth,
    ...sales,
    postedAt: posted ? posted.toISOString() : null,
    link: typeof post.link === "string" ? post.link : null,
  };
}

/// The newest quota notice among the posts WordPress returned.
function newestQuota(posts) {
  if (!Array.isArray(posts)) return null;
  for (const p of posts) {
    const q = parseQuota(p);
    if (q) return q;
  }
  return null;
}

/// The newest darshan bulletin among the posts WordPress returned.
function newestBulletin(posts) {
  if (!Array.isArray(posts)) return null;
  const post = posts.find((p) => /pilgrims\s+who\s+had\s+darshan/i.test(plainText(p?.title?.rendered)));
  return parseBulletin(post);
}

// ------------------------------------------------------------
// TTD NEWS: THE NOTICES THAT CHANGE A PILGRIM'S PLANS
// ------------------------------------------------------------

// What a pilgrim needs to hear about. Tried on TTD's 300 posts from
// 10 Oct to 13 Dec 2026: it kept the quota releases, the Vaikuntha
// Dwara Darshan tickets and tokens, "SV Museum to remain closed", the
// Srinivasa Divya Anugraha Homam suspended, Dhanurmasam (Suprabhatam
// is replaced), Koil Alwar Tirumanjanam at the Srivari temple (no VIP
// break that day), recommendation letters not accepted, and the
// month's festival list - and none of the processions, cultural
// evenings, donations and visits.
const NEWS_WANT = new RegExp(
  "\\b(" +
    [
      "quotas?", "tickets?", "tokens?", "darshan\\w*", "dwara",
      "cancel\\w*", "suspend\\w*", "postpone\\w*", "resum\\w*", "reopen\\w*",
      "closed", "closure", "recommendation letters?", "online",
      "accommodation", "rooms?", "srivani", "angapradakshin\\w*", "arjitha",
      "ssd", "special entry", "break", "footpath", "alipiri", "srivari mettu",
      "ghat roads?", "koil alwar", "dhanurmas\\w*", "important (?:religious )?events",
      "rush", "not be (?:allowed|accepted|available|issued)", "no entry", "restrict\\w*",
      "laddus?",
    ].join("|") +
    ")\\b",
  "i",
);

const NEWS_SKIP = new RegExp(
  "\\b(" +
    [
      "donat\\w*", "case registered", "honou?r\\w*", "bless\\w*", "cultur\\w*",
      "books?", "competitions?", "e-auction", "auction", "water level",
      "recruit\\w*", "employees?", "pilgrims who had darshan", "inspect\\w*",
      "review\\w*", "meetings?", "minister", "chairman", "mla", "mps?",
      "offers? prayers", "arrangements?", "pujas?", "abhishek\\w*", "sale",
      "ensure", "gears? up", "glow\\w*", "lights", "festive", "conclusion",
      "grand\\w*", "resonates?", "shines?", "programmes?", "vahan\\w*",
      "procession", "chants?", "devotional", "spiritual", "awareness",
      "training", "students?", "education", "skills?", "calendars?",
      "diar(?:y|ies)", "visits?", "exhibition",
    ].join("|") +
    ")\\b" +
    // Something already done is not news for a pilgrim's plans: "held",
    // "performed" - but "to be performed" is still to come.
    "|(?<!to be )\\b(?:held|performed)\\b",
  "i",
);

// A Telugu-only post: the same notices, in Telugu.
const NEWS_WANT_TE = /(టికెట్|టోకెన్|కోటా|రద్దు|నిలిపివేత|వైకుంఠ ద్వార|ఆర్జిత|అంగప్రదక్షిణ|శ్రీవాణి|ధనుర్మాస)/;

// Kept in capitals in a headline.
const UPPER_WORDS = new Set([
  "SV", "TTD", "SSD", "SED", "VIP", "EO", "JEO", "AEO", "IIT", "NRI", "NRIS",
  "AP", "SVBC", "SVIMS", "QR", "ID", "UPI", "II", "III", "IV",
]);
// Left small inside a headline.
const SMALL_WORDS = new Set([
  "a", "an", "and", "as", "at", "by", "for", "from", "in", "into", "of",
  "on", "or", "the", "to", "with", "till", "upto", "via",
]);

/// TTD writes most headlines in capitals: "SV MUSEUM TO REMAIN CLOSED
/// ON DECEMBER 15" -> "SV Museum to Remain Closed on December 15". A
/// headline TTD wrote in ordinary case is left as it is.
function headlineCase(text) {
  const letters = text.match(/[A-Za-z]/g) || [];
  const capitals = text.match(/[A-Z]/g) || [];
  if (!letters.length || capitals.length / letters.length < 0.7) return text;

  let first = true;
  return text.replace(/[A-Za-z][A-Za-z']*/g, (word) => {
    const upper = word.toUpperCase();
    const base = upper.replace(/'S$/, "");
    let out;
    if (UPPER_WORDS.has(base)) {
      out = base + (upper.endsWith("'S") ? "'s" : "");
    } else if (!first && SMALL_WORDS.has(word.toLowerCase())) {
      out = word.toLowerCase();
    } else {
      out = word.charAt(0).toUpperCase() + word.slice(1).toLowerCase();
    }
    first = false;
    return out;
  });
}

/// "SV MUSEUM TO REMAIN CLOSED ON DECEMBER 15 _ డిసెంబర్ 15న ..." ->
/// the English part and the Telugu part (TTD puts either first).
function splitTitle(raw) {
  const parts = plainText(raw)
    .split(/\s+_\s+/)
    .map((p) => p.trim())
    .filter(Boolean);
  const latin = (p) => (p.match(/[A-Za-z]/g) || []).length;
  const telugu = (p) => (p.match(/[\u0C00-\u0C7F]/g) || []).length;

  return {
    en: parts.find((p) => latin(p) > telugu(p)) ?? null,
    te: parts.find((p) => telugu(p) >= latin(p) && telugu(p) > 0) ?? null,
  };
}

/// Whether a TTD headline is a notice that changes a pilgrim's plans.
function isPilgrimNotice(en, te) {
  if (en) {
    if (!NEWS_WANT.test(en) || NEWS_SKIP.test(en)) return false;
    // Koil Alwar Tirumanjanam closes darshan for hours - at the Srivari
    // temple in Tirumala; the same cleaning at other temples doesn't.
    if (/koil alwar/i.test(en) && !/srivari temple|tirumala/i.test(en)) return false;
    return true;
  }
  return Boolean(te && NEWS_WANT_TE.test(te));
}

// ------------------------------------------------------------
// THE LAST DAY A NOTICE IS ABOUT
// ------------------------------------------------------------
// "SV Museum to Remain Closed on December 15" is about 15 Dec; "suspended
// from December 20 to 29" about the 29th; "డిసెంబరు 16 నుండి జనవరి 14వ
// తేదీ వరకు" (16 Dec to 14 Jan) about 14 Jan. A headline with no day
// ("March 2027 Darshan and Accommodation Quota Details") takes the last
// day its notice names after the day it was posted (the quota's last
// release, 24 Dec). Something with no end - "from December 16", "December
// 17 onwards", "until further orders" - has no last day: it stays like a
// notice with no day at all, for NEWS_DAYS.

const IST_MS = 330 * 60 * 1000;

/// The day it is in India at a moment: "2026-12-20".
function indiaDay(ms) {
  return new Date(ms + IST_MS).toISOString().slice(0, 10);
}

const EN_MONTH = {
  jan: 1, january: 1, feb: 2, february: 2, mar: 3, march: 3, apr: 4, april: 4,
  may: 5, jun: 6, june: 6, jul: 7, july: 7, aug: 8, august: 8, sep: 9, sept: 9,
  september: 9, oct: 10, october: 10, nov: 11, november: 11, dec: 12, december: 12,
};
const TE_MONTH = {
  "జనవరి": 1, "ఫిబ్రవరి": 2, "మార్చి": 3, "ఏప్రిల్": 4, "మే": 5, "జూన్": 6,
  "జూలై": 7, "జులై": 7, "ఆగస్టు": 8, "ఆగష్టు": 8, "సెప్టెంబరు": 9, "సెప్టెంబర్": 9,
  "అక్టోబరు": 10, "అక్టోబర్": 10, "నవంబరు": 11, "నవంబర్": 11, "డిసెంబరు": 12, "డిసెంబర్": 12,
};
// Between two days of one span: "20 to 29", "20-29", "20 and 21",
// Telugu "20 నుండి 29".
const SPAN_WORDS = new Set(["to", "till", "until", "upto", "-", "and", "&", ",", "నుండి", "నుంచి", "మరియు"]);
// Before a day something starts on and goes on from: "from December 16".
const START_WORDS = new Set([
  "from", "starting", "starts", "start", "beginning", "begins", "begin",
  "commencing", "commences", "commence",
]);
// After such a day: "December 17 onwards", Telugu "డిసెంబరు 16 నుంచి".
const ONWARD_WORDS = new Set(["onwards", "onward", "నుండి", "నుంచి"]);
// Telugu words that may sit between a day and what follows it: "14వ తేదీ వరకు".
const TE_DAY_WORDS = new Set(["తేదీ", "తేదీన", "తేదీల"]);
// A number followed by one of these is a time or an amount, not a day.
const NOT_DAY_AFTER = new Set([
  "am", "pm", "noon", "hrs", "hr", "hours", "hour", "minutes", "mins", "lakh",
  "lakhs", "crore", "crores", "గంటలకు", "గంటల", "గంటలు",
]);
const NO_END = /\b(?:until|till)\s+further\s+(?:orders?|notice|intimation)\b|తదుపరి\s+(?:ఉత్తర్వులు|ప్రకటన)/i;

/// Words, numbers ("15", "15th", Telugu "15న") and the marks that join days.
function dayTokens(text) {
  return (
    String(text ?? "")
      .toLowerCase()
      .replace(/[\u2013\u2014]/g, "-")
      .match(/\d+(?:st|nd|rd|th)?[\u0C00-\u0C7F\u200C\u200D]*|[a-z]+|[\u0C00-\u0C7F\u200C\u200D]+|[-,&:]/g) ?? []
  );
}

function monthOf(tok) {
  return (tok != null && (EN_MONTH[tok] ?? TE_MONTH[tok])) || 0;
}

function yearOf(tok) {
  if (!/^\d{4}$/.test(tok ?? "")) return 0;
  const y = Number(tok);
  return y >= 2000 && y <= 2100 ? y : 0;
}

/// The day of the month at toks[i], or 0: "10 AM", "7:04" and "Rs.300" are not days.
function dayAt(toks, i) {
  const m = /^(\d{1,2})(?!\d)/.exec(toks[i] ?? "");
  if (!m) return 0;
  const d = Number(m[1]);
  if (d < 1 || d > 31) return 0;
  const next = toks[i + 1];
  if (NOT_DAY_AFTER.has(next)) return 0;
  if ((next === "a" || next === "p") && toks[i + 2] === "m") return 0;
  if (next === ":" && /^\d/.test(toks[i + 2] ?? "")) return 0;
  if (toks[i - 1] === ":" && /^\d/.test(toks[i - 2] ?? "")) return 0;
  return d;
}

/// Past Telugu "తేదీ" after a day: the token that really follows it.
function afterDay(toks, i) {
  let j = i + 1;
  while (TE_DAY_WORDS.has(toks[j])) j++;
  return j;
}

/// The days a text names: { ends, opens } as [{ m, d, y, link }], where
/// opens are days something starts on and goes on from. y is 0 when the
/// text gives no year; link points to the day of the same span a bare
/// day ("29" in "December 20 to 29") takes its month and year from.
function daysIn(text) {
  const toks = dayTokens(text);
  const days = [];

  for (let i = 0; i < toks.length; i++) {
    const m = monthOf(toks[i]);
    if (!m) continue;

    // "December 15", "December 15, 2026", Telugu "డిసెంబర్ 15న", "2027 జనవరి 14వ".
    let d = dayAt(toks, i + 1);
    if (d) {
      let end = i + 1;
      let y = 0;
      if (yearOf(toks[i + 2])) {
        y = yearOf(toks[i + 2]);
        end = i + 2;
      } else if (toks[i + 2] === "," && yearOf(toks[i + 3])) {
        y = yearOf(toks[i + 3]);
        end = i + 3;
      }
      if (!y && yearOf(toks[i - 1])) y = yearOf(toks[i - 1]);
      days.push({ m, d, y, start: i, end });
      continue;
    }

    // "15 December", "30 November 2026", "15th of December".
    const at = toks[i - 1] === "of" ? i - 2 : i - 1;
    d = dayAt(toks, at);
    if (d && !days.some((x) => x.end >= at)) {
      let end = i;
      let y = 0;
      if (yearOf(toks[i + 1])) {
        y = yearOf(toks[i + 1]);
        end = i + 1;
      } else if (toks[i + 1] === "," && yearOf(toks[i + 2])) {
        y = yearOf(toks[i + 2]);
        end = i + 2;
      }
      days.push({ m, d, y, start: at, end });
    }
  }

  // Spans: a day followed by a span word and another day starts that span.
  const isStart = new Set();
  // The last day of a span is its end, even after "from": "from 20 to 29 December".
  const isEnd = new Set();
  const extra = [];
  const taken = (k) => days.some((x) => x.start <= k && k <= x.end);
  for (let n = 0; n < days.length; n++) {
    const a = days[n];

    // "December 20 to 29", "December 20 and 21", "డిసెంబరు 20 నుండి 29 వరకు".
    let prev = a;
    for (;;) {
      const j = afterDay(toks, prev.end);
      if (!SPAN_WORDS.has(toks[j])) break;
      const nextFull = days.find((x) => x.start === j + 1 || (x.start === j + 2 && toks[j + 1] === "of"));
      if (nextFull) {
        isStart.add(prev);
        isEnd.add(nextFull);
        break;
      }
      const d = dayAt(toks, j + 1);
      if (!d || taken(j + 1)) break;
      isStart.add(prev);
      const bare = { m: a.m, d, y: a.y, start: j + 1, end: j + 1, link: prev, after: true };
      extra.push(bare);
      isEnd.add(bare);
      prev = bare;
    }

    // "20 to 29 December", "20th and 21st December".
    const j = a.start - 1;
    if (SPAN_WORDS.has(toks[j])) {
      const d = dayAt(toks, j - 1);
      if (d && !taken(j - 1) && !extra.some((x) => x.start === j - 1)) {
        const bare = { m: a.m, d, y: a.y, start: j - 1, end: j - 1, link: a, after: false };
        extra.push(bare);
        isStart.add(bare);
        isEnd.add(a);
      }
    }
  }

  const ends = [];
  const opens = [];
  for (const x of days.concat(extra)) {
    if (isStart.has(x)) continue;
    const before = toks.slice(Math.max(0, x.start - 3), x.start);
    const onward = ONWARD_WORDS.has(toks[afterDay(toks, x.end)]);
    const starts = !isEnd.has(x) && (before.some((w) => START_WORDS.has(w)) || onward);
    (starts ? opens : ends).push(x);
  }
  return { ends, opens };
}

/// A day the text names, as "YYYY-MM-DD", with the year it has or, when
/// it has none, the one that puts it nearest the day it was posted.
function resolveDay(x, postedDay) {
  let y = x.y;
  let m = x.m;
  if (x.link) {
    const base = resolveDay(x.link, postedDay);
    if (!base) return null;
    y = Number(base.slice(0, 4));
    m = x.link.m;
    // "December 30 to 2" ends in January; "30 to 2 January" starts in December.
    if (x.after && x.d < Number(base.slice(8, 10))) m += 1;
    if (!x.after && x.d > Number(base.slice(8, 10))) m -= 1;
    if (m > 12) {
      m = 1;
      y += 1;
    } else if (m < 1) {
      m = 12;
      y -= 1;
    }
  } else if (!y) {
    const posted = Date.parse(`${postedDay}T00:00:00Z`);
    const py = Number(postedDay.slice(0, 4));
    let best = null;
    for (const cand of [py - 1, py, py + 1]) {
      const t = Date.UTC(cand, m - 1, x.d);
      if (best == null || Math.abs(t - posted) < Math.abs(best.t - posted)) best = { y: cand, t };
    }
    y = best.y;
  }
  const t = new Date(Date.UTC(y, m - 1, x.d));
  if (t.getUTCMonth() !== m - 1 || t.getUTCDate() !== x.d) return null; // 31 November
  return t.toISOString().slice(0, 10);
}

/// The last day, in India, that a notice is about - "YYYY-MM-DD" - or
/// null when it names none or has no end. texts: its English and Telugu
/// headline, or its whole text. laterOnly: count only days after the day
/// it was posted, so a notice's own dateline ("Tirumala, 12 December
/// 2026:") and what has already happened don't count.
function lastDayOf(texts, postedDay, { laterOnly = false } = {}) {
  const ends = [];
  const opens = [];
  for (const text of texts) {
    if (!text) continue;
    if (NO_END.test(text)) return null;
    const found = daysIn(text);
    for (const x of found.ends) {
      const day = resolveDay(x, postedDay);
      if (day && (!laterOnly || day > postedDay)) ends.push(day);
    }
    for (const x of found.opens) {
      const day = resolveDay(x, postedDay);
      if (day && (!laterOnly || day > postedDay)) opens.push(day);
    }
  }
  if (!ends.length) return null;
  const last = ends.reduce((a, b) => (a > b ? a : b));
  // Something that starts after the last day and goes on has no end.
  if (opens.some((d) => d > last)) return null;
  return last;
}

/// The notices still current on the day it is in India: one whose last
/// day has gone is dropped at that midnight.
function currentNews(news, now = Date.now()) {
  if (!Array.isArray(news)) return [];
  const today = indiaDay(now);
  return news.filter((n) => {
    const posted = Date.parse(n?.postedAt);
    if (Number.isNaN(posted)) return false;
    if (n.endsOn) return n.endsOn >= today && posted >= now - NEWS_DATED_DAYS * DAY_MS;
    return posted >= now - NEWS_DAYS * DAY_MS;
  });
}

/// TTD News posts (WordPress's JSON) -> the newest pilgrim notices still
/// current: [{ id, title, titleTe, postedAt, endsOn, link }], newest
/// first. bodies: the whole text of some notices, by id, for the last day
/// of one whose headline names none.
function pickNews(posts, now = Date.now(), { bodies = null, limit = NEWS_MAX } = {}) {
  if (!Array.isArray(posts)) return [];

  const oldest = now - NEWS_DATED_DAYS * DAY_MS;
  const seen = new Set();
  const out = [];

  for (const p of posts) {
    const { en, te } = splitTitle(p?.title?.rendered);
    if (!isPilgrimNotice(en, te)) continue;

    const posted = new Date(`${p?.date_gmt}Z`);
    if (Number.isNaN(posted.getTime()) || posted.getTime() < oldest) continue;

    // TTD sometimes posts the same notice twice.
    const key = (en ?? te).toLowerCase().replace(/[^a-z0-9\u0C00-\u0C7F]+/g, " ").trim();
    if (seen.has(key)) continue;
    seen.add(key);

    const postedDay = indiaDay(posted.getTime());
    let endsOn = lastDayOf([en, te], postedDay);
    const body = bodies && bodies.get(p.id);
    if (!endsOn && body) endsOn = lastDayOf([plainText(body)], postedDay, { laterOnly: true });

    out.push({
      id: p.id ?? null,
      title: en ? headlineCase(en) : te,
      titleTe: en ? te : null,
      postedAt: posted.toISOString(),
      endsOn,
      link: typeof p.link === "string" && /^https:\/\/news\.tirumala\.org\//.test(p.link) ? p.link : NEWS_URL,
    });
  }

  const newest = out.sort((a, b) => (a.postedAt < b.postedAt ? 1 : a.postedAt > b.postedAt ? -1 : 0));
  return currentNews(newest, now).slice(0, limit);
}

// ------------------------------------------------------------
// FETCHING, AND THE LAST GOOD READINGS
// ------------------------------------------------------------

async function fetchText(url) {
  const res = await fetch(url, {
    headers: { "User-Agent": USER_AGENT },
    signal: AbortSignal.timeout(FETCH_TIMEOUT_MS),
    redirect: "follow",
  });
  if (!res.ok) throw new Error(`HTTP ${res.status}`);
  return res.text();
}

/// The whole text of TTD News posts by id: Map(id -> HTML). Nothing on
/// failure - a notice then keeps the age rule, it is never dropped early.
async function readBodies(ids) {
  const wanted = ids.filter((id) => Number.isInteger(id) && id > 0).slice(0, 20);
  const bodies = new Map();
  if (!wanted.length) return bodies;
  try {
    const posts = JSON.parse(await fetchText(`${NEWS_BODIES}${wanted.join(",")}`));
    for (const p of Array.isArray(posts) ? posts : []) {
      const html = p?.content?.rendered ?? p?.content;
      if (Number.isInteger(p?.id) && typeof html === "string") bodies.set(p.id, html);
    }
  } catch (e) {
    console.warn(`tirumala-live: TTD News notice texts - ${e.message}`);
  }
  return bodies;
}

// What time it is for which notices are current. Tests set it.
let newsNow = () => Date.now();

const cache = {
  ssd: null,
  ssdReadAt: null,
  nextSsdAt: 0,
  schedule: null,
  scheduleReadAt: null,
  bulletin: null,
  bulletinReadAt: null,
  nextBulletinAt: 0,
  quota: null,
  nextQuotaAt: 0,
  news: null,
  newsReadAt: null,
  nextNewsAt: 0,
};
let refreshing = null;

/// Reads whichever source is due. Concurrent callers share one read.
function refresh(now = Date.now()) {
  if (refreshing) return refreshing;

  const jobs = [];

  if (now >= cache.nextSsdAt) {
    cache.nextSsdAt = now + RETRY_MS;
    jobs.push(
      fetchText(SSD_URL)
        .then((html) => {
          // The schedule first: it's on the same page, and a missing SSD
          // box (tokens stopped for a festival) mustn't hide it.
          const schedule = parseSchedule(html);
          if (schedule) {
            cache.schedule = schedule;
            cache.scheduleReadAt = new Date().toISOString();
          }

          const ssd = parseSsd(html);
          if (!ssd) throw new Error("the Slotted Sarva Darshan box was not found");
          cache.ssd = ssd;
          cache.ssdReadAt = new Date().toISOString();
          cache.nextSsdAt = Date.now() + SSD_EVERY_MS;
        })
        .catch((e) => console.warn(`tirumala-live: tirumala.org - ${e.message}`)),
    );
  }

  if (now >= cache.nextBulletinAt) {
    cache.nextBulletinAt = now + RETRY_MS;
    jobs.push(
      fetchText(BULLETIN_API)
        .then((text) => {
          const bulletin = newestBulletin(JSON.parse(text));
          if (!bulletin) throw new Error("no darshan bulletin among the newest posts");
          cache.bulletin = bulletin;
          cache.bulletinReadAt = new Date().toISOString();
          cache.nextBulletinAt = Date.now() + BULLETIN_EVERY_MS;
        })
        .catch((e) => console.warn(`tirumala-live: TTD News - ${e.message}`)),
    );
  }

  if (now >= cache.nextQuotaAt) {
    cache.nextQuotaAt = now + RETRY_MS;
    jobs.push(
      fetchText(QUOTA_API)
        .then((text) => {
          const quota = newestQuota(JSON.parse(text));
          if (!quota) throw new Error("no quota notice among the newest posts");
          cache.quota = quota;
          cache.nextQuotaAt = Date.now() + QUOTA_EVERY_MS;
        })
        .catch((e) => console.warn(`tirumala-live: TTD News quota - ${e.message}`)),
    );
  }

  if (now >= cache.nextNewsAt) {
    cache.nextNewsAt = now + RETRY_MS;
    jobs.push(
      Promise.all([
        fetchText(NEWS_API),
        // Without the older page, the newest page alone.
        fetchText(NEWS_OLDER).catch(() => "[]"),
      ])
        .then(async ([text, olderText]) => {
          const posts = JSON.parse(text);
          if (!Array.isArray(posts)) throw new Error("TTD News sent no list of posts");
          let older = [];
          try {
            older = JSON.parse(olderText);
          } catch {
            older = [];
          }
          const all = posts.concat(Array.isArray(older) ? older : []);
          const at = newsNow();
          // A headline that names no last day: the notice's own text may.
          const undated = pickNews(all, at, { limit: NEWS_MAX * 2 }).filter((n) => !n.endsOn);
          const bodies = await readBodies(undated.map((n) => n.id));
          // No notice this month is a real answer: an empty list.
          cache.news = pickNews(all, at, { bodies });
          cache.newsReadAt = new Date().toISOString();
          cache.nextNewsAt = Date.now() + NEWS_EVERY_MS;
        })
        .catch((e) => console.warn(`tirumala-live: TTD News notices - ${e.message}`)),
    );
  }

  if (!jobs.length) return Promise.resolve();

  refreshing = Promise.all(jobs).finally(() => {
    refreshing = null;
  });
  return refreshing;
}

/// What the app gets. Every part may be null; the app hides what is.
function snapshot() {
  const b = cache.bulletin;

  return {
    success: true,
    ssd: cache.ssd ? { ...cache.ssd, readAt: cache.ssdReadAt } : null,
    queue: b?.queue ? { ...b.queue, postedAt: b.postedAt } : null,
    yesterday: b?.yesterday ?? null,
    schedule: cache.schedule ? { ...cache.schedule, readAt: cache.scheduleReadAt } : null,
    quota: cache.quota,
    // TTD's newest notices for pilgrims, newest first; [] when none. One
    // whose last day has gone leaves at India's midnight, read or not.
    news: currentNews(cache.news ?? [], newsNow()),
    newsReadAt: cache.newsReadAt,
    sources: { ssd: SSD_URL, bulletin: b?.link ?? NEWS_URL, news: NEWS_URL },
  };
}

function registerTirumalaLive(app) {
  app.get("/api/tirumala/live", async (_req, res) => {
    await refresh();

    // One answer for everyone for 30 seconds at Vercel's edge, then a
    // fresh one fetched in the background.
    res.set("Cache-Control", "public, max-age=0, s-maxage=30, stale-while-revalidate=60");
    return res.json(snapshot());
  });
}

/// Tests only: forget every reading.
function resetForTests() {
  Object.assign(cache, {
    ssd: null,
    ssdReadAt: null,
    nextSsdAt: 0,
    schedule: null,
    scheduleReadAt: null,
    bulletin: null,
    bulletinReadAt: null,
    nextBulletinAt: 0,
    quota: null,
    nextQuotaAt: 0,
    news: null,
    newsReadAt: null,
    nextNewsAt: 0,
  });
  refreshing = null;
  newsNow = () => Date.now();
}

/// Tests only: the time for which notices are current.
function setNewsClockForTests(clock) {
  newsNow = typeof clock === "function" ? clock : () => Date.now();
}

module.exports = {
  registerTirumalaLive,
  parseSsd,
  parseSchedule,
  parseQuota,
  parseBulletin,
  newestBulletin,
  plainText,
  pickNews,
  currentNews,
  lastDayOf,
  indiaDay,
  headlineCase,
  splitTitle,
  resetForTests,
  setNewsClockForTests,
  SSD_URL,
  BULLETIN_API,
  QUOTA_API,
  NEWS_API,
  NEWS_OLDER,
  NEWS_BODIES,
};
