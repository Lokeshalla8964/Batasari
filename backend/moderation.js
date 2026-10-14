// ============================================================
// MODERATION (staff)
// ============================================================
//
// POST /api/staff/remove-post - removes a reported post and its photo.
// Travellers report posts from the feed; the report arrives as an urgent
// Safety ticket naming the post, and the staff portal offers this button
// on it. The Safety team (and admins) remove posts, signed in with
// two-step; every removal goes in the activity log.
//
// POST /api/staff/remove-secret-place and /api/staff/keep-secret-place -
// the same for a secret place a traveller shared: remove it with its
// photo, or show it again with its reports cleared.
//
// POST /api/staff/suspend and /api/staff/unsuspend - suspend an account
// for a set time (or until lifted), and lift it. Suspending records why
// and who (user_suspensions), bans the account from signing in, and
// cancels its open trips so nobody pays or travels with them. The
// database refuses their writes in the meantime (am_i_suspended() in
// supabase/v3_moderation.sql), even before their sign-in token runs out.

const { alertOwner, verifyStaff, logStaff, serviceClient, serverError } = require("./alerts.js");

const NOT_YOUR_JOB = "Only the Safety team can do this.";

function registerModeration(app) {
  app.post("/api/staff/remove-post", async (req, res) => {
    const { accessToken, postId } = req.body ?? {};

    if (!accessToken || !postId) {
      return res.status(400).json({ success: false, message: "accessToken and postId are required." });
    }

    const db = serviceClient();
    if (!db) {
      return res.status(500).json({ success: false, message: "Server not configured." });
    }

    const staff = await verifyStaff(db, accessToken, "moderation");
    if (!staff) {
      return res.status(403).json({ success: false, message: NOT_YOUR_JOB });
    }

    const { data: post, error: findErr } = await db
      .from("travel_posts")
      .select("id, image_url, author_id")
      .eq("id", postId)
      .maybeSingle();

    if (findErr) {
      return serverError(res, "moderation", findErr);
    }

    if (!post) {
      return res.json({ success: true, alreadyGone: true });
    }

    // The photo lives at <author>/<file> in the public travel-posts bucket.
    // image_url is written by the author, so only a file inside their own
    // folder is removed - otherwise a post pointing at someone else's
    // photo would have staff delete that photo too.
    const marker = "/travel-posts/";
    const url = String(post.image_url || "");
    const at = url.indexOf(marker);
    if (at !== -1) {
      let path = "";
      try {
        path = decodeURIComponent(url.slice(at + marker.length).split("?")[0]);
      } catch {
        path = "";
      }
      const parts = path.split("/");
      if (parts.length === 2 && parts[0] === String(post.author_id) && parts[1] && !parts[1].startsWith(".")) {
        await db.storage.from("travel-posts").remove([path]);
      }
    }

    const { error: delErr } = await db.from("travel_posts").delete().eq("id", post.id);

    if (delErr) {
      await alertOwner({
        summary: "A reported post could not be removed",
        detail: `Post: ${post.id}\nError: ${delErr.message}`,
        area: "moderation",
        severity: "high",
      });
      return serverError(res, "moderation", delErr);
    }

    console.log(`moderation: post ${post.id} removed by staff ${staff.id}`);
    await logStaff(db, staff.id, "removed a reported post", post.author_id, post.id, null);
    return res.json({ success: true });
  });

  // Secret places travellers share (supabase/v5_secret_places.sql) go
  // public at once. A report arrives as a Safety ticket naming the
  // place, and the third report has already hidden it; staff then
  // either remove it with its photo, or keep it - shown again, its
  // reports cleared so the count starts over.
  async function secretPlaceFor(req, res) {
    const { accessToken, placeId } = req.body ?? {};

    if (!accessToken || !placeId) {
      res.status(400).json({ success: false, message: "accessToken and placeId are required." });
      return null;
    }

    const db = serviceClient();
    if (!db) {
      res.status(500).json({ success: false, message: "Server not configured." });
      return null;
    }

    const staff = await verifyStaff(db, accessToken, "moderation");
    if (!staff) {
      res.status(403).json({ success: false, message: NOT_YOUR_JOB });
      return null;
    }

    const { data: place, error } = await db
      .from("secret_places")
      .select("id, name, photo_url, author_id")
      .eq("id", placeId)
      .maybeSingle();

    if (error) {
      serverError(res, "moderation", error);
      return null;
    }

    if (!place) {
      res.json({ success: true, alreadyGone: true });
      return null;
    }

    return { db, staff, place };
  }

  app.post("/api/staff/remove-secret-place", async (req, res) => {
    const found = await secretPlaceFor(req, res);
    if (!found) return;

    const { db, staff, place } = found;

    // As with posts: only a file inside the sharer's own folder.
    const marker = "/secret-places/";
    const url = String(place.photo_url || "");
    const at = url.indexOf(marker);

    if (at !== -1) {
      let path = "";
      try {
        path = decodeURIComponent(url.slice(at + marker.length).split("?")[0]);
      } catch {
        path = "";
      }
      const parts = path.split("/");
      if (parts.length === 2 && parts[0] === String(place.author_id) && parts[1] && !parts[1].startsWith(".")) {
        await db.storage.from("secret-places").remove([path]);
      }
    }

    const { error } = await db.from("secret_places").delete().eq("id", place.id);

    if (error) {
      await alertOwner({
        summary: "A reported secret place could not be removed",
        detail: `Place: ${place.id}\nError: ${error.message}`,
        area: "moderation",
        severity: "high",
      });
      return serverError(res, "moderation", error);
    }

    console.log(`moderation: secret place ${place.id} removed by staff ${staff.id}`);
    await logStaff(db, staff.id, "removed a secret place", place.author_id, place.id, place.name);
    return res.json({ success: true });
  });

  app.post("/api/staff/keep-secret-place", async (req, res) => {
    const found = await secretPlaceFor(req, res);
    if (!found) return;

    const { db, staff, place } = found;

    const { error } = await db
      .from("secret_places")
      .update({ hidden: false, report_count: 0 })
      .eq("id", place.id);

    if (error) return serverError(res, "moderation", error);

    await db.from("secret_place_reports").delete().eq("place_id", place.id);

    console.log(`moderation: secret place ${place.id} kept by staff ${staff.id}`);
    await logStaff(db, staff.id, "kept a reported secret place", place.author_id, place.id, place.name);
    return res.json({ success: true });
  });

  app.post("/api/staff/suspend", async (req, res) => {
    const { accessToken, userId, reason, days } = req.body ?? {};
    const why = String(reason ?? "").trim();
    const length = Number(days);

    if (!accessToken || !UUID.test(String(userId ?? ""))) {
      return res.status(400).json({ success: false, message: "accessToken and userId are required." });
    }

    if (why.length < 3 || why.length > 500) {
      return res.status(400).json({ success: false, message: "Say why, in a few words (up to 500 characters)." });
    }

    // 0 means until a staff member lifts it.
    if (!SUSPEND_DAYS.includes(length)) {
      return res.status(400).json({ success: false, message: "Pick how long: 1, 3, 7 or 30 days, or until lifted." });
    }

    const db = serviceClient();
    if (!db) {
      return res.status(500).json({ success: false, message: "Server not configured." });
    }

    const staff = await verifyStaff(db, accessToken, "users");
    if (!staff) {
      return res.status(403).json({ success: false, message: NOT_YOUR_JOB });
    }

    if (userId === staff.id) {
      return res.status(400).json({ success: false, message: "You can't suspend your own account." });
    }

    // A teammate is removed from the team first (Team tab, admins) -
    // otherwise one staff member could lock another out.
    const { data: teammate } = await db
      .from("user_roles").select("role").eq("user_id", userId).maybeSingle();

    if (teammate) {
      return res.status(400).json({
        success: false,
        message: "That's a staff account. An admin removes them from the team first.",
      });
    }

    const { data: found, error: findErr } = await db.auth.admin.getUserById(userId);
    if (findErr || !found?.user) {
      return res.status(404).json({ success: false, message: "No account with that id." });
    }

    const endsAt = length > 0
      ? new Date(Date.now() + length * 24 * 60 * 60 * 1000).toISOString()
      : null;

    // A suspension already running is ended first, so there is only
    // ever one active row per person.
    await db.from("user_suspensions")
      .update({ lifted_at: new Date().toISOString(), lifted_by: staff.id, lift_note: "Replaced by a new suspension" })
      .eq("user_id", userId).is("lifted_at", null);

    const { data: row, error: insErr } = await db.from("user_suspensions").insert({
      user_id: userId,
      reason: why,
      ends_at: endsAt,
      created_by: staff.id,
    }).select("id").single();

    if (insErr) {
      return serverError(res, "moderation", insErr);
    }

    // "Until lifted" is a ban of about a hundred years; lifting clears it.
    const { error: banErr } = await db.auth.admin.updateUserById(userId, {
      ban_duration: length > 0 ? `${length * 24}h` : "876000h",
    });

    if (banErr) {
      await db.from("user_suspensions").delete().eq("id", row.id);
      await alertOwner({
        summary: "Suspending an account failed",
        detail: `User: ${userId}\nBy: ${staff.email}\nError: ${banErr.message}`,
        area: "moderation",
        severity: "high",
      });
      return serverError(res, "moderation", banErr, "Couldn't block sign-in. Please try again.");
    }

    // Nobody should keep paying or packing for a suspended person's trip.
    const { data: cancelled } = await db.from("companion_trips")
      .update({ status: "cancelled" })
      .eq("creator_id", userId).in("status", ["open", "full"])
      .select("id");

    console.log(`moderation: ${userId} suspended by staff ${staff.id} for ${length || "until lifted"} days`);

    return res.json({ success: true, endsAt, tripsCancelled: (cancelled ?? []).length });
  });

  app.post("/api/staff/unsuspend", async (req, res) => {
    const { accessToken, userId, note } = req.body ?? {};

    if (!accessToken || !UUID.test(String(userId ?? ""))) {
      return res.status(400).json({ success: false, message: "accessToken and userId are required." });
    }

    const db = serviceClient();
    if (!db) {
      return res.status(500).json({ success: false, message: "Server not configured." });
    }

    const staff = await verifyStaff(db, accessToken, "users");
    if (!staff) {
      return res.status(403).json({ success: false, message: NOT_YOUR_JOB });
    }

    const { error: banErr } = await db.auth.admin.updateUserById(userId, { ban_duration: "none" });
    if (banErr) {
      return serverError(res, "moderation", banErr, "Couldn't restore sign-in. Please try again.");
    }

    const { error: liftErr } = await db.from("user_suspensions")
      .update({
        lifted_at: new Date().toISOString(),
        lifted_by: staff.id,
        lift_note: String(note ?? "").trim().slice(0, 500) || null,
      })
      .eq("user_id", userId).is("lifted_at", null);

    if (liftErr) {
      return serverError(res, "moderation", liftErr);
    }

    console.log(`moderation: ${userId} unsuspended by staff ${staff.id}`);
    return res.json({ success: true });
  });
}

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/// The lengths the portal offers; 0 is "until lifted".
const SUSPEND_DAYS = [1, 3, 7, 30, 0];

module.exports = { registerModeration };
