// ============================================================
// VERIFICATION DECISIONS (staff)
// ============================================================
//
// POST /api/staff/verification-decision
//   { accessToken, requestId, status: "approved" | "rejected", note,
//     gender: "woman" | "man" | "unspecified" }   (gender: approvals only)
//
// Approves or rejects a "Get verified" request, records who decided, and
// deletes the traveller's verification photos. A selfie holding a code
// is only needed until someone has looked at it; keeping faces after the
// decision helps nobody and is a risk if storage is ever exposed. What
// stays is the small record the app needs - approved or rejected, the
// reason, when and by whom - so the traveller sees their tick or why to
// try again.
//
// POST /api/staff/verification-cleanup  { accessToken }
//
// Deletes every verification photo not needed by a request still
// waiting: photos of requests decided before this existed, and older
// attempts. The staff portal calls it when the Verifications tab opens.
//
// Both run with the service key (staff cannot delete from the private
// bucket themselves) after verifyStaff: a staff role, and two-step
// sign-in where it is set up.

const { alertOwner, verifyStaff, serviceClient, serverError } = require("./alerts.js");

const BUCKET = "verifications";
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const NOTE_MAX = 300;

// What staff confirm when approving: the gender the person stated,
// checked against the selfie. Women-only and men-only trips use it
// (profiles.verified_gender, set by apply_verification_decision);
// "unspecified" means neither kind of trip.
const GENDERS = ["woman", "man", "unspecified"];

/// Deletes the files in [userId]'s folder, except paths in [keep] (a
/// request still waiting). Returns how many went.
async function deletePhotos(db, userId, keep = new Set()) {
  if (!UUID.test(String(userId))) return 0;

  const { data: files, error } = await db.storage.from(BUCKET).list(userId, { limit: 1000 });
  if (error) throw new Error(error.message);

  const paths = (files || [])
    .filter((f) => f.id && f.name) // folders have no id
    .map((f) => `${userId}/${f.name}`)
    .filter((p) => !keep.has(p));

  if (!paths.length) return 0;

  const { error: removeErr } = await db.storage.from(BUCKET).remove(paths);
  if (removeErr) throw new Error(removeErr.message);

  return paths.length;
}

/// Photos still needed: those of requests waiting for a decision.
async function waitingPhotos(db, userId = null) {
  let query = db.from("verification_requests").select("selfie_path").eq("status", "pending");
  if (userId) query = query.eq("user_id", userId);

  const { data, error } = await query;
  if (error) throw new Error(error.message);

  return new Set((data || []).map((r) => r.selfie_path).filter(Boolean));
}

/// The decision itself. Until supabase/v4_security.sql has run, the
/// table has no reviewed_by column and selfie_path cannot be emptied;
/// the decision is then saved without them, and the photo is still
/// deleted.
async function saveDecision(db, request, status, note, staffId, gender = null) {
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

  let { data, error } = await attempt({ ...base, reviewed_by: staffId, selfie_path: null });

  if (error && (error.code === "PGRST204" || error.code === "23502")) {
    ({ data, error } = await attempt(base));
  }

  if (error) throw new Error(error.message);

  return (data || []).length > 0;
}

function registerVerifications(app) {
  app.post("/api/staff/verification-decision", async (req, res) => {
    const { accessToken, requestId, status } = req.body ?? {};
    const note = typeof req.body?.note === "string" ? req.body.note.trim().slice(0, NOTE_MAX) : "";
    const gender = req.body?.gender;

    if (!accessToken || !UUID.test(String(requestId || ""))) {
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

    const db = serviceClient();
    if (!db) {
      return res.status(500).json({ success: false, message: "Server not configured." });
    }

    const staff = await verifyStaff(db, accessToken);
    if (!staff) {
      return res.status(403).json({ success: false, message: "Staff only." });
    }

    const { data: request, error: findErr } = await db
      .from("verification_requests")
      .select("id, user_id, status")
      .eq("id", requestId)
      .maybeSingle();

    if (findErr) {
      return serverError(res, "verifications", findErr);
    }

    if (!request) {
      return res.status(404).json({ success: false, message: "That request no longer exists." });
    }

    if (request.status !== "pending") {
      return res.status(409).json({ success: false, message: "Someone has already decided this request." });
    }

    try {
      const saved = await saveDecision(db, request, status, note, staff.id, gender);

      if (!saved) {
        return res.status(409).json({ success: false, message: "Someone has already decided this request." });
      }
    } catch (error) {
      return serverError(res, "verifications", error);
    }

    let photosDeleted = 0;

    try {
      photosDeleted = await deletePhotos(db, request.user_id, await waitingPhotos(db, request.user_id));
    } catch (error) {
      // The decision stands; the next cleanup removes the photo.
      console.error("[verifications] photo delete failed:", error.message);

      await alertOwner({
        summary: "A verification photo could not be deleted after a decision",
        detail: `Request: ${request.id}\nError: ${error.message}\nThe next cleanup will try again.`,
        area: "verification",
        severity: "low",
      });
    }

    return res.json({ success: true, status, photosDeleted });
  });

  app.post("/api/staff/verification-cleanup", async (req, res) => {
    const { accessToken } = req.body ?? {};

    if (!accessToken) {
      return res.status(400).json({ success: false, message: "accessToken is required." });
    }

    const db = serviceClient();
    if (!db) {
      return res.status(500).json({ success: false, message: "Server not configured." });
    }

    const staff = await verifyStaff(db, accessToken);
    if (!staff) {
      return res.status(403).json({ success: false, message: "Staff only." });
    }

    try {
      const keep = await waitingPhotos(db);

      // One folder per traveller, named by their user ID.
      const { data: folders, error } = await db.storage.from(BUCKET).list("", { limit: 1000 });
      if (error) throw new Error(error.message);

      let deleted = 0;

      for (const folder of (folders || []).filter((f) => !f.id && UUID.test(f.name)).slice(0, 300)) {
        deleted += await deletePhotos(db, folder.name, keep);
      }

      // Decided requests no longer point at a photo. Fails quietly until
      // v4_security.sql lets selfie_path be empty.
      await db.from("verification_requests").update({ selfie_path: null }).neq("status", "pending");

      return res.json({ success: true, deleted });
    } catch (error) {
      console.error("[verifications] cleanup failed:", error.message);
      return serverError(res, "verifications", error);
    }
  });
}

module.exports = { registerVerifications, _deletePhotos: deletePhotos, _saveDecision: saveDecision };
