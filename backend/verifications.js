// ============================================================
// VERIFICATION (staff)
// ============================================================
//
// POST /api/staff/verification-photos  { accessToken, requestId }
//
// Links to a request's front and side photos that work for two minutes.
// Staff can't read the photos from storage themselves (supabase v11,
// items 14 and 15): they come only from here, for a verifier whose job
// it is - women's photos only for women, the admin only while no woman
// on the team can check them - and every look goes in the activity log.
// If the look can't be logged, no photos are given.
//
// POST /api/staff/photo-check-photos  { accessToken, checkId }
//
// The same for a profile photo check: the traveller's approved
// verification photos, to compare with the new profile photo - only
// requests from before 14 Nov 2026 can still have any.
//
// POST /api/staff/verification-decision
//   { accessToken, requestId, status: "approved" | "rejected", note,
//     gender: "woman" | "man" | "unspecified",          (approvals)
//     checklist: { face, same, live, gender, adult } }  (approvals)
//
// Approves or rejects a "Get verified" request by hand - the ones the
// automatic check (auto-verify.js, 14 Nov 2026) left for a person:
// approving needs every checklist item ticked, and the checklist is saved
// with the decision and who made it.
//
// Photos are deleted as soon as a request is decided, approved or
// rejected (Lokesh, 14 Nov 2026: "don't store the photos ... delete them
// automatically after verification"). Only a request still waiting for a
// decision keeps its photos, until it's decided. (From 14 Oct to 14 Nov
// approved photos were kept for later profile photo checks.)
//
// POST /api/staff/verification-cleanup  { accessToken }
//
// Deletes every verification photo no waiting request uses: decided
// ones, older attempts. The portal calls it when the Verifications tab
// opens.
//
// All of them run with the service key after verifyStaff.

const { alertOwner, verifyStaff, logStaff, serviceClient, serverError } = require("./alerts.js");

const BUCKET = "verifications";
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const NOTE_MAX = 300;

/// Long enough to load the pictures; a link copied out of the portal
/// soon stops working.
const LINK_SECONDS = 120;

// What staff confirm when approving: the gender the person stated,
// checked against the photos. Women-only and men-only trips use it
// (profiles.verified_gender, set by apply_verification_decision);
// "unspecified" means neither kind of trip.
const GENDERS = ["woman", "man", "unspecified"];

/// The checklist every approval needs, all ticked (item 14b). The
/// portal shows the words; keep the keys the same there.
const CHECKLIST = ["face", "same", "live", "gender", "adult"];

/// How new a file must be for the cleanup to leave it: it may belong to
/// a face check being sent right now.
const FRESH_MS = 10 * 60 * 1000;

/// Deletes the files in [userId]'s folder, except paths in [keep] and
/// files younger than [minAgeMs]. Returns how many went.
async function deletePhotos(db, userId, keep = new Set(), minAgeMs = 0) {
  if (!UUID.test(String(userId))) return 0;

  const { data: files, error } = await db.storage.from(BUCKET).list(userId, { limit: 1000 });
  if (error) throw new Error(error.message);

  const now = Date.now();
  const paths = (files || [])
    .filter((f) => f.id && f.name) // folders have no id
    .filter((f) => !minAgeMs || !f.created_at || now - new Date(f.created_at).getTime() >= minAgeMs)
    .map((f) => `${userId}/${f.name}`)
    .filter((p) => !keep.has(p));

  if (!paths.length) return 0;

  const { error: removeErr } = await db.storage.from(BUCKET).remove(paths);
  if (removeErr) throw new Error(removeErr.message);

  return paths.length;
}

/// Photos still needed: only those of requests waiting for a decision.
async function keptPhotos(db, userId = null) {
  let query = db
    .from("verification_requests")
    .select("selfie_path, side_path")
    .in("status", ["pending"]);
  if (userId) query = query.eq("user_id", userId);

  const { data, error } = await query;
  if (error) throw new Error(error.message);

  return new Set((data || []).flatMap((r) => [r.selfie_path, r.side_path]).filter(Boolean));
}

/// Whether [staff] may see the photos of a traveller of [gender]:
/// women's only for a woman (gender confirmed by a teammate), or for the
/// admin while no woman on the team can check them - the same rule as
/// the database's staff_can_verify().
async function mayCheck(db, staff, gender) {
  if (gender !== "woman") return true;

  const { data: me } = await db
    .from("profiles")
    .select("verified_gender")
    .eq("id", staff.id)
    .maybeSingle();

  if (me?.verified_gender === "woman") return true;
  if (staff.role !== "admin") return false;

  const { data: someone, error } = await db.rpc("woman_checks_photos");
  return !error && someone === false;
}

/// A request's traveller's gender: what they sent, else their profile's.
async function genderOf(db, request) {
  if (request.gender) return request.gender;
  const { data } = await db.rpc("gender_of", { p_user: request.user_id });
  return data ?? null;
}

