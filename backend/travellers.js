// ============================================================
// FIND TRAVELLERS - BY BATASARI ID OR BY NAME
// ============================================================
//
// GET /api/travellers/search?q=ravi        (or q=0B82B945)
//   Authorization: Bearer <the caller's sign-in token>
//   The search box on Connect. Eight letters and numbers are tried as a
//   Batasari ID first; anything else (at least 3 letters) searches
//   names. Up to 20 travellers, verified first.
//
//   Name search only finds people who allow it: "Let others find me by
//   name" (profiles.searchable, on unless turned off, in Profile ->
//   Privacy & Security). A Batasari ID always finds its owner - someone
//   who shares their ID wants to be found.
//
// GET /api/travellers/find?id=4F3A9C21
//   Authorization: Bearer <the caller's sign-in token>
//
// Every account has a short Batasari ID: the first 8 characters of its
// account number, shown on the profile (AuthService.shortUserId in the
// app). Travellers share it - "add me, my ID is 4F3A9C21" - and this
// finds the profile it belongs to, so the app can open it.
//
// Answers only what anyone already sees on a trip card: name, photo,
// home city and whether they are verified. Never their email, phone or
// date of birth. Signed-in travellers only, a few lookups a minute, and
// nobody is found who has blocked the searcher (or been blocked by
// them), or whose account is suspended.

const { serviceClient, serverError } = require("./alerts.js");
const { overSharedLimit } = require("./rate-limit.js");

const SHORT_ID = /^[0-9a-f]{8}$/;

// A short ID is the start of an account number, so its accounts are
// the ones between <id>-0000-0000-0000-000000000000 and
// <id>-ffff-ffff-ffff-ffffffffffff: a plain range on the id column, no
// database function needed.
function idRange(shortId) {
  return [
    `${shortId}-0000-0000-0000-000000000000`,
    `${shortId}-ffff-ffff-ffff-ffffffffffff`,
  ];
}

