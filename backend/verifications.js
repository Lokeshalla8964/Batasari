// ============================================================
// VERIFICATION DECISIONS (staff)
// ============================================================
//
// WHAT IS KEPT, AND WHY
// ---------------------
// The Verified tick says a real, identifiable person is behind the
// account. If a verified traveller cheats or harms someone, the selfie
// they were approved with is the proof of who they are - for our team,
// and for the police on a lawful request. So:
//
//   - approved: that one selfie is kept while the account exists, and
//     deleted with it (account-deletion.js);
//   - rejected, and any older attempt: deleted at once;
//   - staff cannot browse kept selfies. One is shown only from a Safety
//     report about that person, and every look is recorded
//     (staff_access_log) - the same rule as reported chats.
//
// POST /api/staff/verification-decision
//   { accessToken, requestId, status: "approved" | "rejected", note }
//   Approves or rejects a waiting request, records who decided, and
//   deletes the photos that are no longer needed.
//
// POST /api/staff/verification-cleanup  { accessToken }
//   Deletes every photo neither a waiting request nor an approval needs.
//   The staff portal calls it when the Verifications tab opens.
//
// POST /api/staff/reported-person-photo  { accessToken, ticketId }
//   The approved selfie of the person a Safety report is about, as a
//   link that works for ten minutes. Logged.
//
// Both run with the service key (staff cannot delete from the private
// bucket themselves) after verifyStaff: a staff role, and two-step
// sign-in where it is set up.

const { alertOwner, verifyStaff, serviceClient } = require("./alerts.js");

const BUCKET = "verifications";
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const NOTE_MAX = 300;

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

/// Photos still needed: a waiting request's, and the latest approved
/// one for each traveller (the proof behind their tick).
async function neededPhotos(db, userId = null) {
  let query = db
    .from("verification_requests")
    .select("user_id, selfie_path, status, reviewed_at")
    .in("status", ["pending", "approved"]);
  if (userId) query = query.eq("user_id", userId);

  const { data, error } = await query;
  if (error) throw new Error(error.message);

  const keep = new Set();
  const latestApproved = new Map();

  for (const r of data || []) {
    if (!r.selfie_path) continue;

    if (r.status === "pending") {
      keep.add(r.selfie_path);
    } else {
      const seen = latestApproved.get(r.user_id);
      if (!seen || new Date(r.reviewed_at || 0) > new Date(seen.reviewed_at || 0)) {
        latestApproved.set(r.user_id, r);
      }
    }
  }

  for (const r of latestApproved.values()) keep.add(r.selfie_path);

  return keep;
}

/// The decision itself. A rejected request no longer points at a photo
/// (it is deleted); an approved one keeps its photo. Until
/// supabase/v4_security.sql has run, the table has no reviewed_by column
/// and selfie_path cannot be emptied; the decision is then saved without
/// them, and the photo is still deleted.
async function saveDecision(db, request, status, note, staffId) {
  const base = { status, note: status === "rejected" ? note : null };
  const extra = status === "rejected" ? { reviewed_by: staffId, selfie_path: null } : { reviewed_by: staffId };

  const attempt = (fields) =>
    db
      .from("verification_requests")
      .update(fields)
      .eq("id", request.id)
      .eq("status", "pending") // nobody else decided it meanwhile
      .select("id");

  let { data, error } = await attempt({ ...base, ...extra });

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
      return res.status(500).json({ success: false, message: findErr.message });
    }

    if (!request) {
      return res.status(404).json({ success: false, message: "That request no longer exists." });
    }

    if (request.status !== "pending") {
      return res.status(409).json({ success: false, message: "Someone has already decided this request." });
    }

    try {
      const saved = await saveDecision(db, request, status, note, staff.id);

      if (!saved) {
        return res.status(409).json({ success: false, message: "Someone has already decided this request." });
      }
    } catch (error) {
      return res.status(500).json({ success: false, message: error.message });
    }

    let photosDeleted = 0;

    try {
      photosDeleted = await deletePhotos(db, request.user_id, await neededPhotos(db, request.user_id));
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
      const keep = await neededPhotos(db);

      // One folder per traveller, named by their user ID.
      const { data: folders, error } = await db.storage.from(BUCKET).list("", { limit: 1000 });
      if (error) throw new Error(error.message);

      let deleted = 0;

      for (const folder of (folders || []).filter((f) => !f.id && UUID.test(f.name)).slice(0, 300)) {
        deleted += await deletePhotos(db, folder.name, keep);
      }

      // Rejected requests no longer point at a photo. Fails quietly until
      // v4_security.sql lets selfie_path be empty.
      await db.from("verification_requests").update({ selfie_path: null }).eq("status", "rejected");

      return res.json({ success: true, deleted });
    } catch (error) {
      console.error("[verifications] cleanup failed:", error.message);
      return res.status(500).json({ success: false, message: error.message });
    }
  });
}

