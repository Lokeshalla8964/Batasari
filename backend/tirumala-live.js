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

const SSD_EVERY_MS = 2 * 60 * 1000;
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
    sources: { ssd: SSD_URL, bulletin: b?.link ?? NEWS_URL },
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
  });
  refreshing = null;
}

module.exports = {
  registerTirumalaLive,
  parseSsd,
  parseSchedule,
  parseQuota,
  parseBulletin,
  newestBulletin,
  plainText,
  resetForTests,
  SSD_URL,
  BULLETIN_API,
  QUOTA_API,
};
