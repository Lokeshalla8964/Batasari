// ============================================================
// FIND A TRAVELLER BY THEIR BATASARI ID
// ============================================================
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

const { serviceClient } = require("./alerts.js");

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

function registerTravellers(app) {
  app.get("/api/travellers/find", async (req, res) => {
    const shortId = cleanShortId(req.query.id);

    if (!shortId) {
      return res.status(400).json({
        success: false,
        message: "A Batasari ID is 8 letters and numbers, like 4F3A9C21.",
      });
    }

    const token = String(req.headers.authorization || "").replace(/^Bearer\s+/i, "");

    if (!token) {
      return res.status(401).json({ success: false, message: "Sign in to find travellers." });
    }

    const db = serviceClient();
    if (!db) {
      return res.status(500).json({ success: false, message: "Server not configured." });
    }

    const { data: caller, error: authErr } = await db.auth.getUser(token);

    if (authErr || !caller?.user?.id) {
      return res.status(401).json({ success: false, message: "Sign in to find travellers." });
    }

    const me = caller.user.id;

    if (limited(me)) {
      return res.status(429).json({ success: false, message: "Too many searches. Try again in a minute." });
    }

    const notFound = () =>
      res.status(404).json({ success: false, message: "No traveller has that Batasari ID. Check it and try again." });

    const [low, high] = idRange(shortId);

    const { data: matches, error } = await db
      .from("profiles")
      .select("id, full_name, profile_image_url, home_city, is_verified")
      .gte("id", low)
      .lte("id", high)
      .limit(2);

    if (error) {
      return res.status(500).json({ success: false, message: error.message });
    }

    // Two accounts sharing the first 8 characters is about a one in a
    // thousand chance with 100,000 travellers; ask for the full ID then.
    if (matches?.length === 2) {
      return res.status(409).json({
        success: false,
        message: "More than one traveller starts with that ID. Ask them for their full ID.",
      });
    }

    const person = matches?.[0];
    if (!person) return notFound();

    if (person.id !== me) {
      const [{ data: blocks }, { data: suspensions }] = await Promise.all([
        db
          .from("user_blocks")
          .select("blocker_id")
          .or(`and(blocker_id.eq.${me},blocked_id.eq.${person.id}),and(blocker_id.eq.${person.id},blocked_id.eq.${me})`)
          .limit(1),
        db
          .from("user_suspensions")
          .select("ends_at")
          .eq("user_id", person.id)
          .is("lifted_at", null)
          .or(`ends_at.is.null,ends_at.gt.${new Date().toISOString()}`)
          .limit(1),
      ]);

      // Blocked either way, or suspended: as if there were no such ID.
      if (blocks?.length || suspensions?.length) return notFound();
    }

    const photo = /^https:\/\//i.test(String(person.profile_image_url || "")) ? person.profile_image_url : null;

    return res.json({
      success: true,
      traveller: {
        id: person.id,
        batasariId: shortId.toUpperCase(),
        name: (person.full_name || "").trim() || "Traveller",
        photo,
        homeCity: (person.home_city || "").trim() || null,
        verified: Boolean(person.is_verified),
        isYou: person.id === me,
      },
    });
  });
}

module.exports = { registerTravellers, _cleanShortId: cleanShortId, _idRange: idRange };