/// The person a Safety report is about: "Reported person: Name (id)"
/// from a person report, "Posted by: Name (id)" from a post report.
function reportedPerson(body) {
  const text = String(body || "");

  return (
    /Reported person: [^\n]*\(([0-9a-f-]{36})\)/i.exec(text)?.[1] ||
    /Posted by: [^\n]*\(([0-9a-f-]{36})\)/i.exec(text)?.[1] ||
    null
  );
}

const REPORT_WINDOW_DAYS = 90;

function registerReportedPersonPhoto(app) {
  app.post("/api/staff/reported-person-photo", async (req, res) => {
    const { accessToken, ticketId } = req.body ?? {};

    if (!accessToken || !UUID.test(String(ticketId || ""))) {
      return res.status(400).json({ success: false, message: "accessToken and ticketId are required." });
    }

    const db = serviceClient();
    if (!db) {
      return res.status(500).json({ success: false, message: "Server not configured." });
    }

    const staff = await verifyStaff(db, accessToken);
    if (!staff) {
      return res.status(403).json({ success: false, message: "Staff only." });
    }

    const { data: ticket, error: ticketErr } = await db
      .from("support_tickets")
      .select("id, category, body, created_at")
      .eq("id", ticketId)
      .maybeSingle();

    if (ticketErr) {
      return res.status(500).json({ success: false, message: ticketErr.message });
    }

    const person = ticket ? reportedPerson(ticket.body) : null;
    const recent =
      ticket && Date.now() - new Date(ticket.created_at).getTime() < REPORT_WINDOW_DAYS * 86400000;

    if (!ticket || ticket.category !== "Safety" || !person || !recent) {
      return res.status(403).json({
        success: false,
        message: "A verification photo opens only from a Safety report about that person, in the last 90 days.",
      });
    }

    const { data: approved, error: findErr } = await db
      .from("verification_requests")
      .select("selfie_path, reviewed_at, code")
      .eq("user_id", person)
      .eq("status", "approved")
      .not("selfie_path", "is", null)
      .order("reviewed_at", { ascending: false })
      .limit(1)
      .maybeSingle();

    if (findErr) {
      return res.status(500).json({ success: false, message: findErr.message });
    }

    if (!approved) {
      return res.json({ success: true, verified: false });
    }

    const { data: signed, error: signErr } = await db.storage
      .from(BUCKET)
      .createSignedUrl(approved.selfie_path, 600);

    if (signErr || !signed?.signedUrl) {
      return res.status(500).json({ success: false, message: signErr?.message || "Could not open the photo." });
    }

    // Every look is recorded. Until v4_security.sql has made the table,
    // the server log keeps it.
    const { error: logErr } = await db.from("staff_access_log").insert({
      staff_id: staff.id,
      subject_id: person,
      ticket_id: ticket.id,
      what: "verification_photo",
    });

    console.log(
      `[verifications] ${staff.email} viewed the verification photo of ${person} for ticket ${ticket.id}` +
        (logErr ? ` (not in staff_access_log: ${logErr.message})` : "")
    );

    return res.json({
      success: true,
      verified: true,
      url: signed.signedUrl,
      verifiedAt: approved.reviewed_at,
      code: approved.code,
    });
  });
}

module.exports = {
  registerVerifications: (app) => {
    registerVerifications(app);
    registerReportedPersonPhoto(app);
  },
  _deletePhotos: deletePhotos,
  _saveDecision: saveDecision,
  _neededPhotos: neededPhotos,
  _reportedPerson: reportedPerson,
};