/// Two-minute links for [paths] ({ front, side }), or null.
async function linksFor(db, paths) {
  const wanted = Object.entries(paths).filter(([, p]) => p);
  if (!wanted.length) return {};

  const { data, error } = await db.storage
    .from(BUCKET)
    .createSignedUrls(wanted.map(([, p]) => p), LINK_SECONDS);

  if (error) throw new Error(error.message);

  const byPath = Object.fromEntries((data || []).map((s) => [s.path, s.signedUrl]));
  return Object.fromEntries(wanted.map(([k, p]) => [k, byPath[p] ?? null]));
}

/// The decision itself, only while the request is still waiting. The
/// photos lose their links (and are deleted next): none are kept once a
/// request is decided. An approval saves the gender and the checklist.
async function saveDecision(db, request, status, note, staffId, gender = null, checklist = null) {
  const base = { status, note: status === "rejected" ? note : null };

  // Saved in the same update as the approval, so the database trigger
  // records the confirmed gender together with the tick.
  if (status === "approved" && gender) base.gender = gender;

  const attempt = (fields) =>
    db
      .from("verification_requests")
      .update(fields)
      .eq("id", request.id)
      .eq("status", "pending") // nobody else decided it meanwhile
      .select("id");

  const full = { ...base, reviewed_by: staffId };
  if (status === "approved" && checklist) full.checklist = checklist;
  full.selfie_path = null;
  full.side_path = null;

  let { data, error } = await attempt(full);

  // Before supabase v11 has run there is no side_path or checklist yet.
  if (error && (error.code === "PGRST204" || error.code === "23502")) {
    ({ data, error } = await attempt({ ...base, reviewed_by: staffId }));
  }

  if (error) throw new Error(error.message);

  return (data || []).length > 0;
}

// The database client; tests put a fake one in.
let clientFor = serviceClient;

/// The staff member for a route in the "verify" job, or a reply sent.
async function verifier(req, res) {
  const { accessToken } = req.body ?? {};

  if (!accessToken) {
    res.status(400).json({ success: false, message: "accessToken is required." });
    return null;
  }

  const db = clientFor();
  if (!db) {
    res.status(500).json({ success: false, message: "Server not configured." });
    return null;
  }

  const staff = await verifyStaff(db, accessToken, "verify");
  if (!staff) {
    res.status(403).json({ success: false, message: "Only verifiers can do this." });
    return null;
  }

  return { db, staff };
}

const NOT_YOURS =
  "Women's verification photos are checked by women on the team.";