/// What the traveller typed, as 8 lowercase hex characters, or null.
/// Spaces, a leading # and the full account number are all accepted.
function cleanShortId(raw) {
  const compact = String(raw || "").trim().replace(/^#/, "").replace(/[\s-]/g, "").toLowerCase();
  const short = compact.slice(0, 8);

  return SHORT_ID.test(short) ? short : null;
}

/// Exactly a Batasari ID (8 letters and numbers) or a full account
/// number - not a longer word that merely starts like one.
function looksLikeId(raw) {
  const compact = String(raw || "").trim().replace(/^#/, "").replace(/[\s-]/g, "");
  return /^[0-9a-f]{8}$/i.test(compact) || /^[0-9a-f]{32}$/i.test(compact);
}

const WINDOW_MS = 60 * 1000;
const PER_WINDOW = 10;
const lookups = new Map();

function limited(userId) {
  const now = Date.now();
  const hits = (lookups.get(userId) || []).filter((t) => now - t < WINDOW_MS);

  hits.push(now);
  lookups.set(userId, hits);

  if (lookups.size > 5000) {
    for (const [key, times] of lookups) {
      if (!times.some((t) => now - t < WINDOW_MS)) lookups.delete(key);
    }
  }

  return hits.length > PER_WINDOW;
}

/// Signs the caller in from the Authorization header and applies the
/// rate limit. Returns their user ID, or sends the error and returns
/// null.
async function caller(req, res, db) {
  const token = String(req.headers.authorization || "").replace(/^Bearer\s+/i, "");

  if (!token) {
    res.status(401).json({ success: false, message: "Sign in to find travellers." });
    return null;
  }

  const { data, error } = await db.auth.getUser(token);

  if (error || !data?.user?.id) {
    res.status(401).json({ success: false, message: "Sign in to find travellers." });
    return null;
  }

  // This copy's count first, then the count across every copy: a
  // script walking the member list gets 10 a minute in total.
  if (limited(data.user.id) ||
      (await overSharedLimit(db, `travellers:user:${data.user.id}`, PER_WINDOW, WINDOW_MS / 1000))) {
    res.status(429).json({ success: false, message: "Too many searches. Try again in a minute." });
    return null;
  }

  return data.user.id;
}

/// Of [people], those the caller may see: not blocked either way, not
/// suspended right now.
async function visibleTo(db, me, people) {
  const others = people.filter((p) => p.id !== me).map((p) => p.id);
  if (!others.length) return people;

  const [{ data: blocks }, { data: suspensions }] = await Promise.all([
    db
      .from("user_blocks")
      .select("blocker_id, blocked_id")
      .or(`blocker_id.eq.${me},blocked_id.eq.${me}`),
    db
      .from("user_suspensions")
      .select("user_id")
      .in("user_id", others)
      .is("lifted_at", null)
      .or(`ends_at.is.null,ends_at.gt.${new Date().toISOString()}`),
  ]);

  const hidden = new Set();

  for (const b of blocks || []) hidden.add(b.blocker_id === me ? b.blocked_id : b.blocker_id);
  for (const s of suspensions || []) hidden.add(s.user_id);

  return people.filter((p) => p.id === me || !hidden.has(p.id));
}

/// What a search shows of a traveller: what a trip card already shows.
function card(person, me) {
  const photo = /^https:\/\//i.test(String(person.profile_image_url || "")) ? person.profile_image_url : null;

  return {
    id: person.id,
    batasariId: person.id.replace(/-/g, "").slice(0, 8).toUpperCase(),
    name: (person.full_name || "").trim() || "Traveller",
    photo,
    homeCity: (person.home_city || "").trim() || null,
    verified: Boolean(person.is_verified),
    isYou: person.id === me,
  };
}

const CARD_COLUMNS = "id, full_name, profile_image_url, home_city, is_verified";
const NAME_MIN = 3;
const NAME_RESULTS = 20;

/// A name as typed, kept to letters (any script), spaces and . ' - so
/// nothing in it can act as a search pattern or filter syntax.
function cleanName(raw) {
  return String(raw || "")
    .normalize("NFC")
    .replace(/[^\p{L}\p{M} .'-]/gu, " ")
    .replace(/\s+/g, " ")
    .trim()
    .slice(0, 40);
}

/// Profiles whose name contains [name], among those who allow it. Until
/// supabase/v4_security.sql adds profiles.searchable, everyone is
/// searchable (the column defaults to true).
async function byName(db, name) {
  const query = (withOptOut) => {
    let q = db
      .from("profiles")
      .select(CARD_COLUMNS)
      .ilike("full_name", `%${name}%`)
      .order("is_verified", { ascending: false })
      .order("full_name", { ascending: true })
      .limit(NAME_RESULTS);

    if (withOptOut) q = q.eq("searchable", true);
    return q;
  };

  let { data, error } = await query(true);

  if (error && (error.code === "42703" || error.code === "PGRST204" || /searchable/.test(error.message || ""))) {
    ({ data, error } = await query(false));
  }

  if (error) throw new Error(error.message);
  return data || [];
}

async function byShortId(db, shortId) {
  const [low, high] = idRange(shortId);

  const { data, error } = await db
    .from("profiles")
    .select(CARD_COLUMNS)
    .gte("id", low)
    .lte("id", high)
    .limit(2);

  if (error) throw new Error(error.message);
  return data || [];
}

function registerTravellers(app) {
  app.get("/api/travellers/search", async (req, res) => {
    const raw = String(req.query.q || "");
    const shortId = cleanShortId(raw);
    const name = cleanName(raw);

    if (!shortId && name.replace(/[ .'-]/g, "").length < NAME_MIN) {
      return res.status(400).json({
        success: false,
        message: "Type at least 3 letters of a name, or a Batasari ID like 0B82B945.",
      });
    }

    const db = serviceClient();
    if (!db) {
      return res.status(500).json({ success: false, message: "Server not configured." });
    }

    const me = await caller(req, res, db);
    if (!me) return;

    try {
      let people = [];
      let matchedBy = "name";

      // An ID that belongs to someone finds them; a name that happens to
      // look like one ("deadbeef") falls through to the name search.
      if (shortId && looksLikeId(raw)) {
        people = await byShortId(db, shortId);
        if (people.length) matchedBy = "id";
      }

      if (!people.length && name.replace(/[ .'-]/g, "").length >= NAME_MIN) {
        people = await byName(db, name);
      }

      people = await visibleTo(db, me, people);

      return res.json({
        success: true,
        matchedBy,
        travellers: people.map((p) => card(p, me)),
      });
    } catch (error) {
      return serverError(res, "travellers", error);
    }
  });

  // The same lookup for an ID alone, answering one traveller.
  app.get("/api/travellers/find", async (req, res) => {
    const shortId = cleanShortId(req.query.id);

    if (!shortId) {
      return res.status(400).json({
        success: false,
        message: "A Batasari ID is 8 letters and numbers, like 0B82B945.",
      });
    }

    const db = serviceClient();
    if (!db) {
      return res.status(500).json({ success: false, message: "Server not configured." });
    }

    const me = await caller(req, res, db);
    if (!me) return;

    try {
      const matches = await byShortId(db, shortId);

      // Two accounts sharing the first 8 characters is about a one in a
      // thousand chance with 100,000 travellers; ask for the full ID then.
      if (matches.length === 2) {
        return res.status(409).json({
          success: false,
          message: "More than one traveller starts with that ID. Ask them for their full ID.",
        });
      }

      const [person] = await visibleTo(db, me, matches);

      // Blocked either way, or suspended: as if there were no such ID.
      if (!person) {
        return res.status(404).json({
          success: false,
          message: "No traveller has that Batasari ID. Check it and try again.",
        });
      }

      return res.json({ success: true, traveller: card(person, me) });
    } catch (error) {
      return serverError(res, "travellers", error);
    }
  });
}

module.exports = {
  registerTravellers,
  _cleanShortId: cleanShortId,
  _cleanName: cleanName,
  _idRange: idRange,
};
