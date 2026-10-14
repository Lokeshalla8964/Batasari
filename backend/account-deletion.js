// ============================================================
// ACCOUNT DELETION (staff)
// ============================================================
//
// Travellers ask for deletion from the app (a support ticket) or the
// website's delete-account page (a contact message); an admin carries
// it out from the staff site with this endpoint.
//
// Deleting the auth user cascades through every table that holds the
// traveller's data (profile, trips, requests, posts, squads, messages,
// expenses, bookings, verification requests...). Uploaded files don't
// cascade - storage rows have no foreign key - so each bucket's folder
// for the user, which is named by their id, is emptied first.
//
// Admin only, and only in a session that passed two-step sign-in: a
// stolen staff password alone must not be able to delete accounts.

const { createClient } = require("@supabase/supabase-js");
const { alertOwner, logStaff, serverError } = require("./alerts.js");

const BUCKETS = ["avatars", "travel-posts", "verifications", "chat-photos", "secret-places"];

function sessionAal(accessToken) {
  try {
    const payload = accessToken.split(".")[1];
    const json = Buffer.from(payload, "base64url").toString("utf8");
    return JSON.parse(json).aal ?? null;
  } catch {
    return null;
  }
}

/// Removes every file under `folder`, including subfolders (chat photos
/// sit at <user>/<chat>/<file>). Storage lists a subfolder as an entry
/// with no id.
async function emptyFolder(db, bucket, folder, depth = 0) {
  let removed = 0;

  // A page at a time until the folder is empty.
  for (let round = 0; round < 50; round++) {
    const { data: entries, error } = await db.storage
      .from(bucket)
      .list(folder, { limit: 1000 });

    if (error) throw new Error(`${bucket}: ${error.message}`);
    if (!entries || !entries.length) break;

    const files = entries.filter((e) => e.id);
    const subfolders = entries.filter((e) => !e.id);

    if (depth < 3) {
      for (const sub of subfolders) {
        removed += await emptyFolder(db, bucket, `${folder}/${sub.name}`, depth + 1);
      }
    }

    if (!files.length) break;

    const paths = files.map((f) => `${folder}/${f.name}`);
    const { error: rmErr } = await db.storage.from(bucket).remove(paths);
    if (rmErr) throw new Error(`${bucket}: ${rmErr.message}`);

    removed += paths.length;
  }

  return removed;
}

function registerAccountDeletion(app) {
  app.post("/api/staff/delete-account", async (req, res) => {
    const { accessToken, userId, email, dryRun } = req.body ?? {};

    if (!accessToken || (!userId && !email)) {
      return res.status(400).json({
        success: false,
        message: "accessToken and a userId or email are required.",
      });
    }

    if (!process.env.SUPABASE_URL || !process.env.SUPABASE_SERVICE_ROLE_KEY) {
      return res.status(500).json({
        success: false,
        message: "Server is not configured for this.",
      });
    }

    const db = createClient(
      process.env.SUPABASE_URL,
      process.env.SUPABASE_SERVICE_ROLE_KEY
    );

    // Who is asking - verified with Supabase, never taken from the body.
    const { data: caller, error: callerErr } = await db.auth.getUser(accessToken);

    if (callerErr || !caller?.user?.id) {
      return res.status(401).json({ success: false, message: "Not signed in." });
    }

    const { data: role } = await db
      .from("user_roles")
      .select("role")
      .eq("user_id", caller.user.id)
      .maybeSingle();

    if (role?.role !== "admin") {
      return res.status(403).json({
        success: false,
        message: "Only an admin can delete accounts.",
      });
    }

    if (sessionAal(accessToken) !== "aal2") {
      return res.status(403).json({
        success: false,
        message: "Sign in again with your authenticator code first.",
      });
    }

    // Like every staff power: only once the staff agreement is signed.
    const { data: signed } = await db.rpc("staff_signed", { p_user: caller.user.id });

    if (signed !== true) {
      return res.status(403).json({
        success: false,
        message: "Sign the staff agreement in the portal first.",
      });
    }

    // Whose account. By email, it's the sign-in email - which only its
    // owner can use - never the profile's email field, which anyone can
    // set to someone else's address.
    let targetId = userId;

    if (!targetId) {
      const { data: found, error: lookupErr } = await db.rpc(
        "auth_user_id_by_email",
        { p_email: String(email) }
      );

      if (lookupErr) {
        return serverError(res, "account-deletion", lookupErr);
      }

      targetId = found;
    }

    const { data: matches, error: findErr } = targetId
      ? await db
          .from("profiles")
          .select("id, full_name, email, phone, created_at")
          .eq("id", targetId)
          .limit(2)
      : { data: [], error: null };

    if (findErr) {
      return serverError(res, "account-deletion", findErr);
    }

    if (!matches || !matches.length) {
      return res.status(404).json({
        success: false,
        message: userId
          ? "No account with that id - it may already be deleted."
          : "No account uses that email. Ask them which email or number they sign in with.",
      });
    }

    if (matches.length > 1) {
      return res.status(409).json({
        success: false,
        message: "More than one account matches. Delete it from their support ticket instead.",
      });
    }

    const target = matches[0];

    // Staff accounts are removed from the team first, deliberately.
    const { data: targetRole } = await db
      .from("user_roles")
      .select("role")
      .eq("user_id", target.id)
      .maybeSingle();

    if (targetRole || target.id === caller.user.id) {
      return res.status(403).json({
        success: false,
        message: "That is a staff account. Remove it from the team first.",
      });
    }

    const who = {
      name: target.full_name || "No name set",
      email: target.email || null,
      phone: target.phone ? "…" + String(target.phone).slice(-4) : null,
      joined: target.created_at,
    };

    if (dryRun) {
      return res.json({ success: true, dryRun: true, who });
    }

    try {
      // Logged first, while the account still exists. Only its id is
      // kept - nothing personal outlives the account.
      await logStaff(db, caller.user.id, "deleted an account", null, target.id, null);

      let files = 0;
      for (const bucket of BUCKETS) {
        files += await emptyFolder(db, bucket, target.id);
      }

      const { error: delErr } = await db.auth.admin.deleteUser(target.id);

      if (delErr) {
        console.error("delete-account: deleteUser failed:", delErr.message);

        await alertOwner({
          summary: "An account deletion failed",
          detail: `User: ${target.id}\nError: ${delErr.message}`,
          area: "accounts",
          severity: "high",
        });
        return res.status(500).json({
          success: false,
          message: `Photos removed (${files}), but the account could not be deleted: ${delErr.message}`,
        });
      }

      console.log(`delete-account: ${target.id} deleted by ${caller.user.id}, ${files} files`);

      return res.json({ success: true, who, filesRemoved: files });
    } catch (e) {
      console.error("delete-account failed:", e.message);

      await alertOwner({
        summary: "An account deletion failed while removing photos",
        detail: `User: ${target.id}\nError: ${e.message}`,
        area: "accounts",
        severity: "high",
      });
      return res.status(500).json({
        success: false,
        message: "Could not remove their photos: " + e.message,
      });
    }
  });
}

module.exports = { registerAccountDeletion };
