// ============================================================
// MODERATION (staff)
// ============================================================
//
// POST /api/staff/remove-post - removes a reported post and its photo.
// Travellers report posts from the feed; the report arrives as an urgent
// Safety ticket naming the post, and the staff portal offers this button
// on it. Any staff member may remove a post (signed in with two-step).

const { alertOwner, verifyStaff, serviceClient } = require("./alerts.js");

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

    const staff = await verifyStaff(db, accessToken);
    if (!staff) {
      return res.status(403).json({ success: false, message: "Staff only." });
    }

    const { data: post, error: findErr } = await db
      .from("travel_posts")
      .select("id, image_url, author_id")
      .eq("id", postId)
      .maybeSingle();

    if (findErr) {
      return res.status(500).json({ success: false, message: findErr.message });
    }

    if (!post) {
      return res.json({ success: true, alreadyGone: true });
    }

    // The photo lives at <author>/<file> in the public travel-posts bucket.
    const marker = "/travel-posts/";
    const url = String(post.image_url || "");
    const at = url.indexOf(marker);
    if (at !== -1) {
      const path = decodeURIComponent(url.slice(at + marker.length).split("?")[0]);
      await db.storage.from("travel-posts").remove([path]);
    }

    const { error: delErr } = await db.from("travel_posts").delete().eq("id", post.id);

    if (delErr) {
      await alertOwner({
        summary: "A reported post could not be removed",
        detail: `Post: ${post.id}\nError: ${delErr.message}`,
        area: "moderation",
        severity: "high",
      });
      return res.status(500).json({ success: false, message: delErr.message });
    }

    console.log(`moderation: post ${post.id} removed by ${staff.email}`);
    return res.json({ success: true });
  });
}

module.exports = { registerModeration };