function registerVerifications(app) {
  app.post("/api/staff/verification-photos", async (req, res) => {
    const requestId = req.body?.requestId;

    if (!UUID.test(String(requestId || ""))) {
      return res.status(400).json({ success: false, message: "requestId is required." });
    }

    const found = await verifier(req, res);
    if (!found) return;
    const { db, staff } = found;

    const { data: request, error } = await db
      .from("verification_requests")
      .select("id, user_id, status, gender, selfie_path, side_path")
      .eq("id", requestId)
      .maybeSingle();

    if (error) return serverError(res, "verifications", error);
    if (!request) {
      return res.status(404).json({ success: false, message: "That request no longer exists." });
    }

    if (!(await mayCheck(db, staff, await genderOf(db, request)))) {
      return res.status(403).json({ success: false, message: NOT_YOURS });
    }

    // Every look is logged - or no look.
    const logged = await logStaff(db, staff.id, "looked at verification photos",
      request.user_id, request.id, null);
    if (!logged) {
      return res.status(503).json({ success: false, message: "Couldn't record this look. Please try again." });
    }

    try {
      const links = await linksFor(db, { front: request.selfie_path, side: request.side_path });
      return res.json({ success: true, ...links, seconds: LINK_SECONDS });
    } catch (e) {
      return serverError(res, "verifications", e);
    }
  });

  app.post("/api/staff/photo-check-photos", async (req, res) => {
    const checkId = req.body?.checkId;

    if (!UUID.test(String(checkId || ""))) {
      return res.status(400).json({ success: false, message: "checkId is required." });
    }

    const found = await verifier(req, res);
    if (!found) return;
    const { db, staff } = found;

    const { data: check, error } = await db
      .from("profile_photo_checks")
      .select("id, user_id, status")
      .eq("id", checkId)
      .maybeSingle();

    if (error) return serverError(res, "verifications", error);
    if (!check) {
      return res.status(404).json({ success: false, message: "That check no longer exists." });
    }

    const { data: gender } = await db.rpc("gender_of", { p_user: check.user_id });
    if (!(await mayCheck(db, staff, gender ?? null))) {
      return res.status(403).json({ success: false, message: NOT_YOURS });
    }

    // Their most recent approved photos.
    const { data: approved, error: approvedErr } = await db
      .from("verification_requests")
      .select("id, selfie_path, side_path")
      .eq("user_id", check.user_id)
      .eq("status", "approved")
      .order("reviewed_at", { ascending: false })
      .limit(1)
      .maybeSingle();

    if (approvedErr) return serverError(res, "verifications", approvedErr);

    if (!approved?.selfie_path) {
      return res.json({ success: true, front: null, side: null, none: true });
    }

    const logged = await logStaff(db, staff.id, "looked at verification photos (profile photo check)",
      check.user_id, check.id, null);
    if (!logged) {
      return res.status(503).json({ success: false, message: "Couldn't record this look. Please try again." });
    }

    try {
      const links = await linksFor(db, { front: approved.selfie_path, side: approved.side_path });
      return res.json({ success: true, ...links, seconds: LINK_SECONDS });
    } catch (e) {
      return serverError(res, "verifications", e);
    }
  });

  app.post("/api/staff/verification-decision", async (req, res) => {
    const { requestId, status } = req.body ?? {};
    const note = typeof req.body?.note === "string" ? req.body.note.trim().slice(0, NOTE_MAX) : "";
    const gender = req.body?.gender;
    const ticked = req.body?.checklist ?? {};

    if (!req.body?.accessToken || !UUID.test(String(requestId || ""))) {
      return res.status(400).json({ success: false, message: "accessToken and requestId are required." });
    }

    if (status !== "approved" && status !== "rejected") {
      return res.status(400).json({ success: false, message: "status must be approved or rejected." });
    }

    // The traveller is shown the reason, so they know what to fix.
    if (status === "rejected" && !note) {
      return res.status(400).json({ success: false, message: "Say why it was rejected - the traveller sees it." });
    }

    // Women-only and men-only trips depend on it, so it is never guessed.
    if (status === "approved" && !GENDERS.includes(gender)) {
      return res.status(400).json({ success: false, message: "Choose the gender you confirmed: woman, man or not stated." });
    }

    // Checked by hand, every time: no approval without the whole list.
    if (status === "approved" && !CHECKLIST.every((k) => ticked[k] === true)) {
      return res.status(400).json({ success: false, message: "Tick every check on the list before approving." });
    }

    const found = await verifier(req, res);
    if (!found) return;
    const { db, staff } = found;

    const { data: request, error: findErr } = await db
      .from("verification_requests")
      .select("id, user_id, status, gender, selfie_path, side_path")
      .eq("id", requestId)
      .maybeSingle();

    if (findErr) {
      return serverError(res, "verifications", findErr);
    }

    if (!request) {
      return res.status(404).json({ success: false, message: "That request no longer exists." });
    }

    if (!(await mayCheck(db, staff, await genderOf(db, request)))) {
      return res.status(403).json({ success: false, message: NOT_YOURS });
    }

    if (request.status !== "pending") {
      return res.status(409).json({ success: false, message: "Someone has already decided this request." });
    }

    const checklist = status === "approved"
      ? { ...Object.fromEntries(CHECKLIST.map((k) => [k, true])), by: staff.id, at: new Date().toISOString() }
      : null;

    try {
      const saved = await saveDecision(db, request, status, note, staff.id, gender, checklist);

      if (!saved) {
        return res.status(409).json({ success: false, message: "Someone has already decided this request." });
      }
    } catch (error) {
      return serverError(res, "verifications", error);
    }

    let photosDeleted = 0;

    // Decided: the photos go now, approved or rejected.
    try {
      photosDeleted = await deletePhotos(db, request.user_id, await keptPhotos(db, request.user_id));
    } catch (error) {
      // The decision stands; the next cleanup removes the photos.
      console.error("[verifications] photo delete failed:", error.message);

      await alertOwner({
        summary: "Verification photos could not be deleted after a decision",
        detail: `Request: ${request.id}\nError: ${error.message}\nThe next cleanup will try again.`,
        area: "verification",
        severity: "low",
      });
    }

    return res.json({ success: true, status, photosDeleted });
  });

  app.post("/api/staff/verification-cleanup", async (req, res) => {
    const found = await verifier(req, res);
    if (!found) return;
    const { db } = found;

    try {
      const keep = await keptPhotos(db);

      // One folder per traveller, named by their user ID.
      const { data: folders, error } = await db.storage.from(BUCKET).list("", { limit: 1000 });
      if (error) throw new Error(error.message);

      let deleted = 0;

      // A file from the last few minutes may belong to a face check being
      // sent right now, before its request is saved: it's left for next time.
      for (const folder of (folders || []).filter((f) => !f.id && UUID.test(f.name)).slice(0, 300)) {
        deleted += await deletePhotos(db, folder.name, keep, FRESH_MS);
      }

      // Decided requests no longer point at a photo.
      await db
        .from("verification_requests")
        .update({ selfie_path: null, side_path: null })
        .in("status", ["approved", "rejected"]);

      return res.json({ success: true, deleted });
    } catch (error) {
      console.error("[verifications] cleanup failed:", error.message);
      return serverError(res, "verifications", error);
    }
  });
}

module.exports = {
  registerVerifications,
  CHECKLIST,
  // For the automatic check (auto-verify.js).
  deletePhotos,
  keptPhotos,
  _deletePhotos: deletePhotos,
  _saveDecision: saveDecision,
  _mayCheck: mayCheck,
  _keptPhotos: keptPhotos,
  _useClient: (factory) => {
    clientFor = factory;
  },
};
